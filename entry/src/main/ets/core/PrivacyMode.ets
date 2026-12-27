import { common } from '@kit.AbilityKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { RimeEngine } from './RimeEngine';
import { Clipboard } from './Clipboard';
import { SecurityState } from './SecurityState';

const DOMAIN: number = 0x3200;
const TAG: string = 'YYIRime';
const STATE_FILE: string = 'yuyan_privacy.json';
const APPLIED_FILE: string = 'yuyan_privacy_applied.txt';

export enum PrivacyMode {
  Normal = 0,
  Privacy = 1,
  Incognito = 2
}

interface PrivacyState {
  mode: number;
  token: number;
  updatedAt: number;
}

// 档位与清理令牌存 bundle 级共享目录（distributedfiles），应用与输入法扩展两个进程
// 挂载到同一物理位置才能互通；已处理令牌写在扩展自己的沙箱里，避免应用侧切换档位时被覆盖。
// 清理令牌只由应用写入，键盘进程在下次 inputStart 时按令牌完成清理。
export class PrivacyManager {
  private static context: common.Context | undefined = undefined;
  private static state: PrivacyState = { mode: 0, token: 0, updatedAt: 0 };
  private static applied: number = 0;
  // 宿主导入导出引擎文件期间收起引擎；重新拉起之前 inputStart 不能再启动引擎，否则锁又会被抢回去
  private static paused: boolean = false;
  // 引擎启动与隐私重启共用一条串行队列，避免异步初始化与 shutdown 交叉
  private static lifecycle: Promise<void> = Promise.resolve();

  static init(context: common.Context): void {
    PrivacyManager.context = context;
    PrivacyManager.refresh();
  }

  static refresh(): void {
    const context: common.Context | undefined = PrivacyManager.context;
    if (context === undefined) {
      return;
    }
    PrivacyManager.state = PrivacyManager.readState(context);
    PrivacyManager.applied = PrivacyManager.readApplied(context);
  }

  static mode(): PrivacyMode {
    return PrivacyManager.normalize(PrivacyManager.state.mode);
  }

  static isPrivacyEnabled(): boolean {
    return PrivacyManager.mode() !== PrivacyMode.Normal;
  }

  static isIncognito(): boolean {
    return PrivacyManager.mode() === PrivacyMode.Incognito;
  }

  static hasPendingCleanup(): boolean {
    return PrivacyManager.state.token > PrivacyManager.applied;
  }

  static titleOf(mode: number): string {
    if (mode === PrivacyMode.Privacy) {
      return '隐私';
    }
    if (mode === PrivacyMode.Incognito) {
      return '无痕';
    }
    return '正常';
  }

  static detailOf(mode: number): string {
    if (mode === PrivacyMode.Privacy) {
      return '停止自造词与词频并清除已有记录';
    }
    if (mode === PrivacyMode.Incognito) {
      return '隐私模式+剪切板、常用语禁用并清除';
    }
    return '完整功能';
  }

  // 仅应用侧调用：写档位；非正常档更新清理令牌，切无痕时立即清剪贴板与常用语文件
  static applyMode(context: common.Context, mode: PrivacyMode): void {
    PrivacyManager.init(context);
    const now: number = Date.now();
    const token: number = mode === PrivacyMode.Normal ? PrivacyManager.state.token : now;
    PrivacyManager.writeState(context, { mode: mode, token: token, updatedAt: now });
    if (mode === PrivacyMode.Incognito) {
      Clipboard.init(context);
      Clipboard.clear();
      PrivacyManager.deletePhraseFile(context);
    }
    PrivacyManager.refresh();
  }

  // 引擎启动前：有待清理令牌时先删用户词库，避免旧词频被加载回来
  private static cleanupBeforeStart(context: common.Context): void {
    PrivacyManager.init(context);
    if (!PrivacyManager.hasPendingCleanup()) {
      return;
    }
    PrivacyManager.removeUserDictFiles(context);
  }

