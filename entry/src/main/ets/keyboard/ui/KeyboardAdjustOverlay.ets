import { KeyboardAdjustController } from '../KeyboardAdjustController';
import { PANEL_HEADER_HEIGHT_VP } from '../PanelMetrics';

const ADJUST_HANDLE_NONE: number = 0;
const ADJUST_HANDLE_HEIGHT: number = 1;
const ADJUST_HANDLE_LEFT: number = 2;
const ADJUST_HANDLE_RIGHT: number = 3;
const ADJUST_HANDLE_MOVE: number = 4;

// 键盘调节遮罩：只覆盖按键区（不遮顶部预览与标题栏），四边手柄 + 居中重置/确认。
// 几何状态与公式在 KeyboardAdjustController，页面只接收变化并落盘/刷新窗口
@Component
export struct KeyboardAdjustOverlay {
  @Prop panelWidth: number = 360;
  @Prop panelHeight: number = 300;
  controller: KeyboardAdjustController = new KeyboardAdjustController();
  onChange: () => void = () => {
  };
  onCommit: () => void = () => {
  };
  onReset: () => void = () => {
  };
  onDone: () => void = () => {
  };

  private adjustHandle: number = ADJUST_HANDLE_NONE;
  private adjustFingerId: number = -1;
  private adjustStartX: number = 0;
  private adjustStartY: number = 0;

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor('#CC091424')

      // 顶部手柄：上下拖动调高度
      Row() {
        Image($r('app.media.ic_menu_menu'))
          .width(30)
          .height(30)
          .fillColor('#BFBFBF')
      }
      .width(50)
      .height(50)
      .justifyContent(FlexAlign.Center)
      .position({ x: Math.max(0, (this.panelWidth - 50) / 2), y: 0 })

      // 左手柄：拖动左边缘，固定右边缘
      Row() {
        Image($r('app.media.ic_menu_menu'))
          .width(30)
          .height(30)
          .fillColor('#BFBFBF')
          .rotate({ angle: 90 })
      }
      .width(50)
      .height(50)
      .justifyContent(FlexAlign.Center)
      .position({ x: 0, y: Math.max(0, (this.keyAreaHeight() - 50) / 2) })

      // 右手柄：拖动右边缘，固定左边缘
      Row() {
        Image($r('app.media.ic_menu_menu'))
          .width(30)
          .height(30)
          .fillColor('#BFBFBF')
          .rotate({ angle: 90 })
      }
      .width(50)
      .height(50)
      .justifyContent(FlexAlign.Center)
      .position({
        x: Math.max(0, this.panelWidth - 50),
        y: Math.max(0, (this.keyAreaHeight() - 50) / 2)
      })

      // 底部手柄：左右拖动调水平位置
      Row() {
        Image($r('app.media.ic_menu_move'))
          .width(30)
          .height(30)
          .fillColor('#BFBFBF')
      }
      .width(50)
      .height(50)
      .justifyContent(FlexAlign.Center)
      .position({
        x: Math.max(0, (this.panelWidth - 50) / 2),
        y: Math.max(0, this.keyAreaHeight() - 50)
      })

