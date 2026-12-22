import { common } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { PageHeader } from '../components/PageHeader';
import { KeyboardGuide } from '../components/KeyboardGuide';
import {
  SettingsCard, SettingsDivider, SettingsNavRow, SettingsSectionTitle
} from '../components/SettingsUI';
import { Settings } from '../core/Settings';
import { PAGE_BG } from '../core/AppTheme';

const DOMAIN: number = 0x3200;
const TAG: string = 'YYIRime';

// 设置首页：输入 / 键盘 / 通用 / 关于 四分组，与 Android 设置页结构保持一致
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
            SettingsSectionTitle({ title: '输入' })
            SettingsCard() {
              SettingsNavRow({ title: '输入设置', onTap: () => this.open('pages/InputSettings') })
            }

            SettingsSectionTitle({ title: '键盘' })
            SettingsCard() {
              SettingsNavRow({ title: '键盘设置', onTap: () => this.open('pages/KeyboardSettings') })
              SettingsDivider()
              SettingsNavRow({ title: '按键效果', onTap: () => this.open('pages/KeyboardFeedbackSettings') })
            }

            SettingsSectionTitle({ title: '通用' })
            SettingsCard() {
              SettingsNavRow({ title: '剪贴板', onTap: () => this.open('pages/ClipboardSettings') })
              SettingsDivider()
              SettingsNavRow({ title: '其他', onTap: () => this.open('pages/OtherSettings') })
            }

            SettingsSectionTitle({ title: '关于' })
            SettingsCard() {
              SettingsNavRow({ title: '关于', onTap: () => this.open('pages/About') })
            }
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

      KeyboardGuide()
    }
    .width('100%')
    .height('100%')
    .backgroundColor(PAGE_BG)
  }
}
