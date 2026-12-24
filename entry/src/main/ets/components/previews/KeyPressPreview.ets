import { common } from '@kit.AbilityKit';
import {
  PreviewPalette, PreviewPlayer, clamp01, drawRounded, drawText, easeInOut, easeOut, progress, resolvePalette
} from './PreviewKit';

// 设置页预览 · 键盘设置 / 按键（短按气泡与长按选择弹窗）

const KP_TAP_START: number = 160;
const KP_TAP_END: number = 760;
const KP_TAP_MID: number = 460;
const KP_LONG_PRESS_START: number = 1080;
const KP_LONG_PRESS_START_QUICK: number = 280;
const KP_POPUP_APPEAR: number = 140;
const KP_POPUP_HOLD: number = 1640;
const KP_POPUP_CELL_WIDTH_RATIO: number = 0.68;
const KP_SLIDE1_START: number = 380;
const KP_SLIDE1_END: number = 660;
const KP_SLIDE2_START: number = 860;
const KP_SLIDE2_END: number = 1240;
const KP_KEY_ROWS: string[][] = [
  ['Q', 'W', 'E', 'R', 'T'],
  ['A', 'S', 'D', 'F', 'G']
];

@Component
export struct KeyPressPreview {
  @Prop @Watch('onControlChanged') active: boolean = false;
  @Prop @Watch('onControlChanged') trigger: number = 0;
  @Prop @Watch('onConfigChanged') balloonShow: boolean = true;
  @Prop @Watch('onConfigChanged') scenario: string = 'all';
  @Prop @Watch('onTimeoutChanged') longPressTimeout: number = 400;
  onRequestPlay: () => void = () => {
  };

  private ctx: CanvasRenderingContext2D = new CanvasRenderingContext2D(new RenderingContextSettings(true));
  private player: PreviewPlayer = new PreviewPlayer();
  private palette: PreviewPalette = new PreviewPalette();
  private canvasReady: boolean = false;

  aboutToAppear(): void {
    const context: common.Context = this.getUIContext().getHostContext() as common.Context;
    this.palette = resolvePalette(context);
    this.player.configure(this.cycleMs(), this.idleMs(), (elapsed: number) => this.draw(elapsed));
  }

  aboutToDisappear(): void {
    this.player.dispose();
  }

  private longPressStart(): number {
    return this.scenario === 'long' ? KP_LONG_PRESS_START_QUICK : KP_LONG_PRESS_START;
  }

  private clampedTimeout(): number {
    return Math.max(100, Math.min(700, Math.round(this.longPressTimeout)));
  }

  private cycleMs(): number {
    if (this.scenario === 'tap') {
      return KP_TAP_END + 440;
    }
    if (this.scenario === 'long') {
      return KP_LONG_PRESS_START_QUICK + this.clampedTimeout() + KP_SLIDE2_END + 600;
    }
    return 3800;
  }

  private idleMs(): number {
    if (this.scenario === 'tap') {
      return KP_TAP_MID;
    }
    if (this.scenario === 'long') {
      return this.longPressStart() + this.clampedTimeout() + KP_POPUP_APPEAR + 80;
    }
    return KP_TAP_MID;
  }

  onControlChanged(): void {
    if (this.active) {
      if (!this.player.isPlaying()) {
        this.player.play();
      }
    } else if (this.player.isPlaying()) {
      this.player.stop();
    } else {
      this.player.refreshIdle();
    }
  }

  onConfigChanged(): void {
    this.player.setParams(this.cycleMs(), this.idleMs());
    this.player.restart();
  }

  onTimeoutChanged(): void {
    this.player.setParams(this.cycleMs(), this.idleMs());
  }

  private onPreviewTap(): void {
    if (!this.player.isPlaying()) {
      this.onRequestPlay();
      return;
    }
    this.player.restart();
  }

  private smallLabelFor(letter: string): string {
    if (letter === 'Q') return '1';
    if (letter === 'W') return '2';
    if (letter === 'E') return '3';
    if (letter === 'R') return '4';
    if (letter === 'T') return '5';
    if (letter === 'A') return '-';
    if (letter === 'S') return '/';
    if (letter === 'D') return ':';
    if (letter === 'F') return ';';
    if (letter === 'G') return '(';
    return '';
  }

  private lerp(start: number, end: number, fraction: number): number {
    return start + (end - start) * fraction;
  }

  private focusPositionAt(t: number, initial: number, rightTarget: number,
    leftTarget: number): number {
    if (t < KP_SLIDE1_START) {
      return initial;
    }
    if (t < KP_SLIDE1_END) {
      return this.lerp(initial, rightTarget,
        easeInOut(progress(t, KP_SLIDE1_START, KP_SLIDE1_END - KP_SLIDE1_START)));
    }
    if (t < KP_SLIDE2_START) {
      return rightTarget;
    }
    if (t < KP_SLIDE2_END) {
      return this.lerp(rightTarget, leftTarget,
        easeInOut(progress(t, KP_SLIDE2_START, KP_SLIDE2_END - KP_SLIDE2_START)));
    }
    return leftTarget;
  }

