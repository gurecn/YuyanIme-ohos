import { common } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { PageHeader } from '../components/PageHeader';
import { PrivacyManager } from '../core/PrivacyMode';
import { ARROW_COLOR, CARD_BG, DETAIL_COLOR, PAGE_BG, TITLE_COLOR } from '../core/AppTheme';

const DOMAIN: number = 0x3200;
const TAG: string = 'YYIRime';

@Entry
@Component
struct OtherSettings {
  @State privacyDetail: string = '';

  aboutToAppear(): void {
    this.refreshDetail();
  }

  // 从三档页返回时刷新摘要，保证显示当前档位
  onPageShow(): void {
    this.refreshDetail();
  }

  private refreshDetail(): void {
    PrivacyManager.init(this.getUIContext().getHostContext() as common.Context);
    this.privacyDetail = PrivacyManager.detailOf(PrivacyManager.mode());
  }

  private openPrivacy(): void {
    this.getUIContext().getRouter().pushUrl({ url: 'pages/PrivacyModeSettings' })
      .catch((error: BusinessError) => {
        hilog.error(DOMAIN, TAG, 'open privacy failed: %{public}s', error.message);
      });
  }

  build() {
    Column() {
      PageHeader({ title: '其他', onBack: () => this.getUIContext().getRouter().back() })

      Scroll() {
        Column() {
          Column() {
            Row() {
              Column({ space: 3 }) {
                Text('隐私模式')
                  .fontSize(16)
                  .fontColor(TITLE_COLOR)
                Text(this.privacyDetail)
                  .fontSize(12)
                  .fontColor(DETAIL_COLOR)
                  .maxLines(2)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1)

              Text('›')
                .fontSize(20)
                .fontColor(ARROW_COLOR)
                .margin({ left: 8 })
            }
            .width('100%')
            .constraintSize({ minHeight: 54 })
            .padding({ left: 16, right: 12, top: 12, bottom: 12 })
            .onClick(() => this.openPrivacy())
          }
          .width('100%')
          .backgroundColor(CARD_BG)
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
  }
}
