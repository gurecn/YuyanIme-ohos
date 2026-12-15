import { ACCENT_COLOR, HEADER_BG, TITLE_COLOR } from '../core/AppTheme';

// 设置页统一的顶部标题栏：卡片底、标题居中、左侧返回，右侧可选文字按钮
@Component
export struct PageHeader {
  title: string = '';
  showBack: boolean = true;
  onBack: () => void = () => {};
  actionText: string = '';
  onAction: () => void = () => {};

  build() {
    Row() {
      if (this.showBack) {
        Text('‹')
          .fontSize(30)
          .fontColor(TITLE_COLOR)
          .width(52)
          .height('100%')
          .textAlign(TextAlign.Center)
          .onClick(() => this.onBack())
      } else {
        Row().width(52).height('100%')
      }

      Text(this.title)
        .fontSize(17)
        .fontWeight(FontWeight.Medium)
        .fontColor(TITLE_COLOR)
        .layoutWeight(1)
        .textAlign(TextAlign.Center)
        .maxLines(1)

      if (this.actionText.length > 0) {
        Text(this.actionText)
          .fontSize(16)
          .fontColor(ACCENT_COLOR)
          .width(52)
          .height('100%')
          .textAlign(TextAlign.Center)
          .onClick(() => this.onAction())
      } else {
        Row().width(52).height('100%')
      }
    }
    .width('100%')
    .height(52)
    .backgroundColor(HEADER_BG)
  }
}
