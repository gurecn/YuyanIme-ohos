import { common } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { PageHeader } from '../components/PageHeader';
import {
  SettingsCard, SettingsDivider, SettingsFootnote, SettingsNavRow, SettingsSectionTitle
} from '../components/SettingsUI';
import { PrivacyManager } from '../core/PrivacyMode';
import { ImeGuide } from '../core/ImeGuide';
import { SecurityState } from '../core/SecurityState';
import { PAGE_BG } from '../core/AppTheme';

const DOMAIN: number = 0x3200;
const TAG: string = 'YYIRime';

@Entry
@Component
struct OtherSettings {
  @StorageLink('appForegroundTick') @Watch('onForegroundTick') private foregroundTick: number = 0;
  @State privacyDetail: string = '';
  @State fullExperience: boolean = true;

  aboutToAppear(): void {
    this.refreshDetail();
    this.syncFullExperience();
  }

  // 从三档页返回时刷新摘要，保证显示当前档位
  onPageShow(): void {
    this.refreshDetail();
    this.syncFullExperience();
  }

  onForegroundTick(): void {
    this.syncFullExperience();
  }

  private refreshDetail(): void {
    PrivacyManager.init(this.getUIContext().getHostContext() as common.Context);
    this.privacyDetail = PrivacyManager.detailOf(PrivacyManager.mode());
  }

  private syncFullExperience(): void {
    const context: common.Context = this.getUIContext().getHostContext() as common.Context;
    this.fullExperience = SecurityState.refresh(context);
  }

  private openFullExperienceSettings(): void {
    const context: common.Context = this.getUIContext().getHostContext() as common.Context;
    ImeGuide.openSettings(context);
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
          SettingsSectionTitle({ title: '隐私' })
          SettingsCard() {
            SettingsNavRow({
              title: '隐私模式',
              subtitle: this.privacyDetail,
              onTap: () => this.openPrivacy()
            })
            if (!this.fullExperience) {
              SettingsDivider()
              SettingsNavRow({
                title: '开启「完整体验模式」',
                subtitle: '前往系统设置开启，常用语、剪贴板和备份等功能才可正常使用',
                onTap: () => this.openFullExperienceSettings()
              })
            }
          }
          if (!this.fullExperience) {
            SettingsFootnote({ text: '开启路径：设置 → 输入法 → 语燕输入法 → 开启完整体验模式' })
          }

          SettingsSectionTitle({ title: '备份' })
          SettingsCard() {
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
