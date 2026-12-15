import { bundleManager, common } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { PageHeader } from '../components/PageHeader';
import { Settings } from '../core/Settings';
import {
  ARROW_COLOR, CARD_BG, DETAIL_COLOR, DIVIDER_COLOR, MUTED_COLOR, PAGE_BG, TITLE_COLOR
} from '../core/AppTheme';

const DOMAIN: number = 0x3200;
const TAG: string = 'YYIRime';
const REPO_URL: string = 'https://github.com/gurecn/YuyanIme-ohos';
const RATING_URL: string = 'https://appgallery.huawei.com/app/detail?id=com.yuyan.pinyin.hm';

// 关于页：应用信息（隐私政策、评分）与开源协议（协议、源代码）
@Entry
@Component
struct About {
  @State versionName: string = '1.0.0';

  aboutToAppear(): void {
    Settings.init(this.getUIContext().getHostContext() as common.Context);
    this.loadBundleInfo();
  }

  private loadBundleInfo(): void {
    try {
      const info: bundleManager.BundleInfo =
        bundleManager.getBundleInfoForSelfSync(bundleManager.BundleFlag.GET_BUNDLE_INFO_DEFAULT);
      this.versionName = info.versionName;
    } catch (error) {
      hilog.error(DOMAIN, TAG, 'read bundle info failed: %{public}s', `${error}`);
    }
  }

  // 仓库、协议全文与评分页都在应用外或独立页面，避免在关于页堆放大段文字
  private openRepo(): void {
    this.openExternal(REPO_URL, '无法打开链接');
  }

  private openRating(): void {
    this.openExternal(RATING_URL, '无法打开应用市场');
  }

  private openExternal(url: string, failure: string): void {
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
    context.openLink(url).catch((error: BusinessError) => {
      hilog.error(DOMAIN, TAG, 'open %{public}s failed: %{public}s', url, error.message);
      this.showToast(failure);
    });
  }

  private openLicense(): void {
    this.getUIContext().getRouter().pushUrl({ url: 'pages/License' }).catch((error: BusinessError) => {
      hilog.error(DOMAIN, TAG, 'open license page failed: %{public}s', error.message);
    });
  }

  private openPrivacy(): void {
    this.getUIContext().getRouter().pushUrl({ url: 'pages/Privacy' }).catch((error: BusinessError) => {
      hilog.error(DOMAIN, TAG, 'open privacy page failed: %{public}s', error.message);
    });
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
      PageHeader({ title: '关于', onBack: () => this.getUIContext().getRouter().back() })

      Scroll() {
        Column() {
          this.appHeader()

          this.sectionTitle('应用信息')
          Column() {
            this.linkRow('隐私政策', '', () => this.openPrivacy())
            this.rowDivider()
            this.linkRow('去 AppGallery 评分', '', () => this.openRating())
          }
          .width('100%')
          .backgroundColor(CARD_BG)

          this.sectionTitle('开源协议')
          Column() {
            this.linkRow('开源协议', 'BSD-3-Clause', () => this.openLicense())
            this.rowDivider()
            this.linkRow('源代码', 'GitHub', () => this.openRepo())
          }
          .width('100%')
          .backgroundColor(CARD_BG)

          Text('应用基于 BSD-3 协议开源，可自由分发与修改，但需保留版权声明。')
            .fontSize(12)
            .fontColor(MUTED_COLOR)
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
  appHeader() {
    Column({ space: 8 }) {
      Image($r('app.media.logo'))
        .width(76)
        .height(76)
        .borderRadius(18)
        .objectFit(ImageFit.Contain)
      Text('语燕输入法')
        .fontSize(18)
        .fontWeight(FontWeight.Medium)
        .fontColor(TITLE_COLOR)
      Text(`版本 ${this.versionName}`)
        .fontSize(13)
        .fontColor(DETAIL_COLOR)
    }
    .width('100%')
    .padding({ top: 36, bottom: 24 })
  }

  @Builder
  sectionTitle(title: string) {
    Text(title)
      .fontSize(12)
      .fontColor(MUTED_COLOR)
      .width('100%')
      .padding({ left: 16, top: 16, bottom: 8 })
  }

  @Builder
  linkRow(title: string, value: string, action: () => void) {
    Row() {
      Text(title)
        .fontSize(16)
        .fontColor(TITLE_COLOR)
      Blank()
      Text(value)
        .fontSize(14)
        .fontColor(DETAIL_COLOR)
      Text('›')
        .fontSize(20)
        .fontColor(ARROW_COLOR)
        .margin({ left: 6 })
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