  // 引擎启动后：下发隐私开关；无痕清理时清空常用语并记录已处理令牌
  private static applyAfterStart(context: common.Context): void {
    PrivacyManager.init(context);
    if (!RimeEngine.isPrepared()) {
      return;
    }
    // 非完整体验模式同样停止用户词学习，避免基础模式下偷偷积累自造词与词频
    const stopLearning: boolean = PrivacyManager.mode() !== PrivacyMode.Normal || !SecurityState.isFull();
    RimeEngine.setPrivacyMode(stopLearning);
    if (PrivacyManager.hasPendingCleanup()) {
      if (PrivacyManager.mode() === PrivacyMode.Incognito) {
        RimeEngine.clearPhrases();
        // 剪贴板历史与宿主共用共享目录，这里按清理令牌再清一次兜底
        Clipboard.init(context);
        Clipboard.clear();
      }
      PrivacyManager.markApplied(context, PrivacyManager.state.token);
    }
  }

  private static enqueue(task: () => Promise<void>): Promise<void> {
    const next: Promise<void> = PrivacyManager.lifecycle.then(() => task());
    PrivacyManager.lifecycle = next.catch(() => {});
    return next;
  }

  // 扩展 onCreate 调用：串行完成清理、词库拷贝、引擎启动与隐私开关下发
  static startEngine(context: common.Context): Promise<void> {
    return PrivacyManager.enqueue(async () => {
      if (PrivacyManager.paused) {
        return;
      }
      PrivacyManager.init(context);
      PrivacyManager.cleanupBeforeStart(context);
      await RimeEngine.prepare(context);
      PrivacyManager.applyAfterStart(context);
    });
  }

  // 键盘进程常驻：每次 inputStart 让新档位生效；有待清理令牌则重启引擎完成清理
  static enforce(context: common.Context): Promise<void> {
    return PrivacyManager.enqueue(async () => {
      if (PrivacyManager.paused) {
        return;
      }
      PrivacyManager.init(context);
      if (!PrivacyManager.hasPendingCleanup()) {
        if (!RimeEngine.isPrepared()) {
          await RimeEngine.prepare(context);
        }
        PrivacyManager.applyAfterStart(context);
        return;
      }
      if (RimeEngine.isPrepared()) {
        RimeEngine.shutdown();
      }
      PrivacyManager.removeUserDictFiles(context);
      await RimeEngine.prepare(context);
      PrivacyManager.applyAfterStart(context);
    });
  }

  // 宿主导入导出引擎自有文件前的协调入口：shutdown 会落盘待提交的用户词并释放 LevelDB 文件锁
  static pauseEngine(): Promise<void> {
    return PrivacyManager.enqueue(() => {
      PrivacyManager.paused = true;
      if (RimeEngine.isPrepared()) {
        RimeEngine.shutdown();
      }
      return Promise.resolve();
    });
  }

  // 宿主读写完成：按当前档位与清理令牌把引擎恢复回来
  static resumeEngine(context: common.Context): Promise<void> {
    return PrivacyManager.enqueue(async () => {
      PrivacyManager.paused = false;
      PrivacyManager.init(context);
      PrivacyManager.cleanupBeforeStart(context);
      await RimeEngine.prepare(context);
      PrivacyManager.applyAfterStart(context);
    });
  }

  // 扩展销毁时兜底：销毁会话并 finalize，落盘待提交的用户词并释放 LevelDB 文件锁
  static shutdownEngine(): Promise<void> {
    return PrivacyManager.enqueue(() => {
      if (RimeEngine.isPrepared()) {
        RimeEngine.shutdown();
      }
      return Promise.resolve();
    });
  }

  private static normalize(mode: number): PrivacyMode {
    return mode === PrivacyMode.Privacy ? PrivacyMode.Privacy
      : mode === PrivacyMode.Incognito ? PrivacyMode.Incognito : PrivacyMode.Normal;
  }

  private static statePath(context: common.Context): string {
    try {
      const sharedDir: string = context.distributedFilesDir;
      if (sharedDir.length > 0) {
        return `${sharedDir}/${STATE_FILE}`;
      }
    } catch (error) {
      // 取不到共享目录时退回应用级目录
    }
    return `${RimeEngine.appDir(context)}/${STATE_FILE}`;
  }

