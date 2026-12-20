import { Settings } from '../core/Settings';
import { KeyboardGeometry } from './KeyboardGeometry';

// 键盘调节的几何状态与拖动换算：页面只负责加载/落盘/刷新窗口，
// 遮罩组件只负责把手指位移换算成调用，公式与状态集中在这里
export class KeyboardAdjustController {
  private height: number = Settings.DEFAULT_KEYBOARD_HEIGHT;
  private widthRatio: number = Settings.DEFAULT_KEYBOARD_WIDTH_RATIO;
  private offsetRatio: number = Settings.DEFAULT_KEYBOARD_OFFSET_RATIO;
  private dragHeight: number = Settings.DEFAULT_KEYBOARD_HEIGHT;
  private dragWidthRatio: number = Settings.DEFAULT_KEYBOARD_WIDTH_RATIO;
  private dragOffsetRatio: number = Settings.DEFAULT_KEYBOARD_OFFSET_RATIO;
  private dragAvailableWidth: number = 0;
  // 进入调节时固定当前模式：单手模式下读写单手独立分桶，不覆盖主键盘
  private oneHanded: boolean = false;

  // 进入调节模式时从设置读取并按当前屏幕可用宽度重新 clamp
  load(): void {
    const availableWidth: number = Math.max(KeyboardGeometry.availableWidthVp(), 1);
    this.oneHanded = Settings.isOneHandedEnabled();
    this.height = KeyboardGeometry.clampHeight(this.oneHanded
      ? Settings.getOneHandedKeyboardHeight() : Settings.getKeyboardHeight());
    this.widthRatio = KeyboardGeometry.clampWidthRatio(this.oneHanded
      ? Settings.getOneHandedWidthRatio() : Settings.getKeyboardWidthRatio(), availableWidth, this.oneHanded);
    this.offsetRatio = KeyboardGeometry.clampOffsetRatio(this.oneHanded
      ? Settings.getOneHandedOffsetRatio() : Settings.getKeyboardOffsetRatio());
  }

  reset(): void {
    const availableWidth: number = Math.max(KeyboardGeometry.availableWidthVp(), 1);
    this.height = Settings.DEFAULT_KEYBOARD_HEIGHT;
    this.widthRatio = KeyboardGeometry.clampWidthRatio(this.oneHanded
      ? Settings.DEFAULT_ONE_HANDED_WIDTH_RATIO : Settings.DEFAULT_KEYBOARD_WIDTH_RATIO, availableWidth, this.oneHanded);
    this.offsetRatio = this.oneHanded
      ? Settings.DEFAULT_ONE_HANDED_OFFSET_RATIO : Settings.DEFAULT_KEYBOARD_OFFSET_RATIO;
    this.persist();
  }

  getHeight(): number {
    return this.height;
  }

  getWidthRatio(): number {
    return this.widthRatio;
  }

  getOffsetRatio(): number {
    return this.offsetRatio;
  }

  persist(): void {
    Settings.setKeyboardGeometry(this.height, this.widthRatio, this.offsetRatio, this.oneHanded);
  }

  // 按按下时的起点累计位移计算，拖动过程中屏幕尺寸与起点保持一致
  beginDrag(): void {
    this.dragHeight = this.height;
    this.dragWidthRatio = this.widthRatio;
    this.dragOffsetRatio = this.offsetRatio;
    this.dragAvailableWidth = Math.max(KeyboardGeometry.availableWidthVp(), 1);
  }

  dragByHeight(dy: number): void {
    this.update(this.dragHeight - dy, this.dragWidthRatio, this.dragOffsetRatio);
  }

  dragByWidth(handleLeft: boolean, dx: number): void {
    const available: number = this.dragAvailableWidth;
    const startWidth: number = available * this.dragWidthRatio;
    const startSpare: number = Math.max(0, available - startWidth);
    const startLeft: number = startSpare / 2 * (1 + this.dragOffsetRatio);
    const startRight: number = startSpare / 2 * (1 - this.dragOffsetRatio);
    const minWidth: number = KeyboardGeometry.minWidthVp(available, this.oneHanded);
    let left: number = startLeft;
    let right: number = startRight;
    if (handleLeft) {
      // 拖左手柄固定右边缘，只移动左边缘
      const maxLeft: number = Math.max(0, available - startRight - minWidth);
      left = Math.min(Math.max(startLeft + dx, 0), maxLeft);
    } else {
      // 拖右手柄固定左边缘，只移动右边缘
      const maxRight: number = Math.max(0, available - startLeft - minWidth);
      right = Math.min(Math.max(startRight - dx, 0), maxRight);
    }
    const widthVp: number = Math.max(0, available - left - right);
    const widthRatio: number = widthVp / available;
    const offsetRatio: number = (left + right) > 0 ? (left - right) / (left + right) : 0;
    this.update(this.dragHeight, widthRatio, offsetRatio);
  }

  dragByOffset(dx: number): void {
    const available: number = this.dragAvailableWidth;
    const widthVp: number = available * this.dragWidthRatio;
    const maxOffset: number = (available - widthVp) / 2;
    if (maxOffset <= 0.5) {
      return;
    }
    const offsetRatio: number = KeyboardGeometry.clampOffsetRatio(this.dragOffsetRatio + dx / maxOffset);
    this.update(this.dragHeight, this.dragWidthRatio, offsetRatio);
  }

  private update(height: number, widthRatio: number, offsetRatio: number): void {
    const availableWidth: number = Math.max(this.dragAvailableWidth, 1);
    this.height = KeyboardGeometry.clampHeight(height);
    this.widthRatio = KeyboardGeometry.clampWidthRatio(widthRatio, availableWidth, this.oneHanded);
    this.offsetRatio = KeyboardGeometry.clampOffsetRatio(offsetRatio);
  }
}
