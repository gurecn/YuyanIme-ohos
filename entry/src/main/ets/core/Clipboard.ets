import { common } from '@kit.AbilityKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { util } from '@kit.ArkTS';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { Settings } from './Settings';

const DOMAIN: number = 0x3200;
const TAG: string = 'YYIRime';

export interface ClipboardItem {
  id: string;
  content: string;
  time: number;
}

// JSON 里的字段可能缺失，读取时逐条校验后再补全
interface ClipboardRecord {
  id?: string;
  content?: string;
  time?: number;
}

// 剪贴板历史。鸿蒙的 READ_PASTEBOARD 是受限权限，第三方输入法拿不到，
// 因此由面板上的粘贴控件在用户点击时取临时授权读取，读到的内容追加到这里。
// 应用与输入法扩展的沙箱互相隔离，distributedfiles 才是两个进程共享的位置：
// 优先读写共享副本，同时保留两个沙箱副本作为退路。
export class Clipboard {
  private static readonly FILE_NAME: string = 'yuyan_clipboard.json';
  private static dirs: string[] = [];
  private static items: ClipboardItem[] = [];

  static init(context: common.Context): void {
    if (Clipboard.dirs.length > 0) {
      return;
    }
    Clipboard.dirs = Settings.resolveSharedDirs(context);
    Clipboard.items = Clipboard.readLocal();
    hilog.info(DOMAIN, TAG, 'clipboard loaded, count=%{public}d', Clipboard.items.length);
  }

  // 键盘进程常驻，进入面板前重读文件
  static refresh(): void {
    if (Clipboard.dirs.length === 0) {
      return;
    }
    Clipboard.items = Clipboard.readLocal();
  }

  // 最近的在最前；返回新对象而不是内部引用，否则 ForEach 认为数据未变不会刷新
  static list(): ClipboardItem[] {
    const items: ClipboardItem[] = [];
    for (const item of Clipboard.items) {
      items.push({ id: item.id, content: item.content, time: item.time });
    }
    return items;
  }

  // 相同内容只保留一条，重新置顶并刷新时间，超出上限丢弃最旧的
  static add(content: string): boolean {
    if (content.length === 0) {
      return false;
    }
    const kept: ClipboardItem[] = [];
    for (const item of Clipboard.items) {
      if (item.content !== content) {
        kept.push(item);
      }
    }
    kept.unshift({ id: util.generateRandomUUID(true), content: content, time: Date.now() });
    const origin: ClipboardItem[] = Clipboard.items;
    const limit: number = Clipboard.limit();
    Clipboard.items = kept.length > limit ? kept.slice(0, limit) : kept;
    // 写盘失败时回滚内存，避免界面显示成功但数据没落下
    if (!Clipboard.writeLocal()) {
      Clipboard.items = origin;
      return false;
    }
    return true;
  }

  static remove(id: string): boolean {
    for (let i = 0; i < Clipboard.items.length; i++) {
      if (Clipboard.items[i].id === id) {
        const removed: ClipboardItem[] = Clipboard.items.splice(i, 1);
        if (!Clipboard.writeLocal()) {
          Clipboard.items.splice(i, 0, removed[0]);
          return false;
        }
        return true;
      }
    }
    return false;
  }

  static clear(): boolean {
    if (Clipboard.items.length === 0) {
      return true;
    }
    const origin: ClipboardItem[] = Clipboard.items;
    Clipboard.items = [];
    if (!Clipboard.writeLocal()) {
      Clipboard.items = origin;
      return false;
    }
    return true;
  }

  // 降低条数上限后立即裁剪已存历史
  static trim(limit: number): boolean {
    if (Clipboard.items.length <= limit) {
      return true;
    }
    const origin: ClipboardItem[] = Clipboard.items;
    Clipboard.items = Clipboard.items.slice(0, limit);
    if (!Clipboard.writeLocal()) {
      Clipboard.items = origin;
      return false;
    }
    return true;
  }

  // 备份导入：按内容去重，覆盖模式先清空历史，最后按时间倒序并按上限裁剪
  static restore(entries: ClipboardItem[], overwrite: boolean): boolean {
    let merged: ClipboardItem[] = overwrite ? [] : Clipboard.items.slice();
    for (const entry of entries) {
      if (entry.content.length === 0) {
        continue;
      }
      const kept: ClipboardItem[] = [];
      for (const item of merged) {
        if (item.content !== entry.content) {
          kept.push(item);
        }
      }
      kept.push({ id: entry.id, content: entry.content, time: entry.time });
      merged = kept;
    }
    merged.sort((a: ClipboardItem, b: ClipboardItem) => b.time - a.time);
    const limit: number = Clipboard.limit();
    if (merged.length > limit) {
      merged = merged.slice(0, limit);
    }
    const origin: ClipboardItem[] = Clipboard.items;
    Clipboard.items = merged;
    if (!Clipboard.writeLocal()) {
      Clipboard.items = origin;
      return false;
    }
    return true;
  }

  private static limit(): number {
    const configured: number = Settings.getClipboardLimit();
    return Math.max(Settings.CLIPBOARD_LIMIT_MIN, Math.min(Settings.CLIPBOARD_LIMIT_MAX, configured));
  }

  private static readLocal(): ClipboardItem[] {
    for (const dir of Clipboard.dirs) {
      const path: string = Clipboard.pathOf(dir);
      try {
        if (!fs.accessSync(path)) {
          continue;
        }
        const records: ClipboardRecord[] = JSON.parse(fs.readTextSync(path)) as ClipboardRecord[];
        return Clipboard.sanitize(records);
      } catch (error) {
        // 单个副本损坏时继续读下一个沙箱
        hilog.error(DOMAIN, TAG, 'read clipboard from %{public}s failed', dir);
      }
    }
    return [];
  }

  private static sanitize(records: ClipboardRecord[]): ClipboardItem[] {
    const items: ClipboardItem[] = [];
    for (const record of records) {
      const content: string = typeof record.content === 'string' ? record.content : '';
      if (content.length === 0) {
        continue;
      }
      const id: string = typeof record.id === 'string' && record.id.length > 0
        ? record.id : util.generateRandomUUID(true);
      const time: number = typeof record.time === 'number' ? record.time : 0;
      items.push({ id: id, content: content, time: time });
    }
    items.sort((a: ClipboardItem, b: ClipboardItem) => b.time - a.time);
    return items;
  }

  private static writeLocal(): boolean {
    const text: string = JSON.stringify(Clipboard.items);
    let success: boolean = false;
    for (const dir of Clipboard.dirs) {
      try {
        const path: string = Clipboard.pathOf(dir);
        const file = fs.openSync(path, fs.OpenMode.CREATE | fs.OpenMode.READ_WRITE | fs.OpenMode.TRUNC);
        try {
          fs.writeSync(file.fd, text);
        } finally {
          fs.closeSync(file);
        }
        success = true;
      } catch (error) {
        hilog.error(DOMAIN, TAG, 'write clipboard to %{public}s failed', dir);
      }
    }
    return success;
  }

  private static pathOf(dir: string): string {
    return `${dir}/${Clipboard.FILE_NAME}`;
  }
}