  private static readState(context: common.Context): PrivacyState {
    const fallback: PrivacyState = { mode: 0, token: 0, updatedAt: 0 };
    // 第二个是旧版本位置：档位文件曾在应用沙箱里，输入法进程读不到
    const paths: string[] = [PrivacyManager.statePath(context), `${RimeEngine.appDir(context)}/${STATE_FILE}`];
    for (let i = 0; i < paths.length; i++) {
      const path: string = paths[i];
      try {
        if (!fs.accessSync(path)) {
          continue;
        }
        const record: PrivacyState = JSON.parse(fs.readTextSync(path)) as PrivacyState;
        const state: PrivacyState = {
          mode: typeof record.mode === 'number' ? record.mode : 0,
          token: typeof record.token === 'number' ? record.token : 0,
          updatedAt: typeof record.updatedAt === 'number' ? record.updatedAt : 0
        };
        if (i > 0) {
          PrivacyManager.writeState(context, state);
        }
        return state;
      } catch (error) {
        hilog.error(DOMAIN, TAG, 'read privacy state failed: %{public}s', `${error}`);
      }
    }
    return fallback;
  }

  private static writeState(context: common.Context, state: PrivacyState): void {
    const path: string = PrivacyManager.statePath(context);
    const text: string = JSON.stringify(state);
    const temp: string = `${path}.tmp`;
    try {
      const file = fs.openSync(temp, fs.OpenMode.CREATE | fs.OpenMode.READ_WRITE | fs.OpenMode.TRUNC);
      try {
        fs.writeSync(file.fd, text);
      } finally {
        fs.closeSync(file);
      }
      fs.renameSync(temp, path);
      return;
    } catch (error) {
      // 共享目录（hmdfs）覆盖已存在文件时 rename 会报 File exists，退回直接覆盖写
    }
    try {
      const file = fs.openSync(path, fs.OpenMode.CREATE | fs.OpenMode.READ_WRITE | fs.OpenMode.TRUNC);
      try {
        fs.writeSync(file.fd, text);
      } finally {
        fs.closeSync(file);
      }
    } catch (error) {
      hilog.error(DOMAIN, TAG, 'write privacy state failed: %{public}s', `${error}`);
    }
  }

  private static readApplied(context: common.Context): number {
    const path: string = `${context.filesDir}/${APPLIED_FILE}`;
    try {
      if (!fs.accessSync(path)) {
        return 0;
      }
      const token: number = Number.parseInt(fs.readTextSync(path).trim(), 10);
      return Number.isNaN(token) ? 0 : token;
    } catch (error) {
      return 0;
    }
  }

  private static markApplied(context: common.Context, token: number): void {
    PrivacyManager.applied = token;
    const path: string = `${context.filesDir}/${APPLIED_FILE}`;
    try {
      const file = fs.openSync(path, fs.OpenMode.CREATE | fs.OpenMode.READ_WRITE | fs.OpenMode.TRUNC);
      try {
        fs.writeSync(file.fd, `${token}`);
      } finally {
        fs.closeSync(file);
      }
    } catch (error) {
      hilog.error(DOMAIN, TAG, 'write applied token failed: %{public}s', `${error}`);
    }
  }

  private static deletePhraseFile(context: common.Context): void {
    const path: string = RimeEngine.phraseFile(context);
    for (const target of [path, `${path}.tmp`]) {
      try {
        if (fs.accessSync(target)) {
          fs.unlinkSync(target);
        }
      } catch (error) {
        hilog.error(DOMAIN, TAG, 'delete phrases failed: %{public}s', `${error}`);
      }
    }
  }

  private static removeUserDictFiles(context: common.Context): void {
    const dir: string = RimeEngine.userDataDir(context);
    let names: string[] = [];
    try {
      if (!fs.accessSync(dir)) {
        return;
      }
      names = fs.listFileSync(dir);
    } catch (error) {
      hilog.error(DOMAIN, TAG, 'list user dir failed: %{public}s', `${error}`);
      return;
    }
    for (const name of names) {
      if (name.indexOf('.userdb') < 0) {
        continue;
      }
      PrivacyManager.removeTree(`${dir}/${name}`);
      hilog.info(DOMAIN, TAG, 'user dict removed: %{public}s', name);
    }
  }

  private static removeTree(path: string): void {
    try {
      if (fs.statSync(path).isDirectory()) {
        for (const child of fs.listFileSync(path)) {
          PrivacyManager.removeTree(`${path}/${child}`);
        }
        fs.rmdirSync(path);
      } else {
        fs.unlinkSync(path);
      }
    } catch (error) {
      hilog.error(DOMAIN, TAG, 'remove tree failed: %{public}s', `${error}`);
    }
  }
}
