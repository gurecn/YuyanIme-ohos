import { common } from '@kit.AbilityKit';
import { KeyboardAvoidMode } from '@kit.ArkUI';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { GuideMode, ImeGuide } from '../core/ImeGuide';

const DOMAIN: number = 0x3200;
const TAG: string = 'YYIRime';
const GUIDE_INPUT_ID: string = 'yuyan_guide_input';

// 参考 iOS YYIKeyboardGuideVC：未启用时引导去系统设置开启，启用后引导切换到语燕输入法
@Component
export struct KeyboardGuide {
  @StorageLink('appForegroundTick') @Watch('onForegroundTick') private foregroundTick: number = 0;
  @State private mode: GuideMode = GuideMode.HIDDEN;
  @State private tipUp: boolean = false;
  private pollTimer: number = -1;
  private evalSeq: number = 0;
  private inputFocused: boolean = false;
  private prevAvoidMode: KeyboardAvoidMode | undefined = undefined;

  aboutToAppear(): void {
    this.evaluate();
  }

  aboutToDisappear(): void {
    this.stopPolling();
  }

  // 应用回到前台（含从系统设置返回）时重新判断一次
  onForegroundTick(): void {
    this.evaluate();
  }

  // 状态判定包含异步的安全模式查询，用序号丢弃过期的结果
  private evaluate(): void {
    const seq: number = ++this.evalSeq;
    ImeGuide.mode().then((next: GuideMode) => {
      if (seq === this.evalSeq) {
        this.applyMode(next);
      }
    }).catch((error: Error) => {
      hilog.error(DOMAIN, TAG, 'evaluate guide failed: %{public}s', error.message);
    });
  }

  private applyMode(next: GuideMode): void {
    if (next === this.mode) {
      return;
    }
    // 切换前先清理上一个状态占用的轮询、焦点与键盘避让方式
    this.stopPolling();
    this.releaseFocus();
    this.restoreAvoidMode();
    this.mode = next;
    if (next === GuideMode.ACTIVATE) {
      this.tipUp = false;
      // 用 RESIZE 而不是默认的 OFFSET：键盘弹出时顶部引导插画保持不动，只压缩下方留白
      this.useResizeAvoidMode();
      this.startPolling();
      this.focusInput();
    }
  }

  // 切换引导期间轮询当前输入法，切到语燕后自动收起
  private startPolling(): void {
    if (this.pollTimer !== -1) {
      return;
    }
    this.pollTimer = setInterval(() => {
      this.tipUp = !this.tipUp;
      this.evaluate();
    }, 900);
  }

  private stopPolling(): void {
    if (this.pollTimer !== -1) {
      clearInterval(this.pollTimer);
      this.pollTimer = -1;
    }
  }

  private focusInput(): void {
    setTimeout(() => {
      try {
        this.getUIContext().getFocusController().requestFocus(GUIDE_INPUT_ID);
        this.inputFocused = true;
      } catch (error) {
        hilog.error(DOMAIN, TAG, 'focus guide input failed: %{public}s', `${error}`);
      }
    }, 300);
  }

  private releaseFocus(): void {
    if (!this.inputFocused) {
      return;
    }
    this.inputFocused = false;
    try {
      this.getUIContext().getFocusController().clearFocus();
    } catch (error) {
      hilog.error(DOMAIN, TAG, 'clear guide focus failed: %{public}s', `${error}`);
    }
  }

  private useResizeAvoidMode(): void {
    if (this.prevAvoidMode !== undefined) {
      return;
    }
    try {
      const uiContext = this.getUIContext();
      this.prevAvoidMode = uiContext.getKeyboardAvoidMode();
      uiContext.setKeyboardAvoidMode(KeyboardAvoidMode.RESIZE);
    } catch (error) {
      hilog.error(DOMAIN, TAG, 'set resize avoid mode failed: %{public}s', `${error}`);
    }
  }

