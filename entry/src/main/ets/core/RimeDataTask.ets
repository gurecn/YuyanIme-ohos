import { fileIo as fs } from '@kit.CoreFileKit';
import { hilog } from '@kit.PerformanceAnalysisKit';

// rawfile 的 fd/offset/length 在主线程拿，真正的读写放在 TaskPool 线程，
// 避免首次安装复制上百兆词库时阻塞键盘弹出
@Concurrent
export function copyRimeData(rawFds: number[], rawOffsets: number[], rawLengths: number[],
  targetPaths: string[], markerPath: string, markerVersion: string, writeMarker: boolean,
  legacyRoot: string, targetRoot: string, relocate: boolean): string {
  const domain: number = 0x3200;
  const tag: string = 'YYIRime';
  const copyChunk: number = 1024 * 1024;
  try {
    if (relocate) {
      for (let i = 0; i < 2; i++) {
        const name: string = i === 0 ? 'user' : 'shared';
        const from: string = `${legacyRoot}/${name}`;
        const to: string = `${targetRoot}/${name}`;
        try {
          if (!fs.accessSync(from) || fs.accessSync(to)) {
            continue;
          }
          const sources: string[] = [from];
          const targets: string[] = [to];
          let index: number = 0;
          while (index < sources.length) {
            const srcDir: string = sources[index];
            const dstDir: string = targets[index];
            index++;
            if (!fs.accessSync(dstDir)) {
              try {
                fs.mkdirSync(dstDir, true);
              } catch (mkdirError) {
                if (!fs.accessSync(dstDir)) {
                  throw new Error(`mkdir failed: ${dstDir}, ${mkdirError}`);
                }
              }
            }
            for (const child of fs.listFileSync(srcDir)) {
              const srcPath: string = `${srcDir}/${child}`;
              const dstPath: string = `${dstDir}/${child}`;
              if (fs.statSync(srcPath).isDirectory()) {
                sources.push(srcPath);
                targets.push(dstPath);
              } else {
                fs.copyFileSync(srcPath, dstPath);
              }
            }
          }
          hilog.info(domain, tag, 'rime %{public}s dir moved to %{public}s', name, to);
        } catch (error) {
          hilog.error(domain, tag, 'move rime %{public}s dir failed: %{public}s', name, `${error}`);
        }
      }
    }
    const buffer: ArrayBuffer = new ArrayBuffer(copyChunk);
    for (let i = 0; i < rawFds.length; i++) {
      const srcFd: number = rawFds[i];
      const offset: number = rawOffsets[i];
      const length: number = rawLengths[i];
      const targetPath: string = targetPaths[i];
      const out = fs.openSync(targetPath, fs.OpenMode.CREATE | fs.OpenMode.READ_WRITE | fs.OpenMode.TRUNC);
      try {
        let position: number = 0;
        while (position < length) {
          const want: number = Math.min(copyChunk, length - position);
          fs.lseek(srcFd, offset + position, fs.WhenceType.SEEK_SET);
          const read: number = fs.readSync(srcFd, buffer, { length: want });
          if (read <= 0) {
            throw new Error(`read raw file failed: ${targetPath}`);
          }
          const chunk: ArrayBuffer = buffer.slice(0, read);
          let written: number = 0;
          while (written < read) {
            const data: ArrayBuffer = written === 0 ? chunk : chunk.slice(written);
            const count: number = fs.writeSync(out.fd, data);
            if (count <= 0) {
              throw new Error(`write rime data failed: ${targetPath}`);
            }
            written += count;
          }
          position += read;
        }
      } finally {
        fs.closeSync(out);
      }
    }
    if (writeMarker) {
      const file = fs.openSync(markerPath, fs.OpenMode.CREATE | fs.OpenMode.READ_WRITE | fs.OpenMode.TRUNC);
      try {
        fs.writeSync(file.fd, markerVersion);
      } finally {
        fs.closeSync(file);
      }
    }
    return '';
  } catch (error) {
    return `${error}`;
  }
}
