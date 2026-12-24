import { abilityAccessCtrl, bundleManager, common, PermissionRequestResult, Permissions } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { PageHeader } from '../components/PageHeader';
import {
  SettingsCard, SettingsDivider, SettingsFootnote, SettingsPreviewBox, SettingsSectionTitle, SettingsSliderRow,
  SettingsSwitchRow
} from '../components/SettingsUI';
import { ClipboardPreview } from '../components/previews/ClipboardPreview';
import { Settings } from '../core/Settings';
import { Clipboard } from '../core/Clipboard';
import { PrivacyManager } from '../core/PrivacyMode';
import { PAGE_BG } from '../core/AppTheme';

const DOMAIN: number = 0x3200;
const TAG: string = 'YYIRime';
const PERMISSION_PASTEBOARD: Permissions = 'ohos.permission.READ_PASTEBOARD';

@Entry
@Component
struct ClipboardSettings {
  @State listening: boolean = false;
  @State limit: number = Settings.DEFAULT_CLIPBOARD_LIMIT;
  @State incognito: boolean = false;
  @State consented: boolean = false;
  @State activePreview: string = '';
  @State previewTick: number = 0;
  @State switchSignal: number = 0;

  aboutToAppear(): void {
    const context: common.Context = this.getUIContext().getHostContext() as common.Context;
    Settings.init(context);
    PrivacyManager.init(context);
    this.incognito = PrivacyManager.isIncognito();
    this.limit = Settings.getClipboardLimit();
    this.syncListening();
  }

  // 从系统设置返回时权限可能已被收回，重新对齐开关状态
  onPageShow(): void {
    this.limit = Settings.getClipboardLimit();
    this.syncListening();
  }

  onPageHide(): void {
    this.activePreview = '';
  }

  private activatePreview(id: string): void {
    this.activePreview = id;
    this.previewTick++;
  }

  private syncListening(): void {
    this.consented = Settings.isPrivacyAgreed();
    if (!this.consented || !Settings.getClipboardCollect()) {
      this.listening = false;
      return;
    }
    const granted: boolean = this.isPasteboardGranted();
    this.listening = granted;
    if (!granted) {
      Settings.setClipboardCollect(false);
    }
  }

  private isPasteboardGranted(): boolean {
    try {
      const info = bundleManager.getBundleInfoForSelfSync(bundleManager.BundleFlag.GET_BUNDLE_INFO_WITH_APPLICATION);
      const status: abilityAccessCtrl.GrantStatus = abilityAccessCtrl.createAtManager()
        .checkAccessTokenSync(info.appInfo.accessTokenId, PERMISSION_PASTEBOARD);
      return status === abilityAccessCtrl.GrantStatus.PERMISSION_GRANTED;
    } catch (error) {
      hilog.error(DOMAIN, TAG, 'check pasteboard permission failed: %{public}s', `${error}`);
      return false;
    }
  }

  private forceListeningOff(): void {
    this.listening = true;
    this.listening = false;
    // 开关被拒绝时 isOn 可能没有变化，递增信号强制拨回真实状态
    this.switchSignal++;
  }

  private onListening(isOn: boolean): void {
    if (!this.consented) {
      this.forceListeningOff();
      this.showToast('请先在「设置 → 隐私政策」中同意隐私政策');
      return;
    }
    if (this.incognito) {
      this.forceListeningOff();
      this.showToast('无痕模式下已禁用剪贴板');
      return;
    }
    if (!isOn) {
      this.listening = false;
      Settings.setClipboardCollect(false);
      this.activatePreview('clip');
      return;
    }
    if (this.isPasteboardGranted()) {
      this.listening = true;
      Settings.setClipboardCollect(true);
      this.activatePreview('clip');
      return;
    }
    this.requestPasteboardPermission().then((granted: boolean) => {
      Settings.setClipboardCollect(granted);
      if (granted) {
        this.listening = true;
        this.activatePreview('clip');
      } else {
        this.forceListeningOff();
        this.showToast('未获得剪贴板权限，已保持关闭');
      }
    });
  }

