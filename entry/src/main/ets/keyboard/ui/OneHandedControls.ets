import { KEY_COLOR } from '../KeyboardTheme';
import { EDITOR_STRIP_HEIGHT_VP, PANEL_HEADER_HEIGHT_VP } from '../PanelMetrics';

const BUTTON_SIZE_VP: number = 40;
const BUTTON_EDGE_VP: number = 4;
const ICON_SIZE_VP: number = 35;

// 单手模式空白侧悬浮控件：默认只显示竖排三点，点击展开切换左右手 / 键盘调节 / 退出单手。
// 挂在页面外层全宽 Stack 上，按键盘内容区缩进算出空白侧并居中；空白宽度不足 48vp 或调节遮罩打开时隐藏
@Component
export struct OneHandedControls {
  @Prop panelWidth: number = 360;
  @Prop panelHeight: number = 300;
  @Prop contentLeft: number = 0;
  @Prop contentWidth: number = 360;
  @Prop oneHandedEnabled: boolean = false;
  @Prop rightHanded: boolean = true;
  @Prop expanded: boolean = false;
  @Prop adjustMode: boolean = false;
  @Prop editing: boolean = false;
  onExpand: () => void = () => {
  };
  onSwitchSide: () => void = () => {
  };
  onAdjust: () => void = () => {
  };
  onExit: () => void = () => {
  };

  build() {
    if (this.visible()) {
      if (this.expanded) {
        Column() {
          Row() {
            Image(this.rightHanded ? $r('app.media.ic_menu_one_hand') : $r('app.media.ic_menu_one_hand_right'))
              .width(this.actionIconSize())
              .height(this.actionIconSize())
              .objectFit(ImageFit.Contain)
              .fillColor(KEY_COLOR)
          }
          .width('100%')
          .layoutWeight(1)
          .justifyContent(FlexAlign.Center)
          .onClick(() => this.onSwitchSide())

          Row() {
            Image($r('app.media.ic_menu_height'))
              .width(this.actionIconSize())
              .height(this.actionIconSize())
              .objectFit(ImageFit.Contain)
              .fillColor(KEY_COLOR)
          }
          .width('100%')
          .layoutWeight(1)
          .justifyContent(FlexAlign.Center)
          .onClick(() => this.onAdjust())

          Row() {
            Image($r('app.media.ic_menu_keyboard'))
              .width(this.actionIconSize())
              .height(this.actionIconSize())
              .objectFit(ImageFit.Contain)
              .fillColor(KEY_COLOR)
          }
          .width('100%')
          .layoutWeight(1)
          .justifyContent(FlexAlign.Center)
          .onClick(() => this.onExit())
        }
        .width(BUTTON_SIZE_VP)
        .height(this.keyAreaHeight())
        .position({ x: this.controlsX(), y: this.keyAreaTop() })
      } else {
        Row() {
          Image($r('app.media.ic_one_handed_dots'))
            .width(ICON_SIZE_VP)
            .height(ICON_SIZE_VP)
            .objectFit(ImageFit.Contain)
            .fillColor(KEY_COLOR)
        }
        .width(BUTTON_SIZE_VP)
        .height(BUTTON_SIZE_VP)
        .justifyContent(FlexAlign.Center)
        .position({ x: this.controlsX(), y: this.collapsedY() })
        .onClick(() => this.onExpand())
      }
    }
  }

  private keyAreaTop(): number {
    return PANEL_HEADER_HEIGHT_VP + (this.editing ? EDITOR_STRIP_HEIGHT_VP : 0);
  }

  private keyAreaHeight(): number {
    return Math.max(0, this.panelHeight - this.keyAreaTop());
  }

  private blankLeft(): number {
    if (this.rightHanded) {
      return 0;
    }
    return Math.min(this.panelWidth, this.contentLeft + this.contentWidth);
  }

  private blankWidth(): number {
    if (this.rightHanded) {
      return Math.max(0, Math.min(this.panelWidth, this.contentLeft));
    }
    return Math.max(0, this.panelWidth - this.blankLeft());
  }

  private visible(): boolean {
    return this.oneHandedEnabled && !this.adjustMode
      && this.blankWidth() >= BUTTON_SIZE_VP + BUTTON_EDGE_VP * 2;
  }

  private controlsX(): number {
    return this.blankLeft() + (this.blankWidth() - BUTTON_SIZE_VP) / 2;
  }

  private collapsedY(): number {
    return this.keyAreaTop() + (this.keyAreaHeight() - BUTTON_SIZE_VP) / 2;
  }

  // 展开时三个按钮按按键区高度均分，图标保持 35vp，分段过小时随按钮等比缩小
  private actionIconSize(): number {
    const segmentHeight: number = this.keyAreaHeight() / 3;
    return Math.max(0, Math.min(ICON_SIZE_VP, segmentHeight - 5));
  }
}
