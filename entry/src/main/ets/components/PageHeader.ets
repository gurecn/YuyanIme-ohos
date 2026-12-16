import { ACCENT_COLOR, DISABLED_COLOR, HEADER_BG, TITLE_COLOR } from '../core/AppTheme';

// 设置页统一的顶部标题栏：卡片底、标题居中、左侧返回，右侧可选文字按钮
@Component
export struct PageHeader {
  title: string = '';
  showBack: boolean = true;
  onBack: () => void = () => {};
  // 右侧按钮随页面状态变化（如「选择文件」→「导入」、忙碌置灰），必须用 @Prop
  @Prop actionText: string = '';
  onAction: () => void = () => {};
  @Prop actionEnabled: boolean = true;

  build() {
    Stack({ alignContent: Alignment.Center }) {
      Text(this.title)
        .fontSize(17)
        .fontWeight(FontWeight.Medium)
        .fontColor(TITLE_COLOR)
        .width('100%')
        .padding({ left: 80, right: 80 })
        .textAlign(TextAlign.Center)
        .maxLines(1)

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

        Blank()

        if (this.actionText.length > 0) {
          Text(this.actionText)
            .fontSize(16)
            .fontColor(this.actionEnabled ? ACCENT_COLOR : DISABLED_COLOR)
            .constraintSize({ minWidth: 52 })
            .height('100%')
            .padding({ left: 10, right: 10 })
            .textAlign(TextAlign.Center)
            .onClick(() => {
              if (this.actionEnabled) {
                this.onAction();
              }
            })
        } else {
          Row().width(52).height('100%')
        }
      }
      .width('100%')
      .height('100%')
    }
    .width('100%')
    .height(52)
    .backgroundColor(HEADER_BG)
  }
}