  private restoreAvoidMode(): void {
    const previous: KeyboardAvoidMode | undefined = this.prevAvoidMode;
    if (previous === undefined) {
      return;
    }
    this.prevAvoidMode = undefined;
    try {
      this.getUIContext().setKeyboardAvoidMode(previous);
    } catch (error) {
      hilog.error(DOMAIN, TAG, 'restore avoid mode failed: %{public}s', `${error}`);
    }
  }

  private hide(): void {
    this.stopPolling();
    this.releaseFocus();
    this.restoreAvoidMode();
    this.mode = GuideMode.HIDDEN;
  }

  private openSettings(): void {
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
    ImeGuide.openSettings(context);
  }

  build() {
    if (this.mode === GuideMode.ENABLE) {
      this.enableView()
    } else if (this.mode === GuideMode.ACTIVATE) {
      this.activateView()
    } else if (this.mode === GuideMode.FULL_REQUIRED) {
      this.fullView()
    }
  }

  @Builder
  closeBar() {
    Row() {
      Blank()
      Text('✕')
        .fontSize(20)
        .fontColor('#9A9A9A')
        .width(44)
        .height(44)
        .textAlign(TextAlign.Center)
        .onClick(() => this.hide())
    }
    .width('100%')
    .padding({ top: 8, right: 8 })
  }