      // 中央操作：重置 / 确认
      Row() {
        Column() {
          Image($r('app.media.ic_menu_reset'))
            .width(30)
            .height(30)
            .objectFit(ImageFit.Contain)
            .fillColor('#BFBFBF')
          Text('重置')
            .fontSize(12)
            .fontColor('#BFBFBF')
            .margin({ top: 2 })
        }
        .layoutWeight(1)
        .height(48)
        .onClick(() => this.onReset())

        Column() {
          Image($r('app.media.ic_menu_done'))
            .width(30)
            .height(30)
            .objectFit(ImageFit.Contain)
            .fillColor('#BFBFBF')
          Text('确认')
            .fontSize(12)
            .fontColor('#BFBFBF')
            .margin({ top: 2 })
        }
        .layoutWeight(1)
        .height(48)
        .onClick(() => this.onDone())
      }
      .width(Math.max(0, this.panelWidth - this.sideMargin() * 2))
      .height(48)
      .position({
        x: this.sideMargin(),
        y: Math.max(0, (this.keyAreaHeight() - 48) / 2)
      })
    }
    .width('100%')
    .height(this.keyAreaHeight())
    .position({ x: 0, y: PANEL_HEADER_HEIGHT_VP })
    .onTouch((event: TouchEvent) => this.handleTouch(event))
  }

  private keyAreaHeight(): number {
    return Math.max(0, this.panelHeight - PANEL_HEADER_HEIGHT_VP);
  }

  private sideMargin(): number {
    return Math.min(50, this.panelWidth / 2);
  }

  // 手柄用屏幕坐标（displayX/displayY）计算位移：窗口跟随移动时窗口内坐标会随窗口偏移，
  // 直接用窗口坐标会导致手柄追不上手指；按下时按遮罩内坐标判定命中哪个手柄
  private handleAt(localX: number, localY: number): number {
    const width: number = this.panelWidth;
    const height: number = this.keyAreaHeight();
    const centerInset: number = 25;
    const hitHalf: number = 29;
    if (Math.abs(localX - width / 2) <= hitHalf && Math.abs(localY - centerInset) <= hitHalf) {
      return ADJUST_HANDLE_HEIGHT;
    }
    if (Math.abs(localX - width / 2) <= hitHalf && Math.abs(localY - (height - centerInset)) <= hitHalf) {
      return ADJUST_HANDLE_MOVE;
    }
    if (Math.abs(localX - centerInset) <= hitHalf && Math.abs(localY - height / 2) <= hitHalf) {
      return ADJUST_HANDLE_LEFT;
    }
    if (Math.abs(localX - (width - centerInset)) <= hitHalf && Math.abs(localY - height / 2) <= hitHalf) {
      return ADJUST_HANDLE_RIGHT;
    }
    return ADJUST_HANDLE_NONE;
  }

  private touchList(event: TouchEvent): TouchObject[] {
    if (event.changedTouches.length > 0) {
      return event.changedTouches;
    }
    return event.touches.length > 0 ? event.touches : [];
  }

  private handleTouch(event: TouchEvent): void {
    const touches: TouchObject[] = this.touchList(event);
    if (touches.length === 0) {
      // changedTouches 与会话都为空时按单指抬手处理，避免调节手柄状态卡住
      if ((event.type === TouchType.Up || event.type === TouchType.Cancel) &&
        event.changedTouches.length === 0 && this.adjustHandle !== ADJUST_HANDLE_NONE) {
        this.adjustHandle = ADJUST_HANDLE_NONE;
        this.adjustFingerId = -1;
        this.onCommit();
      }
      return;
    }
    if (event.type === TouchType.Down) {
      if (this.adjustHandle !== ADJUST_HANDLE_NONE) {
        return;
      }
      for (const touch of touches) {
        const handle: number = this.handleAt(touch.x, touch.y);
        if (handle === ADJUST_HANDLE_NONE) {
          continue;
        }
        this.adjustFingerId = touch.id;
        this.adjustHandle = handle;
        this.adjustStartX = touch.displayX;
        this.adjustStartY = touch.displayY;
        this.controller.beginDrag();
        return;
      }
      return;
    }
    if (this.adjustHandle === ADJUST_HANDLE_NONE) {
      return;
    }
    // 只跟踪按下时命中手柄的那根手指，其他手指的移动与抬起不干扰调节
    let matched: TouchObject | undefined = undefined;
    for (const touch of touches) {
      if (touch.id === this.adjustFingerId) {
        matched = touch;
        break;
      }
    }
    if (matched === undefined && event.changedTouches.length === 0 && event.touches.length > 0) {
      matched = event.touches[0];
    }
    if (matched === undefined) {
      return;
    }
    if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
      this.adjustHandle = ADJUST_HANDLE_NONE;
      this.adjustFingerId = -1;
      this.onCommit();
      return;
    }
    if (event.type !== TouchType.Move) {
      return;
    }
    const dx: number = matched.displayX - this.adjustStartX;
    const dy: number = matched.displayY - this.adjustStartY;
    if (this.adjustHandle === ADJUST_HANDLE_HEIGHT) {
      this.controller.dragByHeight(dy);
    } else if (this.adjustHandle === ADJUST_HANDLE_LEFT) {
      this.controller.dragByWidth(true, dx);
    } else if (this.adjustHandle === ADJUST_HANDLE_RIGHT) {
      this.controller.dragByWidth(false, dx);
    } else if (this.adjustHandle === ADJUST_HANDLE_MOVE) {
      this.controller.dragByOffset(dx);
    }
    this.onChange();
  }
}
