import { common } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { UIContext } from '@kit.ArkUI';
import {
  ACCENT_COLOR, CARD_BG, DETAIL_COLOR, DIVIDER_COLOR, MUTED_COLOR, TITLE_COLOR
} from '../core/AppTheme';
import { ImeGuide } from '../core/ImeGuide';

// 导出 / 导入两个页面的通用行、遮罩与提示
// 用组件而不是全局 @Builder：@Prop 才会随父页面状态刷新（勾选态、加载文案、页脚）。

@Component
export struct BackupCheckRow {
  title: string = '';
  detail: string = '';
  @Prop selected: boolean = false;
  @Prop disabled: boolean = false;
  onTap: () => void = () => {};

  build() {
    Row() {
      Column({ space: 3 }) {
        Text(this.title)
          .fontSize(16)
          .fontColor(TITLE_COLOR)
        if (this.detail.length > 0) {
          Text(this.detail)
            .fontSize(12)
            .fontColor(DETAIL_COLOR)
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      Text(this.disabled ? '' : (this.selected ? '✓' : ''))
        .fontSize(18)
        .fontColor(ACCENT_COLOR)
        .width(24)
        .textAlign(TextAlign.Center)
    }
    .width('100%')
    .constraintSize({ minHeight: 60 })
    .padding({ left: 16, right: 12, top: 10, bottom: 10 })
    .opacity(this.disabled ? 0.4 : 1)
    .onClick(() => {
      this.onTap();
    })
  }
}

@Component
export struct BackupDivider {
  build() {
    Divider()
      .strokeWidth(0.5)
      .color(DIVIDER_COLOR)
      .margin({ left: 16 })
  }
}

@Component
export struct BackupFooter {
  @Prop text: string = '';
  @Prop bottom: number = 10;

  build() {
    Text(this.text)
      .fontSize(12)
      .fontColor(MUTED_COLOR)
      .lineHeight(18)
      .width('100%')
      .padding({ left: 16, right: 16, top: 10, bottom: this.bottom })
  }
}

@Component
export struct BackupLoading {
  @Prop text: string = '';

  build() {
    Column() {
      Column({ space: 10 }) {
        LoadingProgress()
          .width(28)
          .height(28)
          .color(DETAIL_COLOR)
        Text(this.text)
          .fontSize(13)
          .fontColor(TITLE_COLOR)
      }
      .padding({ left: 24, right: 24, top: 18, bottom: 16 })
      .borderRadius(12)
      .backgroundColor(CARD_BG)
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .backgroundColor('#26000000')
  }
}

function selectedModules(ids: string[], selected: boolean[]): string[] {
  const modules: string[] = [];
  for (let i = 0; i < ids.length; i++) {
    if (selected[i]) {
      modules.push(ids[i]);
    }
  }
  return modules;
}

function toggledSelection(selected: boolean[], index: number): boolean[] {
  const next: boolean[] = selected.slice();
  next[index] = !next[index];
  return next;
}

function errorText(error: Object): string {
  const be = error as BusinessError;
  if (be.message !== undefined && be.message.length > 0) {
    return be.message;
  }
  return `${error}`;
}

function showAlert(ui: UIContext, title: string, message: string = '',
  onConfirm: () => void = () => {}): void {
  ui.showAlertDialog({
    title: title,
    message: message,
    autoCancel: true,
    alignment: DialogAlignment.Center,
    confirm: {
      value: '好',
      action: onConfirm
    }
  });
}

function showToast(ui: UIContext, message: string): void {
  try {
    ui.getPromptAction().showToast({ message: message });
  } catch (error) {}
}

// 备份页的受限模块提示：说明原因并提供一键跳转开启完整体验模式
function showFullExperienceRequired(ui: UIContext, context: common.Context): void {
  ui.showAlertDialog({
    title: '需开启完整体验模式',
    message: '当前为「基础模式」，常用语、自造词与剪贴板历史不会被记录，也无法备份或导入。请在系统设置中开启语燕输入法的「完整体验模式」。',
    autoCancel: true,
    alignment: DialogAlignment.Center,
    primaryButton: {
      value: '取消',
      action: () => {}
    },
    secondaryButton: {
      value: '去设置',
      action: () => {
        ImeGuide.openSettings(context);
      }
    }
  });
}

export {
  selectedModules, toggledSelection, errorText, showAlert, showToast, showFullExperienceRequired
};