  @Builder
  enableView() {
    Column() {
      this.closeBar()
      Column() {
        Text('启用语燕输入法')
          .fontSize(24)
          .fontWeight(FontWeight.Medium)
          .fontColor('#131415')
          .margin({ top: 24 })
        Text('在系统设置的「输入法」中开启语燕输入法，开启后即可在键盘中选择使用')
          .fontSize(14)
          .fontColor('#888888')
          .textAlign(TextAlign.Center)
          .lineHeight(22)
          .margin({ top: 12, left: 32, right: 32 })
        this.enableCard()
        Blank()
        Column() {
          this.guideButton('去设置', () => this.openSettings())
        }
        .margin({ bottom: 40 })
      }
      .layoutWeight(1)
      .width('100%')
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#FFFFFF')
  }

  @Builder
  enableCard() {
    Row() {
      Image($r('app.media.logo'))
        .width(46)
        .height(46)
        .borderRadius(12)
        .objectFit(ImageFit.Cover)
      Column({ space: 4 }) {
        Text('语燕输入法')
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor('#131415')
        Text('系统输入法')
          .fontSize(12)
          .fontColor('#888888')
      }
      .alignItems(HorizontalAlign.Start)
      .margin({ left: 12 })
      .layoutWeight(1)
      Stack({ alignContent: Alignment.End }) {
        Row()
          .width(46)
          .height(26)
          .borderRadius(13)
          .backgroundColor('#2891FF')
        Row()
          .width(22)
          .height(22)
          .borderRadius(11)
          .backgroundColor('#FFFFFF')
          .margin({ right: 2 })
      }
      .width(46)
      .height(26)
    }
    .width('82%')
    .padding({ left: 16, right: 16, top: 16, bottom: 16 })
    .backgroundColor('#F6F7F9')
    .borderRadius(18)
    .margin({ top: 36 })
  }

  @Builder
  activateView() {
    Column() {
      this.closeBar()
      Column() {
        Text('切换到语燕输入法')
          .fontSize(24)
          .fontWeight(FontWeight.Medium)
          .fontColor('#131415')
          .margin({ top: 8 })
        Text('点击键盘上的切换按钮，在列表中选择「语燕输入法」')
          .fontSize(14)
          .fontColor('#888888')
          .textAlign(TextAlign.Center)
          .lineHeight(22)
          .margin({ top: 12, left: 24, right: 24 })
        this.switchCard()
        Blank()
        this.tipCapsule()
        TextInput({ placeholder: '点击这里唤起键盘' })
          .id(GUIDE_INPUT_ID)
          .height(46)
          .borderRadius(12)
          .backgroundColor('#F2F3F5')
          .fontSize(15)
          .margin({ top: 14, bottom: 12 })
          .onFocus(() => {
            this.inputFocused = true;
          })
      }
      .layoutWeight(1)
      .width('100%')
      .padding({ left: 24, right: 24 })
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#FFFFFF')
  }

  @Builder
  switchCard() {
    Column() {
      this.switchRow('简体拼音', false)
      Divider().strokeWidth(0.5).color('#E9E9E9')
      this.switchRow('English (US)', false)
      Divider().strokeWidth(0.5).color('#E9E9E9')
      this.switchRow('语燕输入法', true)
    }
    .width(230)
    .borderRadius(12)
    .clip(true)
    .backgroundColor('#FFFFFF')
    .shadow({ radius: 18, color: '#1A000000', offsetY: 8 })
    .margin({ top: 28 })
  }

  @Builder
  switchRow(label: string, active: boolean) {
    Row() {
      Text(label)
        .fontSize(15)
        .fontColor(active ? '#FFFFFF' : '#131415')
    }
    .width('100%')
    .height(44)
    .justifyContent(FlexAlign.Center)
    .backgroundColor(active ? '#2891FF' : '#FFFFFF')
  }

  @Builder
  tipCapsule() {
    Row() {
      Text('点击键盘上的切换按钮')
        .fontSize(13)
        .fontColor('#FFFFFF')
    }
    .padding({ left: 16, right: 16, top: 9, bottom: 9 })
    .backgroundColor('#2891FF')
    .borderRadius(18)
    .translate({ y: this.tipUp ? 0 : 6 })
    .animation({ duration: 600, curve: Curve.EaseInOut })
  }

  @Builder
  fullView() {
    Column() {
      this.closeBar()
      Column() {
        Text('开启完整体验模式')
          .fontSize(24)
          .fontWeight(FontWeight.Medium)
          .fontColor('#131415')
          .margin({ top: 24 })
        Text('语燕输入法当前为「基础模式」。系统在基础模式下不允许第三方输入法弹出键盘，请在设置中开启「完整体验模式」后再使用')
          .fontSize(14)
          .fontColor('#888888')
          .textAlign(TextAlign.Center)
          .lineHeight(22)
          .margin({ top: 12, left: 28, right: 28 })
        this.fullCard()
        Blank()
        Column() {
          this.guideButton('去设置', () => this.openSettings())
          Text('设置 › 输入法 › 语燕输入法 › 开启完整体验模式')
            .fontSize(12)
            .fontColor('#9A9A9A')
            .margin({ top: 14 })
        }
        .margin({ bottom: 40 })
      }
      .layoutWeight(1)
      .width('100%')
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#FFFFFF')
  }

  @Builder
  fullCard() {
    Row() {
      Image($r('app.media.logo'))
        .width(46)
        .height(46)
        .borderRadius(12)
        .objectFit(ImageFit.Cover)
      Column({ space: 4 }) {
        Text('语燕输入法')
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor('#131415')
        Text('完整体验模式')
          .fontSize(12)
          .fontColor('#888888')
      }
      .alignItems(HorizontalAlign.Start)
      .margin({ left: 12 })
      .layoutWeight(1)
      Stack({ alignContent: Alignment.Start }) {
        Row()
          .width(46)
          .height(26)
          .borderRadius(13)
          .backgroundColor('#D9DCE1')
        Row()
          .width(22)
          .height(22)
          .borderRadius(11)
          .backgroundColor('#FFFFFF')
          .margin({ left: 2 })
      }
      .width(46)
      .height(26)
    }
    .width('82%')
    .padding({ left: 16, right: 16, top: 16, bottom: 16 })
    .backgroundColor('#F6F7F9')
    .borderRadius(18)
    .margin({ top: 36 })
  }

  @Builder
  guideButton(text: string, action: () => void) {
    Row() {
      Text(text)
        .fontSize(17)
        .fontWeight(FontWeight.Medium)
        .fontColor('#FFFFFF')
    }
    .width('72%')
    .height(48)
    .justifyContent(FlexAlign.Center)
    .borderRadius(24)
    .linearGradient({ angle: 90, colors: [['#2869FF', 0.0], ['#2891FF', 1.0]] })
    .onClick(action)
  }
}
