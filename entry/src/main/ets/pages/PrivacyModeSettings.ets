import { common } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { PageHeader } from '../components/PageHeader';
import { PrivacyManager, PrivacyMode } from '../core/PrivacyMode';
import {
  ACCENT_COLOR, CARD_BG, DETAIL_COLOR, DIVIDER_COLOR, MUTED_COLOR, PAGE_BG, TITLE_COLOR
} from '../core/AppTheme';

const DOMAIN: number = 0x3200;
const TAG: string = 'YYIRime';

const MODES: number[] = [PrivacyMode.Normal, PrivacyMode.Privacy, PrivacyMode.Incognito];

// 三档选择：选中即写入档位，键盘进程在下次调起时完成清理
@Entry
@Component
struct PrivacyModeSettings {
  @State selected: number = PrivacyMode.Normal;

  aboutToAppear(): void {
    PrivacyManager.init(this.getUIContext().getHostContext() as common.Context);
    this.selected = PrivacyManager.mode();
  }

  private choose(mode: number): void {
    if (mode === this.selected) {
      return;
    }
    const context: common.Context = this.getUIContext().getHostContext() as common.Context;
    PrivacyManager.applyMode(context, mode);
    this.selected = PrivacyManager.mode();
    this.showToast(`已切换到${PrivacyManager.titleOf(this.selected)}`);
    hilog.info(DOMAIN, TAG, 'privacy mode=%{public}d', this.selected);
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
      PageHeader({ title: '隐私模式', onBack: () => this.getUIContext().getRouter().back() })

      Scroll() {
        Column() {
          Column() {
            ForEach(MODES, (mode: number, index: number) => {
              if (index > 0) {
                Divider()
                  .strokeWidth(0.5)
                  .color(DIVIDER_COLOR)
                  .margin({ left: 16 })
              }
              this.modeRow(mode)
            }, (mode: number) => `${mode}`)
          }
          .width('100%')
          .backgroundColor(CARD_BG)

          Text('隐私 会停止自造词与词频学习并清除已有记录；无痕 在此基础上禁用剪贴板与常用语并清除其内容。切换后将在下次调起键盘时生效。')
            .fontSize(12)
            .fontColor(MUTED_COLOR)
            .lineHeight(18)
            .width('100%')
            .padding({ left: 16, right: 16, top: 12 })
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

  @Builder
  modeRow(mode: number) {
    Row() {
      Column({ space: 3 }) {
        Text(PrivacyManager.titleOf(mode))
          .fontSize(16)
          .fontColor(TITLE_COLOR)
        Text(PrivacyManager.detailOf(mode))
          .fontSize(12)
          .fontColor(DETAIL_COLOR)
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      if (this.selected === mode) {
        Text('✓')
          .fontSize(18)
          .fontColor(ACCENT_COLOR)
          .margin({ left: 8 })
      }
    }
    .width('100%')
    .constraintSize({ minHeight: 54 })
    .padding({ left: 16, right: 16, top: 12, bottom: 12 })
    .onClick(() => this.choose(mode))
  }
}
