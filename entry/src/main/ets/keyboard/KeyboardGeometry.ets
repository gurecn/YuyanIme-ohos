import { inputMethodEngine } from '@kit.IMEKit';
import { display, window } from '@kit.ArkUI';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { Settings } from '../core/Settings';
import {
  EDITOR_STRIP_HEIGHT_VP,
  KEYBOARD_HEIGHT_MAX_VP,
  KEYBOARD_HEIGHT_MIN_VP,
  KEYBOARD_WIDTH_MIN_RATIO,
  KEYBOARD_WIDTH_MIN_VP,
  ONE_HANDED_BLANK_MIN_VP,
  ONE_HANDED_KEYBOARD_WIDTH_MIN_RATIO,
  ONE_HANDED_KEYBOARD_WIDTH_MIN_VP,
  PANEL_HEADER_HEIGHT_VP
} from './PanelMetrics';

const DOMAIN: number = 0x3200;
const TAG: string = 'YYIRime';

interface ScreenMetrics {
  widthPx: number;
  heightPx: number;
  density: number;
}

// 键盘调节几何：高度换算成面板窗口矩形；宽度与水平偏移在页面内按内容区宽度/左边距实现。
// 系统对固定态面板会强制铺满屏宽（只接受高度），窗口层只提交高度，宽度/偏移由页面内缩进承担。
export class KeyboardGeometry {
  private static screenMetrics(): ScreenMetrics {
    const screen = display.getDefaultDisplaySync();
    return {
      widthPx: screen.width,
      heightPx: screen.height,
      density: screen.densityPixels
    };
  }

  static clampHeight(height: number): number {
    return Math.max(KEYBOARD_HEIGHT_MIN_VP, Math.min(KEYBOARD_HEIGHT_MAX_VP, height));
  }

  static minWidthVp(availableWidthVp: number, oneHanded: boolean = false): number {
    const minVp: number = oneHanded ? ONE_HANDED_KEYBOARD_WIDTH_MIN_VP : KEYBOARD_WIDTH_MIN_VP;
    const minRatio: number = oneHanded ? ONE_HANDED_KEYBOARD_WIDTH_MIN_RATIO : KEYBOARD_WIDTH_MIN_RATIO;
    return Math.min(availableWidthVp, Math.max(minVp, availableWidthVp * minRatio));
  }

  static clampWidthRatio(widthRatio: number, availableWidthVp: number, oneHanded: boolean = false): number {
    if (availableWidthVp <= 0) {
      return 1;
    }
    const minRatio: number = KeyboardGeometry.minWidthVp(availableWidthVp, oneHanded) / availableWidthVp;
    return Math.max(minRatio, Math.min(1, widthRatio));
  }

  static clampOffsetRatio(offsetRatio: number): number {
    return Math.max(-1, Math.min(1, offsetRatio));
  }

  // 当前横竖屏下的屏幕可用宽度（vp），拖动宽度/位置时按它换算比例
  static availableWidthVp(): number {
    const metrics: ScreenMetrics = KeyboardGeometry.screenMetrics();
    return Math.min(metrics.widthPx, metrics.heightPx) / metrics.density;
  }

  // 页面内容区宽度（vp）：窗口始终屏宽，内容区按宽度比例居中/偏移
  static contentWidthVp(availableWidthVp: number, widthRatio: number, oneHanded: boolean = false): number {
    if (availableWidthVp <= 0) {
      return 0;
    }
    return availableWidthVp * KeyboardGeometry.clampWidthRatio(widthRatio, availableWidthVp, oneHanded);
  }

  static contentLeftVp(availableWidthVp: number, widthRatio: number, offsetRatio: number,
    oneHanded: boolean = false): number {
    if (availableWidthVp <= 0) {
      return 0;
    }
    const widthVp: number = KeyboardGeometry.contentWidthVp(availableWidthVp, widthRatio, oneHanded);
    const spareVp: number = Math.max(0, availableWidthVp - widthVp);
    return spareVp / 2 * (1 + KeyboardGeometry.clampOffsetRatio(offsetRatio));
  }