  private requestPasteboardPermission(): Promise<boolean> {
    // 权限申请必须发生在用户同意隐私政策之后
    if (!Settings.isPrivacyAgreed()) {
      return Promise.resolve(false);
    }
    const context: common.UIAbilityContext = this.getUIContext().getHostContext() as common.UIAbilityContext;
    return abilityAccessCtrl.createAtManager()
      .requestPermissionsFromUser(context, [PERMISSION_PASTEBOARD])
      .then((result: PermissionRequestResult) => {
        return result.authResults.length > 0 &&
          result.authResults[0] === abilityAccessCtrl.GrantStatus.PERMISSION_GRANTED;
      })
      .catch((error: BusinessError) => {
        hilog.error(DOMAIN, TAG, 'request pasteboard permission failed: %{public}s', error.message);
        return false;
      });
  }

  private onListeningBlocked(): void {
    if (!this.consented) {
      this.showToast('请先在「设置 → 隐私政策」中同意隐私政策');
      return;
    }
    if (this.incognito) {
      this.showToast('无痕模式下已禁用剪贴板');
    }
  }

  private onLimitPreview(value: number): void {
    this.limit = Math.round(value);
  }

  private onLimitCommit(value: number): void {
    const limit: number = Math.max(Settings.CLIPBOARD_LIMIT_MIN,
      Math.min(Settings.CLIPBOARD_LIMIT_MAX, Math.round(value)));
    this.limit = limit;
    Settings.setClipboardLimit(limit);
    const context: common.Context = this.getUIContext().getHostContext() as common.Context;
    Clipboard.init(context);
    Clipboard.refresh();
    Clipboard.trim(limit);
  }

  private onLimitReset(): void {
    this.onLimitCommit(Settings.DEFAULT_CLIPBOARD_LIMIT);
    this.activatePreview('clip');
  }

  private showToast(message: string): void {
    try {
      this.getUIContext().getPromptAction().showToast({ message: message });
    } catch (error) {
      hilog.error(DOMAIN, TAG, 'show toast failed: %{public}s', `${error}`);
    }
  }

  build() {
    Column() {
      PageHeader({ title: '剪贴板', onBack: () => this.getUIContext().getRouter().back() })

      Scroll() {
        Column() {
          if (this.incognito) {
            SettingsFootnote({ text: '无痕模式下剪贴板已禁用，切换到正常或隐私模式后可用' })
          }

          SettingsSectionTitle({ title: '剪贴板' })
          SettingsCard() {
            SettingsPreviewBox() {
              ClipboardPreview({
                active: this.activePreview === 'clip',
                trigger: this.previewTick,
                historyEnabled: this.listening,
                historyLimit: this.limit,
                onRequestPlay: () => this.activatePreview('clip')
              })
            }
            SettingsDivider()
            SettingsSwitchRow({
              title: '记录剪贴板历史',
              subtitle: this.consented ? '开启时申请读取权限，自动收录复制过的文字' : '同意隐私政策后才能开启',
              isOn: this.listening,
              rowEnabled: !this.incognito && this.consented,
              syncSignal: this.switchSignal,
              onToggle: (isOn: boolean) => this.onListening(isOn),
              onReset: () => this.onListening(true),
              onDisabledTap: () => this.onListeningBlocked()
            })
            SettingsDivider()
            SettingsSliderRow({
              title: '历史条数',
              unit: ' 条',
              min: Settings.CLIPBOARD_LIMIT_MIN,
              max: Settings.CLIPBOARD_LIMIT_MAX,
              step: 10,
              defaultValue: Settings.DEFAULT_CLIPBOARD_LIMIT,
              value: this.limit,
              rowEnabled: this.listening && !this.incognito,
              onPreviewStart: () => this.activatePreview('clip'),
              onPreviewValue: (value: number) => this.onLimitPreview(value),
              onCommit: (value: number) => this.onLimitCommit(value),
              onReset: () => this.onLimitReset()
            })
          }

          SettingsFootnote({ text: '关闭后不再自动收录，键盘剪贴板面板仍可用系统「粘贴」按钮按需读取。' })
        }
        .width('100%')
        .padding({ bottom: 24 })
      }
      .layoutWeight(1)
      .scrollBar(BarState.Off)
      .align(Alignment.Top)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(PAGE_BG)
  }
}
