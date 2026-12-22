import { bundleManager, common } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { PageHeader } from '../components/PageHeader';
import {
  SettingsAppHeader, SettingsCard, SettingsDivider, SettingsFootnote, SettingsNavRow, SettingsSectionTitle
} from '../components/SettingsUI';
import { Settings } from '../core/Settings';
import { PAGE_BG } from '../core/AppTheme';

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
          SettingsAppHeader({ name: '语燕输入法', version: `版本 ${this.versionName}` })

          SettingsSectionTitle({ title: '应用信息' })
          SettingsCard() {
            SettingsNavRow({ title: '隐私政策', onTap: () => this.openPrivacy() })
            SettingsDivider()
            SettingsNavRow({ title: '去 AppGallery 评分', onTap: () => this.openRating() })
          }

          SettingsSectionTitle({ title: '开源协议' })
          SettingsCard() {
            SettingsNavRow({ title: '开源协议', value: 'BSD-3-Clause', onTap: () => this.openLicense() })
            SettingsDivider()
            SettingsNavRow({ title: '源代码', value: 'GitHub', onTap: () => this.openRepo() })
          }

          SettingsFootnote({ text: '应用基于 BSD-3 协议开源，可自由分发与修改，但需保留版权声明。' })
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
