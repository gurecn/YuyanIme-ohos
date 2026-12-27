import { abilityAccessCtrl, bundleManager, common, Permissions } from '@kit.AbilityKit';
import { BusinessError, pasteboard } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { ClipboardItem, Clipboard } from '../core/Clipboard';
import { Settings } from '../core/Settings';
import { PrivacyManager } from '../core/PrivacyMode';
import { SecurityState } from '../core/SecurityState';

const DOMAIN: number = 0x3200;
const TAG: string = 'YYIRime';
const PERMISSION_PASTEBOARD: Permissions = 'ohos.permission.READ_PASTEBOARD';

// 剪贴板历史的平台适配层：权限复查、系统剪贴板监听、粘贴控件读取与增删。
// 页面只把 onItems/onGranted 的结果镜像到 @State，不再持有监听与权限细节
export class ClipboardController {
  private contextProvider: () => common.Context;
  private onItems: (items: ClipboardItem[]) => void;
  private onGranted: (granted: boolean) => void;
  private onTip: (message: string) => void;
  private listener: () => void = () => {};
  private watching: boolean = false;
  private granted: boolean = false;

  constructor(contextProvider: () => common.Context, onItems: (items: ClipboardItem[]) => void,
    onGranted: (granted: boolean) => void, onTip: (message: string) => void) {
    this.contextProvider = contextProvider;
    this.onItems = onItems;
    this.onGranted = onGranted;
    this.onTip = onTip;
  }

  // 进入面板：复查权限并重读历史；未同意隐私政策或非完整体验时连本地历史也不展示
  load(): void {
    const context: common.Context = this.contextProvider();
    Settings.init(context);
    if (!Settings.isPrivacyAgreed() || !SecurityState.isFull()) {
      this.stopWatch();
      this.setGranted(false);
      this.onItems([]);
      return;
    }
    this.refreshPermission();
    Clipboard.init(context);
    Clipboard.refresh();
    this.emitItems();
  }

  // 剪贴板是 user_grant 的受限权限，用户在设置里开启「自动收录」时才在宿主侧申请，键盘进程共享同一授权；
  // 每次重新加载设置都复查开关与授权，跟随系统设置或开关变化
  refreshPermission(): void {
    if (!Settings.isPrivacyAgreed() || !SecurityState.isFull() || PrivacyManager.isIncognito()
      || !Settings.getClipboardCollect()) {
      this.stopWatch();
      this.setGranted(false);
      return;
    }
    let granted: boolean = false;
    try {
      const info = bundleManager.getBundleInfoForSelfSync(bundleManager.BundleFlag.GET_BUNDLE_INFO_WITH_APPLICATION);
      const status: abilityAccessCtrl.GrantStatus = abilityAccessCtrl.createAtManager()
        .checkAccessTokenSync(info.appInfo.accessTokenId, PERMISSION_PASTEBOARD);
      granted = status === abilityAccessCtrl.GrantStatus.PERMISSION_GRANTED;
    } catch (error) {
      hilog.error(DOMAIN, TAG, 'check pasteboard permission failed: %{public}s', `${error}`);
    }
    this.setGranted(granted);
    if (granted) {
      this.startWatch();
    } else {
      this.stopWatch();
    }
  }

  // 有权限时静默读取系统剪贴板，内容变化才写入历史
  syncSystem(): void {
    if (!this.canCollect()) {
      return;
    }
    // 监听回调可能早于面板打开，先确保历史目录已初始化
    Clipboard.init(this.contextProvider());
    pasteboard.getSystemPasteboard().getData().then((data: pasteboard.PasteData) => {
      const text: string = this.primaryText(data);
      if (text.length === 0) {
        return;
      }
      const items: ClipboardItem[] = Clipboard.list();
      if (items.length > 0 && items[0].content === text) {
        return;
      }
      if (Clipboard.add(text)) {
        this.emitItems();
      }
    }).catch((error: BusinessError) => {
      hilog.error(DOMAIN, TAG, 'sync pasteboard failed: %{public}s', error.message);
    });
  }

  // 粘贴控件点击后系统已给临时授权，这里读取系统剪贴板并追加到历史
  readFromSystem(): void {
    // 未同意隐私政策时不允许任何剪贴板读取，即使系统已给出临时授权
    Settings.init(this.contextProvider());
    if (!Settings.isPrivacyAgreed()) {
      this.onTip('请先在应用内阅读并同意隐私政策');
      return;
    }
    if (!SecurityState.isFull()) {
      this.onTip('需开启完整体验模式后使用剪贴板');
      return;
    }
    if (PrivacyManager.isIncognito()) {
      this.onTip('无痕模式下已禁用剪贴板');
      return;
    }
    pasteboard.getSystemPasteboard().getData().then((data: pasteboard.PasteData) => {
      const text: string = this.primaryText(data);
      if (text.length === 0) {
        this.onTip('剪贴板没有文本内容');
        return;
      }
      if (Clipboard.add(text)) {
        this.emitItems();
        this.onTip('已加入剪贴板');
      } else {
        this.onTip('写入剪贴板历史失败');
      }
    }).catch((error: BusinessError) => {
      hilog.error(DOMAIN, TAG, 'read pasteboard failed: %{public}s', error.message);
      this.onTip('读取系统剪贴板失败');
    });
  }

  remove(id: string): void {
    if (Clipboard.remove(id)) {
      this.emitItems();
    }
  }

  clear(): void {
    if (Clipboard.clear()) {
      this.emitItems();
      this.onTip('已清空剪贴板');
    } else {
      this.onTip('清空剪贴板失败');
    }
  }

  stopWatch(): void {
    if (!this.watching) {
      return;
    }
    try {
      pasteboard.getSystemPasteboard().off('update', this.listener);
    } catch (error) {
      hilog.error(DOMAIN, TAG, 'unwatch pasteboard failed: %{public}s', `${error}`);
    }
    this.watching = false;
  }

  // 键盘进程常驻，监听系统剪贴板变化自动沉淀历史（与 iOS 一致）
  private startWatch(): void {
    if (!this.canCollect() || this.watching) {
      return;
    }
    this.listener = () => {
      this.syncSystem();
    };
    try {
      pasteboard.getSystemPasteboard().on('update', this.listener);
      this.watching = true;
    } catch (error) {
      hilog.error(DOMAIN, TAG, 'watch pasteboard failed: %{public}s', `${error}`);
    }
  }

  private canCollect(): boolean {
    return Settings.isPrivacyAgreed() && this.granted && !PrivacyManager.isIncognito()
      && SecurityState.isFull();
  }

  private setGranted(granted: boolean): void {
    this.granted = granted;
    this.onGranted(granted);
  }

  private emitItems(): void {
    this.onItems(Clipboard.list());
  }

  private primaryText(data: pasteboard.PasteData): string {
    try {
      return data.getPrimaryText();
    } catch (error) {
      hilog.error(DOMAIN, TAG, 'read primary text failed: %{public}s', `${error}`);
      return '';
    }
  }
}