  // 单手模式空白侧宽度（vp）：右手贴右时留白在左，左手贴左时留白在右
  static oneHandedBlankWidthVp(panelWidthVp: number, contentLeftVp: number, contentWidthVp: number,
    rightHanded: boolean): number {
    if (rightHanded) {
      return Math.max(0, Math.min(panelWidthVp, contentLeftVp));
    }
    const keyboardRight: number = Math.min(panelWidthVp, contentLeftVp + contentWidthVp);
    return Math.max(0, panelWidthVp - keyboardRight);
  }

  // 空白侧要放得下悬浮按钮才允许展开，否则收起后隐藏
  static hasOneHandedControlSpace(blankWidthVp: number): boolean {
    return blankWidthVp >= ONE_HANDED_BLANK_MIN_VP;
  }

  static applyCurrent(panel: inputMethodEngine.Panel, editing: boolean): void {
    const height: number = Settings.isOneHandedEnabled()
      ? Settings.getOneHandedKeyboardHeight() : Settings.getKeyboardHeight();
    KeyboardGeometry.applyHeight(panel, height, editing);
  }

  static applyHeight(panel: inputMethodEngine.Panel, height: number, editing: boolean): void {
    try {
      const rect: inputMethodEngine.PanelRect = KeyboardGeometry.panelRect(height, editing);
      panel.adjustPanelRect(inputMethodEngine.PanelFlag.FLG_FIXED, rect);
    } catch (error) {
      const be = error as BusinessError;
      hilog.error(DOMAIN, TAG, 'adjust panel rect failed: code=%{public}d msg=%{public}s', be.code, error.message);
      KeyboardGeometry.resizeFallback(panel, height, editing);
    }
  }

  static panelRect(height: number, editing: boolean): inputMethodEngine.PanelRect {
    const metrics: ScreenMetrics = KeyboardGeometry.screenMetrics();
    const minPx: number = Math.min(metrics.widthPx, metrics.heightPx);
    const maxPx: number = Math.max(metrics.widthPx, metrics.heightPx);
    const portrait: window.Rect = KeyboardGeometry.orientationRect(minPx, maxPx, metrics.density, height, editing);
    const landscape: window.Rect = KeyboardGeometry.orientationRect(maxPx, minPx, metrics.density, height, editing);
    const rect: inputMethodEngine.PanelRect = {
      portraitRect: portrait,
      landscapeRect: landscape
    };
    return rect;
  }

  private static orientationRect(screenWidthPx: number, screenHeightPx: number, density: number,
    height: number, editing: boolean): window.Rect {
    const clampedHeight: number = KeyboardGeometry.clampHeight(height);
    const contentHeightVp: number = PANEL_HEADER_HEIGHT_VP + clampedHeight + (editing ? EDITOR_STRIP_HEIGHT_VP : 0);
    // 固定面板高度不能超过屏幕高度的 70%，横竖屏分别按各自屏幕高度计算
    const maxHeightPx: number = Math.floor(screenHeightPx * 0.7);
    const heightPx: number = Math.min(Math.round(contentHeightVp * density), maxHeightPx);
    // 固定态面板的系统窗口会被强制设为屏宽、贴左，只提交高度
    const rect: window.Rect = {
      left: 0,
      top: Math.max(0, screenHeightPx - heightPx),
      width: screenWidthPx,
      height: heightPx
    };
    return rect;
  }

  // 系统拒绝自定义矩形时退回全宽 resize，至少保留高度调节
  private static resizeFallback(panel: inputMethodEngine.Panel, height: number, editing: boolean): void {
    try {
      const metrics: ScreenMetrics = KeyboardGeometry.screenMetrics();
      const contentHeightVp: number = PANEL_HEADER_HEIGHT_VP + KeyboardGeometry.clampHeight(height) +
        (editing ? EDITOR_STRIP_HEIGHT_VP : 0);
      const heightPx: number = Math.min(Math.round(contentHeightVp * metrics.density),
        Math.floor(metrics.heightPx * 0.7));
      panel.resize(metrics.widthPx, heightPx).catch((error: Error) => {
        hilog.error(DOMAIN, TAG, 'resize panel failed: %{public}s', error.message);
      });
    } catch (error) {
      hilog.error(DOMAIN, TAG, 'resize panel error: %{public}s', `${error}`);
    }
  }
}
