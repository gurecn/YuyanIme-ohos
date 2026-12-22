import { common } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { PageHeader } from '../components/PageHeader';
import { SettingsCard, SettingsDivider, SettingsNavRow } from '../components/SettingsUI';
import { PrivacyManager } from '../core/PrivacyMode';
import { PAGE_BG } from '../core/AppTheme';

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

  private openExport(): void {
    this.getUIContext().getRouter().pushUrl({ url: 'pages/ExportUserData' })
      .catch((error: BusinessError) => {
        hilog.error(DOMAIN, TAG, 'open export failed: %{public}s', error.message);
      });
  }

  private openImport(): void {
    this.getUIContext().getRouter().pushUrl({ url: 'pages/ImportUserData' })
      .catch((error: BusinessError) => {
        hilog.error(DOMAIN, TAG, 'open import failed: %{public}s', error.message);
      });
  }

  build() {
    Column() {
      PageHeader({ title: '其他', onBack: () => this.getUIContext().getRouter().back() })

      Scroll() {
        Column() {
          SettingsCard() {
            SettingsNavRow({
              title: '隐私模式',
              subtitle: this.privacyDetail,
              onTap: () => this.openPrivacy()
            })
            SettingsDivider()
            SettingsNavRow({
              title: '导出用户数据',
              subtitle: '按模块导出设置、键盘布局与剪贴板，系统词库与 opencc 不打包',
              onTap: () => this.openExport()
            })
            SettingsDivider()
            SettingsNavRow({
              title: '导入用户数据',
              subtitle: '从备份 zip 恢复设置、键盘布局与剪贴板，可选模块与合并 / 覆盖',
              onTap: () => this.openImport()
            })
          }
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
