import { common } from '@kit.AbilityKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { inputMethod } from '@kit.IMEKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { RimeEngine } from './RimeEngine';

const DOMAIN: number = 0x3200;
const TAG: string = 'YYIRime';
const STATE_FILE: string = 'yuyan_security.json';
const PANEL_FAILED_FILE: string = 'yuyan_panel_failed.txt';
const APP_STORAGE_KEY: string = 'fullExperience';
const IME_BUNDLE_NAME: string = 'com.yuyan.pinyin.hm';

interface SecurityRecord {
  full?: boolean;
  updatedAt?: number;
}

// 完整体验模式的进程间状态：扩展进程把 getSecurityMode() 的结果写进应用级目录，宿主只读这份记录；
// 文件缺失或损坏一律按非完整体验处理，避免旧系统查询失败时 fail open。
// 面板创建失败标记供宿主的能力探测使用，绕开 @since 15 的 getInputMethodState()。
export class SecurityState {
  private static full: boolean = false;
  private static loaded: boolean = false;

  static isFull(): boolean {
    return SecurityState.full;
  }

  // 扩展 onCreate / inputStart 调用：记录并广播给键盘页（AppStorage.fullExperience）
  static record(context: common.Context, full: boolean): void {
    const changed: boolean = !SecurityState.loaded || SecurityState.full !== full;
    SecurityState.full = full;
    SecurityState.loaded = true;
    AppStorage.setOrCreate(APP_STORAGE_KEY, full);
    if (full) {
      SecurityState.clearPanelFailed(context);
    }
    if (changed || !SecurityState.stateExists(context)) {
      SecurityState.writeState(context, full);
    }
  }

  // 宿主进程读取安全模式并同步到内存；返回当前是否完整体验。
  // API 20+ 直接读系统已启用输入法的 enabledState，低版本字段缺失时退回扩展写入的状态文件
  static refresh(context: common.Context): boolean {
    const direct: boolean | undefined = SecurityState.systemFull();
    const full: boolean = direct !== undefined ? direct : SecurityState.readState(context);
    SecurityState.full = full;
    SecurityState.loaded = true;
    AppStorage.setOrCreate(APP_STORAGE_KEY, full);
    return full;
  }

  // enabledState 为可选字段（@since 20）；只有明确为 FULL / BASIC 才采信，其余一律返回 undefined 走文件
  private static enabledStateFull(property: inputMethod.InputMethodProperty): boolean | undefined {
    const state: inputMethod.EnabledState | undefined = property.enabledState;
    if (state === undefined) {
      return undefined;
    }
    if (state === inputMethod.EnabledState.FULL_EXPERIENCE_MODE) {
      return true;
    }
    if (state === inputMethod.EnabledState.BASIC_MODE) {
      return false;
    }
    return undefined;
  }

  private static isOurs(property: inputMethod.InputMethodProperty | undefined): boolean {
    if (property === undefined) {
      return false;
    }
    const id: string = property.id ?? '';
    const name: string = property.name ?? '';
    const prefix: string = `${IME_BUNDLE_NAME}/`;
    return id === IME_BUNDLE_NAME
      || id.startsWith(prefix)
      || name === IME_BUNDLE_NAME
      || name.startsWith(prefix);
  }

  private static systemFull(): boolean | undefined {
    try {
      const methods: Array<inputMethod.InputMethodProperty> =
        inputMethod.getSetting().getInputMethodsSync(true);
      if (methods !== undefined && methods.length > 0) {
        for (const item of methods) {
          if (!SecurityState.isOurs(item)) {
            continue;
          }
          const full: boolean | undefined = SecurityState.enabledStateFull(item);
          if (full !== undefined) {
            return full;
          }
        }
      }
      const current: inputMethod.InputMethodProperty = inputMethod.getCurrentInputMethod();
      if (SecurityState.isOurs(current)) {
        return SecurityState.enabledStateFull(current);
      }
    } catch (error) {
      hilog.error(DOMAIN, TAG, 'query enabled state failed: %{public}s', `${error}`);
    }
    return undefined;
  }

  static markPanelFailed(context: common.Context, reason: string): void {
    const path: string = `${RimeEngine.appDir(context)}/${PANEL_FAILED_FILE}`;
    try {
      SecurityState.writeText(path, `${Date.now()}\n${reason}`);
    } catch (error) {
      hilog.error(DOMAIN, TAG, 'write panel failed marker failed: %{public}s', `${error}`);
    }
  }

  static clearPanelFailed(context: common.Context): void {
    const path: string = `${RimeEngine.appDir(context)}/${PANEL_FAILED_FILE}`;
    try {
      if (fs.accessSync(path)) {
        fs.unlinkSync(path);
      }
    } catch (error) {
      hilog.error(DOMAIN, TAG, 'clear panel failed marker failed: %{public}s', `${error}`);
    }
  }

  static panelFailed(context: common.Context): boolean {
    const path: string = `${RimeEngine.appDir(context)}/${PANEL_FAILED_FILE}`;
    try {
      return fs.accessSync(path);
    } catch (error) {
      return false;
    }
  }

  private static statePath(context: common.Context): string {
    return `${RimeEngine.appDir(context)}/${STATE_FILE}`;
  }

  private static stateExists(context: common.Context): boolean {
    try {
      return fs.accessSync(SecurityState.statePath(context));
    } catch (error) {
      return false;
    }
  }

  private static readState(context: common.Context): boolean {
    const path: string = SecurityState.statePath(context);
    try {
      if (!fs.accessSync(path)) {
        return false;
      }
      const record: SecurityRecord = JSON.parse(fs.readTextSync(path)) as SecurityRecord;
      return record.full === true;
    } catch (error) {
      hilog.error(DOMAIN, TAG, 'read security state failed: %{public}s', `${error}`);
      return false;
    }
  }

  private static writeState(context: common.Context, full: boolean): void {
    const record: SecurityRecord = { full: full, updatedAt: Date.now() };
    try {
      SecurityState.writeText(SecurityState.statePath(context), JSON.stringify(record));
    } catch (error) {
      hilog.error(DOMAIN, TAG, 'write security state failed: %{public}s', `${error}`);
    }
  }

  private static writeText(path: string, text: string): void {
    const file = fs.openSync(path, fs.OpenMode.CREATE | fs.OpenMode.READ_WRITE | fs.OpenMode.TRUNC);
    try {
      fs.writeSync(file.fd, text);
    } finally {
      fs.closeSync(file);
    }
  }
}