  private createColumnOrder(columnCount: number, initialFocus: number): number[] {
    const order: number[] = [];
    for (let i = 0; i < columnCount; i++) {
      order.push(0);
    }
    let next: number = 0;
    order[initialFocus] = next++;
    for (let i = 1; i < columnCount * 2; i++) {
      const sign: number = i % 2 === 0 ? -1 : 1;
      const delta: number = Math.round(i / 2);
      const nextColumn: number = initialFocus + sign * delta;
      if (nextColumn < 0 || nextColumn >= columnCount) {
        continue;
      }
      order[nextColumn] = next++;
    }
    return order;
  }

  private drawBalloon(elapsed: number, text: string, keyLeft: number, keyTop: number,
    keyWidth: number, keyHeight: number, start: number): void {
    const alpha: number = clamp01(progress(elapsed, start, 90));
    if (alpha <= 0) {
      return;
    }
    const ctx: CanvasRenderingContext2D = this.ctx;
    const scale: number = 0.92 + 0.08 * alpha;
    const left: number = keyLeft;
    const right: number = keyLeft + keyWidth;
    const bottom: number = keyTop - 1;
    const top: number = bottom - keyHeight;
    const cx: number = (left + right) / 2;
    ctx.save();
    ctx.translate(cx, bottom);
    ctx.scale(scale, scale);
    ctx.translate(-cx, -bottom);
    drawRounded(ctx, left, top, right - left, keyHeight, 5, this.palette.popup, alpha);
    drawText(ctx, text, cx, (top + bottom) / 2, 15.6, this.palette.title, 'center', alpha);
    ctx.restore();
  }

  private drawSelectionPopup(keyLeft: number, keyTop: number, keyWidth: number,
    keyHeight: number, cellWidth: number, cellHeight: number, keyboardWidth: number,
    keyboardLeft: number, keys: string[], appear: number, popupElapsed: number): void {
    if (keyWidth <= 0 || keyHeight <= 0 || keys.length === 0) {
      return;
    }
    const alpha: number = clamp01(appear);
    if (alpha <= 0) {
      return;
    }
    const ctx: CanvasRenderingContext2D = this.ctx;
    const columnCount: number = keys.length;
    const leftSpace: number = keyLeft - keyboardLeft;
    const rightSpace: number = Math.max(keyboardWidth - (keyLeft + keyWidth - keyboardLeft), 0);
    let focusColumn: number = Math.floor((columnCount - 1) / 2);
    while (cellWidth * focusColumn > leftSpace && focusColumn > 0) {
      focusColumn--;
    }
    while (cellWidth * (columnCount - focusColumn - 1) > rightSpace && focusColumn < columnCount - 1) {
      focusColumn++;
    }
    const offsetX: number = (keyWidth - cellWidth) / 2 - cellWidth * focusColumn;
    const popupLeft: number = keyLeft + offsetX;
    const popupBottom: number = keyTop - 1;
    const popupTop: number = popupBottom - cellHeight;
    const popupRight: number = popupLeft + columnCount * cellWidth;
    const columnOrder: number[] = this.createColumnOrder(columnCount, focusColumn);
    const rightTarget: number = Math.min(focusColumn + 1, columnCount - 1);
    const leftTarget: number = Math.max(focusColumn - 1, 0);
    const focusPos: number = this.focusPositionAt(popupElapsed, focusColumn, rightTarget, leftTarget);
    const focusedColumn: number = Math.max(0, Math.min(columnCount - 1, Math.round(focusPos)));
    const scale: number = 0.88 + 0.12 * easeOut(alpha);
    const anchorX: number = keyLeft + keyWidth / 2;
    const anchorY: number = popupBottom;
    ctx.save();
    ctx.translate(anchorX, anchorY);
    ctx.scale(scale, scale);
    ctx.translate(-anchorX, -anchorY);
    drawRounded(ctx, popupLeft, popupTop, popupRight - popupLeft, popupBottom - popupTop, 5,
      this.palette.popup, alpha);
    for (let visualColumn = 0; visualColumn < columnCount; visualColumn++) {
      const label: string = keys[columnOrder[visualColumn]];
      const cellLeft: number = popupLeft + visualColumn * cellWidth;
      const cellRight: number = cellLeft + cellWidth;
      const focused: boolean = visualColumn === focusedColumn;
      if (focused) {
        drawRounded(ctx, cellLeft, popupTop, cellRight - cellLeft, popupBottom - popupTop, 5,
          this.palette.accent, alpha);
      }
      const textColor: string = focused ? this.palette.white : this.palette.title;
      drawText(ctx, label, (cellLeft + cellRight) / 2, (popupTop + popupBottom) / 2, 15.6, textColor,
        'center', alpha);
    }
    ctx.restore();
  }

