import { abilityAccessCtrl, bundleManager, common, PermissionRequestResult, Permissions } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { PageHeader } from '../components/PageHeader';
import { Settings } from '../core/Settings';
import { Clipboard } from '../core/Clipboard';
import { PrivacyManager } from '../core/PrivacyMode';

const DOMAIN: number = 0x3200;
const TAG: string = 'YYIRime';
const PERMISSION_PASTEBOARD: Permissions = 'ohos.permission.READ_PASTEBOARD';
const PAGE_BG: string = '#F5F5F5';
const CARD_BG: string = '#FFFFFF';
const TITLE_COLOR: string = '#131415';
const DISABLED_COLOR: string = '#B8B8B8';
const SECTION_COLOR: string = '#888888';
const DIVIDER_COLOR: string = '#E5E5E5';
const TRACK_COLOR: string = '#E8E8E8';
const SWITCH_COLOR: string = '#2891FF';

@Entry
@Component
struct ClipboardSettings {
  @State listening: boolean = false;
  @State limit: number = Settings.DEFAULT_CLIPBOARD_LIMIT;
  @State incognito: boolean = false;
  @State consented: boolean = false;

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
      return;
    }
    if (this.isPasteboardGranted()) {
      this.listening = true;
      Settings.setClipboardCollect(true);
      return;
    }
    this.requestPasteboardPermission().then((granted: boolean) => {
      Settings.setClipboardCollect(granted);
      if (granted) {
        this.listening = true;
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

  private onLimitChange(value: number, mode: SliderChangeMode): void {
    const limit: number = Math.round(value);
    this.limit = limit;
    if (mode !== SliderChangeMode.End && mode !== SliderChangeMode.Click) {
      return;
    }
    Settings.setClipboardLimit(limit);
    const context: common.Context = this.getUIContext().getHostContext() as common.Context;
    Clipboard.init(context);
    Clipboard.refresh();
    Clipboard.trim(limit);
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
            Text('无痕模式下剪贴板已禁用，切换到正常或隐私模式后可用')
              .fontSize(12)
              .fontColor(SECTION_COLOR)
              .width('100%')
              .padding({ left: 16, right: 16, top: 12 })
          }

          Column() {
            Row() {
              Column({ space: 2 }) {
                Text('记录剪贴板历史')
                  .fontSize(16)
                  .fontColor(this.incognito ? DISABLED_COLOR : TITLE_COLOR)
                Text(this.consented ? '开启时申请读取权限，自动收录复制过的文字' : '同意隐私政策后才能开启')
                  .fontSize(12)
                  .fontColor(SECTION_COLOR)
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1)

              Toggle({ type: ToggleType.Switch, isOn: this.listening })
                .selectedColor(SWITCH_COLOR)
                .enabled(!this.incognito && this.consented)
                .hitTestBehavior(this.consented ? HitTestMode.Default : HitTestMode.None)
                .onChange((isOn: boolean) => this.onListening(isOn))
            }
            .width('100%')
            .height(64)
            .padding({ left: 16, right: 16 })
            .onClick(() => {
              if (!this.consented) {
                this.showToast('请先在「设置 → 隐私政策」中同意隐私政策');
              }
            })

            this.rowDivider()

            Row() {
              Text('历史条数')
                .fontSize(16)
                .fontColor(this.listening && !this.incognito ? TITLE_COLOR : DISABLED_COLOR)
              Blank()
              Text(`${this.limit} 条`)
                .fontSize(14)
                .fontColor(SECTION_COLOR)
            }
            .width('100%')
            .height(54)
            .padding({ left: 16, right: 16 })

            Row({ space: 8 }) {
              Text(`${Settings.CLIPBOARD_LIMIT_MIN}`).fontSize(12).fontColor(SECTION_COLOR)
              Slider({
                value: this.limit,
                min: Settings.CLIPBOARD_LIMIT_MIN,
                max: Settings.CLIPBOARD_LIMIT_MAX,
                step: 10
              })
                .layoutWeight(1)
                .selectedColor(SWITCH_COLOR)
                .trackColor(TRACK_COLOR)
                .enabled(this.listening && !this.incognito)
                .opacity(this.listening && !this.incognito ? 1 : 0.4)
                .onChange((value: number, mode: SliderChangeMode) => this.onLimitChange(value, mode))
              Text(`${Settings.CLIPBOARD_LIMIT_MAX}`).fontSize(12).fontColor(SECTION_COLOR)
            }
            .width('100%')
            .height(44)
            .padding({ left: 16, right: 16 })
          }
          .width('100%')
          .backgroundColor(CARD_BG)
          .margin({ top: 10 })

          Text('关闭后不再自动收录，键盘剪贴板面板仍可用系统「粘贴」按钮按需读取。')
            .fontSize(12)
            .fontColor(SECTION_COLOR)
            .lineHeight(18)
            .width('100%')
            .padding({ left: 16, right: 16, top: 10 })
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

  @Builder
  rowDivider() {
    Divider()
      .strokeWidth(0.5)
      .color(DIVIDER_COLOR)
      .margin({ left: 16 })
  }
}
