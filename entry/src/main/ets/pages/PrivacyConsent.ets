import { common } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { Settings } from '../core/Settings';

const DOMAIN: number = 0x3200;
const TAG: string = 'YYIRime';
const PAGE_BG: string = '#F5F5F5';
const CARD_BG: string = '#FFFFFF';
const TITLE_COLOR: string = '#131415';
const BODY_COLOR: string = '#333333';
const MUTED_COLOR: string = '#888888';
const LINK_COLOR: string = '#2891FF';
const BORDER_COLOR: string = '#D9DCE1';

// 首次启动的隐私政策同意页：未同意前不初始化任何采集能力，剪贴板与权限申请都以这里为门槛
@Entry
@Component
struct PrivacyConsent {
  aboutToAppear(): void {
    const context: common.Context = this.getUIContext().getHostContext() as common.Context;
    Settings.init(context);
    if (Settings.isPrivacyAgreed()) {
      this.enterApp();
    }
  }

  private enterApp(): void {
    this.getUIContext().getRouter().replaceUrl({ url: 'pages/Index' })
      .catch((error: BusinessError) => {
        hilog.error(DOMAIN, TAG, 'open index failed: %{public}s', error.message);
      });
  }

  private openPolicy(): void {
    this.getUIContext().getRouter().pushUrl({ url: 'pages/Privacy' })
      .catch((error: BusinessError) => {
        hilog.error(DOMAIN, TAG, 'open privacy failed: %{public}s', error.message);
      });
  }

  private agree(): void {
    const context: common.Context = this.getUIContext().getHostContext() as common.Context;
    Settings.init(context);
    Settings.setPrivacyAgreed(true);
    Settings.setPrivacyDeclined(false);
    hilog.info(DOMAIN, TAG, 'privacy policy agreed');
    this.enterApp();
  }

  // 暂不同意也进入应用：输入法与设置可用，但剪贴板历史与相关权限保持关闭
  private decline(): void {
    const context: common.Context = this.getUIContext().getHostContext() as common.Context;
    Settings.init(context);
    Settings.setPrivacyDeclined(true);
    Settings.setPrivacyAgreed(false);
    hilog.info(DOMAIN, TAG, 'privacy policy declined, entering restricted mode');
    this.enterApp();
  }

  build() {
    Column() {
      Scroll() {
        Column() {
          Image($r('app.media.logo'))
            .width(76)
            .height(76)
            .borderRadius(18)
            .objectFit(ImageFit.Contain)
            .margin({ top: 48 })

          Text('欢迎使用语燕输入法')
            .fontSize(22)
            .fontWeight(FontWeight.Medium)
            .fontColor(TITLE_COLOR)
            .margin({ top: 20 })

          Text('在使用前，请您仔细阅读并同意《语燕输入法隐私政策》')
            .fontSize(14)
            .fontColor(MUTED_COLOR)
            .textAlign(TextAlign.Center)
            .lineHeight(22)
            .margin({ top: 10, left: 24, right: 24 })

          Column({ space: 10 }) {
            this.body('本输入法不提供注册与登录功能，无需账号即可使用全部功能。')
            this.body('所有输入内容、设置与剪贴板历史均仅保存在本机，不会上传到任何服务器。')
            this.body('剪贴板读取权限默认不申请：只有在您同意本政策并主动开启「记录剪贴板历史」后，才会向您申请权限；未开启时不会读取系统剪贴板。')
            this.body('您有权不同意本政策；不同意后仍可正常使用输入法与设置，但剪贴板历史与相关权限将保持关闭，您可随时在本页重新同意。')
          }
          .width('100%')
          .padding(16)
          .backgroundColor(CARD_BG)
          .borderRadius(16)
          .alignItems(HorizontalAlign.Start)
          .margin({ top: 24 })

          Text('《语燕输入法隐私政策》')
            .fontSize(14)
            .fontColor(LINK_COLOR)
            .margin({ top: 18, bottom: 24 })
            .onClick(() => this.openPolicy())
        }
        .width('100%')
        .alignItems(HorizontalAlign.Center)
      }
      .layoutWeight(1)
      .scrollBar(BarState.Off)
      .align(Alignment.Top)

      Row({ space: 12 }) {
        Row() {
          Text('暂不同意')
            .fontSize(17)
            .fontColor(MUTED_COLOR)
        }
        .layoutWeight(1)
        .height(48)
        .justifyContent(FlexAlign.Center)
        .borderRadius(24)
        .border({ width: 1, color: BORDER_COLOR })
        .onClick(() => this.decline())

        Row() {
          Text('同意并继续')
            .fontSize(17)
            .fontWeight(FontWeight.Medium)
            .fontColor('#FFFFFF')
        }
        .layoutWeight(1)
        .height(48)
        .justifyContent(FlexAlign.Center)
        .borderRadius(24)
        .linearGradient({ angle: 90, colors: [['#2869FF', 0.0], ['#2891FF', 1.0]] })
        .onClick(() => this.agree())
      }
      .width('100%')
      .padding({ left: 24, right: 24, bottom: 28 })
    }
    .width('100%')
    .height('100%')
    .backgroundColor(PAGE_BG)
  }

  @Builder
  body(text: string) {
    Text(text)
      .fontSize(13)
      .fontColor(BODY_COLOR)
      .lineHeight(21)
      .width('100%')
      .textAlign(TextAlign.Start)
  }
}