  private draw(elapsed: number): void {
    if (!this.canvasReady) {
      return;
    }
    const ctx: CanvasRenderingContext2D = this.ctx;
    const width: number = ctx.width;
    const height: number = ctx.height;
    if (width <= 0 || height <= 0) {
      return;
    }
    ctx.clearRect(0, 0, width, height);
    const padding: number = 12;
    const innerWidth: number = width - padding * 2;
    drawRounded(ctx, 0, 0, width, height, 10, this.palette.field);

    const keyHeight: number = 30;
    const keyGap: number = 4;
    const rowGap: number = 4;
    const keyboardTop: number = padding + 18 + 4;
    const keyWidth: number = (innerWidth - keyGap * 4) / 5;
    const showTap: boolean = this.scenario !== 'long';
    const showLongPress: boolean = this.scenario !== 'tap';
    let tapPress: number = 0;
    if (showTap && elapsed >= KP_TAP_START && elapsed <= KP_TAP_END) {
      tapPress = elapsed <= KP_TAP_MID
        ? progress(elapsed, KP_TAP_START, KP_TAP_MID - KP_TAP_START)
        : 1 - progress(elapsed, KP_TAP_MID, KP_TAP_END - KP_TAP_MID);
    }
    const longPressStart: number = this.longPressStart();
    const timeout: number = this.clampedTimeout();
    const longPressEnd: number = longPressStart + timeout;
    const longPressRelease: number = longPressEnd + KP_POPUP_HOLD;
    const longPressHolding: boolean = showLongPress && elapsed >= longPressStart && elapsed < longPressEnd;
    const longPressPressed: boolean = showLongPress && elapsed >= longPressStart && elapsed < longPressRelease;
    const longPressDepth: number = longPressPressed ? progress(elapsed, longPressStart, 100) : 0;

    let tapKeyLeft: number = padding;
    let tapKeyTop: number = keyboardTop;
    let longKeyLeft: number = padding;
    let longKeyTop: number = keyboardTop;
    for (let rowIndex = 0; rowIndex < KP_KEY_ROWS.length; rowIndex++) {
      const row: string[] = KP_KEY_ROWS[rowIndex];
      const top: number = keyboardTop + rowIndex * (keyHeight + rowGap);
      for (let colIndex = 0; colIndex < row.length; colIndex++) {
        const letter: string = row[colIndex];
        const left: number = padding + colIndex * (keyWidth + keyGap);
        const isTapKey: boolean = letter === 'A';
        const isLongKey: boolean = letter === 'E';
        const pressed: boolean = (isTapKey && tapPress > 0.15) || (isLongKey && longPressPressed);
        let scale: number = 1;
        if (isTapKey) {
          scale = 1 - 0.06 * tapPress;
        } else if (isLongKey) {
          scale = 1 - 0.05 * longPressDepth;
        }
        const cx: number = left + keyWidth / 2;
        const cy: number = top + keyHeight / 2;
        const halfW: number = keyWidth / 2 * scale;
        const halfH: number = keyHeight / 2 * scale;
        drawRounded(ctx, cx - halfW, cy - halfH, halfW * 2, halfH * 2, 5,
          pressed ? this.palette.accent : this.palette.card);
        const smallLabel: string = this.smallLabelFor(letter);
        const mainCenterY: number = smallLabel.length > 0 ? cy + 2.5 : cy;
        drawText(ctx, letter, cx, mainCenterY, 13, pressed ? this.palette.white : this.palette.title, 'center');
        if (smallLabel.length > 0) {
          drawText(ctx, smallLabel, cx, top + keyHeight * 0.24, 8.5,
            pressed ? this.palette.white : this.palette.label, 'center');
        }
        if (isTapKey) {
          tapKeyLeft = left;
          tapKeyTop = top;
        }
        if (isLongKey) {
          longKeyLeft = left;
          longKeyTop = top;
        }
      }
    }

    if (this.balloonShow) {
      if (showTap && elapsed >= KP_TAP_START && elapsed <= KP_TAP_END) {
        this.drawBalloon(elapsed, 'A', tapKeyLeft, tapKeyTop, keyWidth, keyHeight, KP_TAP_START);
      }
      if (this.scenario === 'all' && longPressHolding) {
        this.drawBalloon(elapsed, 'E', longKeyLeft, longKeyTop, keyWidth, keyHeight, longPressStart);
      }
    }

    if (showLongPress && longPressPressed && elapsed >= longPressEnd) {
      const popupKeys: string[] = [this.smallLabelFor('E'), 'e', 'E'];
      this.drawSelectionPopup(longKeyLeft, longKeyTop, keyWidth, keyHeight, keyWidth * KP_POPUP_CELL_WIDTH_RATIO,
        keyHeight, innerWidth, padding, popupKeys, progress(elapsed, longPressEnd, KP_POPUP_APPEAR),
        elapsed - longPressEnd);
    }

    const caption: string = `气泡 ${this.balloonShow ? '开' : '关'} · 长按 ${timeout} 毫秒`;
    drawText(ctx, caption, padding, height - padding - 6, 10.5, this.palette.label, 'left', 1, innerWidth);
  }

  build() {
    Canvas(this.ctx)
      .width('100%')
      .height(160)
      .onReady(() => {
        this.canvasReady = true;
        this.player.refreshIdle();
      })
      .onAreaChange(() => {
        this.player.redraw();
      })
      .onClick(() => this.onPreviewTap())
  }
}
