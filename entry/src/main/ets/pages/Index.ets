import { common } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { PageHeader } from '../components/PageHeader';
import { KeyboardGuide } from '../components/KeyboardGuide';
import { Settings } from '../core/Settings';

const DOMAIN: number = 0x3200;
const TAG: string = 'YYIRime';
const PAGE_BG: string = '#F5F5F5';
const CARD_BG: string = '#FFFFFF';
const TITLE_COLOR: string = '#131415';
const ARROW_COLOR: string = '#C7C7CC';
const DIVIDER_COLOR: string = '#E5E5E5';

// 主界面与 iOS YYISettingVC 一致：第一组为功能设置，第二组为其他与关于
@Entry
@Component
struct Index {
  aboutToAppear(): void {
    const context: common.Context = this.getUIContext().getHostContext() as common.Context;
    Settings.init(context);
    // 只有从未表态才回同意页；「暂不同意」是有效选择，允许停留在受限模式
    if (!Settings.isPrivacyAgreed() && !Settings.isPrivacyDeclined()) {
      this.getUIContext().getRouter().replaceUrl({ url: 'pages/PrivacyConsent' })
        .catch((error: BusinessError) => {
          hilog.error(DOMAIN, TAG, 'redirect privacy consent failed: %{public}s', error.message);
        });
      return;
    }
  }

  private open(url: string): void {
    this.getUIContext().getRouter().pushUrl({ url: url }).catch((error: BusinessError) => {
      hilog.error(DOMAIN, TAG, 'open %{public}s failed: %{public}s', url, error.message);
    });
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      Column() {
        PageHeader({ title: '设置', showBack: false })

        Scroll() {
          Column() {
            Column() {
              this.settingRow('输入设置', () => this.open('pages/InputSettings'))
              this.rowDivider()
              this.settingRow('键盘设置', () => this.open('pages/KeyboardSettings'))
              this.rowDivider()
              this.settingRow('剪贴板', () => this.open('pages/ClipboardSettings'))
            }
            .width('100%')
            .backgroundColor(CARD_BG)

            Column() {
              this.settingRow('其他', () => this.open('pages/OtherSettings'))
              this.rowDivider()
              // 暂不同意时再次进入同意页，保留随时同意的入口
              this.settingRow('隐私政策', () => this.open(Settings.isPrivacyAgreed() ? 'pages/Privacy' : 'pages/PrivacyConsent'))
              this.rowDivider()
              this.settingRow('关于', () => this.open('pages/About'))
            }
            .width('100%')
            .backgroundColor(CARD_BG)
            .margin({ top: 10 })
          }
          .width('100%')
          .padding({ top: 10, bottom: 24 })
        }
        .layoutWeight(1)
        .scrollBar(BarState.Off)
        .align(Alignment.Top)
      }
      .width('100%')
      .height('100%')
      .backgroundColor(PAGE_BG)

      KeyboardGuide()
    }
    .width('100%')
    .height('100%')
    .backgroundColor(PAGE_BG)
  }

  @Builder
  settingRow(title: string, action: () => void) {
    Row() {
      Text(title)
        .fontSize(16)
        .fontColor(TITLE_COLOR)
      Blank()
      Text('›')
        .fontSize(20)
        .fontColor(ARROW_COLOR)
    }
    .width('100%')
    .height(54)
    .padding({ left: 16, right: 12 })
    .onClick(action)
  }

  @Builder
  rowDivider() {
    Divider()
      .strokeWidth(0.5)
      .color(DIVIDER_COLOR)
      .margin({ left: 16 })
  }
}
