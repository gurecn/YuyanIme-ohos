import { KEY_COLOR, SIDE_KEY_BG, SIDE_KEY_PRESSED, SIDE_KEY_PRESSED_SOFT } from '../KeyboardTheme';

// 展开候选/符号/数字面板右侧竖列共用的图标键，高度由父列均分
// 注意属性名避开 background/onClick/onTouch/enabled 等 CustomComponent 内置属性
@Component
export struct SideIconKey {
  icon: Resource = $r('app.media.sdk_skb_key_delete_icon');
  bgColor: ResourceColor = SIDE_KEY_BG;
  @Prop keyEnabled: boolean = true;
  // 平铺模式：方形无缝键，按下高亮对齐 iOS 候选展开面板
  @Prop flush: boolean = false;
  // 删除键不走点击，触摸交给长按连删
  deleteMode: boolean = false;
  onTap: () => void = () => {
  };
  onTouchKey: (event: TouchEvent) => void = () => {
  };

  build() {
    Row() {
      Image(this.icon)
        .width(26)
        .height(19)
        .objectFit(ImageFit.Contain)
        .fillColor(KEY_COLOR)
    }
    .layoutWeight(1)
    .width('100%')
    .justifyContent(FlexAlign.Center)
    .alignItems(VerticalAlign.Center)
    .borderRadius(this.flush ? 0 : 6)
    .backgroundColor(this.bgColor)
    .stateStyles({ pressed: { .backgroundColor(this.flush ? SIDE_KEY_PRESSED : this.bgColor) } })
    .opacity(this.keyEnabled ? 1 : 0.4)
    .enabled(this.keyEnabled)
    .onClick(() => {
      if (!this.deleteMode) {
        this.onTap();
      }
    })
    .onTouch((event: TouchEvent) => {
      if (this.deleteMode) {
        this.onTouchKey(event);
      }
    })
  }
}

// 侧栏文字键：按下高亮由组件自身处理，避免各面板重复维护按下态
@Component
export struct SideTextKey {
  label: string = '';
  bgColor: ResourceColor = SIDE_KEY_BG;
  color: ResourceColor = KEY_COLOR;
  @Prop flush: boolean = false;
  onTap: () => void = () => {
  };

  build() {
    Text(this.label)
      .fontSize(this.label.length > 1 ? 14 : 20)
      .fontColor(this.color)
      .layoutWeight(1)
      .width('100%')
      .textAlign(TextAlign.Center)
      .borderRadius(this.flush ? 0 : 6)
      .backgroundColor(this.bgColor)
      .stateStyles({ pressed: { .backgroundColor(this.flush ? SIDE_KEY_PRESSED : SIDE_KEY_PRESSED_SOFT) } })
      .onClick(() => this.onTap())
  }
}
