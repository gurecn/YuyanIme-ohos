// 设置页统一的顶部标题栏，对齐 iOS 导航栏：白底、标题居中、左侧返回，右侧可选文字按钮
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
          .fontColor('#131415')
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
        .fontColor('#131415')
        .layoutWeight(1)
        .textAlign(TextAlign.Center)
        .maxLines(1)

      if (this.actionText.length > 0) {
        Text(this.actionText)
          .fontSize(16)
          .fontColor('#2891FF')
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
    .backgroundColor('#FFFFFF')
  }
}
