import { common } from '@kit.AbilityKit';
import { LX17_KEYS } from '../../keyboard/KeyMaps';
import {
  PreviewPalette, PreviewPlayer, clamp01, drawRounded, drawText, progress, resolvePalette
} from './PreviewKit';

// 设置页预览 · 键盘设置 / 键盘布局（乱序17 左侧拼音选择）

const LX_CYCLE: number = 3600;
const LX_IDLE: number = 1700;
const LX_KEY1_START: number = 800;
const LX_KEY1_END: number = 1120;
const LX_KEY2_START: number = 1250;
const LX_KEY2_END: number = 1570;
const LX_COMBO1_START: number = 930;
const LX_COMBO2_START: number = 1380;
const LX_COMBO_FADE: number = 140;

@Component
export struct Lx17LayoutPreview {
  @Prop @Watch('onControlChanged') active: boolean = false;
  @Prop @Watch('onControlChanged') trigger: number = 0;
  @Prop @Watch('onConfigChanged') leftPrefix: boolean = true;
  onRequestPlay: () => void = () => {
  };

  private ctx: CanvasRenderingContext2D = new CanvasRenderingContext2D(new RenderingContextSettings(true));
  private player: PreviewPlayer = new PreviewPlayer();
  private palette: PreviewPalette = new PreviewPalette();
  private canvasReady: boolean = false;

  aboutToAppear(): void {
    const context: common.Context = this.getUIContext().getHostContext() as common.Context;
    this.palette = resolvePalette(context);
    this.player.configure(LX_CYCLE, LX_IDLE, (elapsed: number) => this.draw(elapsed));
  }

  aboutToDisappear(): void {
    this.player.dispose();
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
    this.player.setParams(LX_CYCLE, LX_IDLE);
    this.player.restart();
  }

  private onPreviewTap(): void {
    if (!this.player.isPlaying()) {
      this.onRequestPlay();
      return;
    }
    this.player.restart();
  }

  // 与 Android Lx17LayoutPreviewView 同口径：三次缓出
  private easeOutCubic(value: number): number {
    const inv: number = 1 - clamp01(value);
    return 1 - inv * inv * inv;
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
    drawRounded(ctx, 0, 0, width, height, 10, this.palette.field);

    const innerWidth: number = width - padding * 2;
    const captionArea: number = 20;
    const keyboardTop: number = padding;
    const keyboardBottom: number = height - padding - captionArea;
    const gap: number = 4;
    const rowHeight: number = (keyboardBottom - keyboardTop - gap * 2) / 3;

    const prefixAppear: number = this.leftPrefix ? this.easeOutCubic(progress(elapsed, 160, 420)) : 0;
    const prefixWidth: number = innerWidth * 0.1457;
    const prefixShift: number = -(1 - prefixAppear) * (prefixWidth + gap);
    const keysLeft: number = this.leftPrefix ? padding + prefixWidth + gap : padding;
    const keysAreaWidth: number = width - padding - keysLeft;
    const cols: number = 6;
    const keyGap: number = 3.5;
    const keyWidth: number = (keysAreaWidth - keyGap * (cols - 1)) / cols;

    if (this.leftPrefix && prefixAppear > 0) {
      const left: number = padding + prefixShift;
      drawRounded(ctx, left, keyboardTop, prefixWidth, keyboardBottom - keyboardTop, 7, this.palette.accent,
        0.14 * prefixAppear);
      const centerX: number = left + prefixWidth / 2;
      const centerY: number = (keyboardTop + keyboardBottom) / 2;
      let combos: string[] = [];
      if (elapsed >= LX_COMBO2_START) {
        combos = ['hen', 'pen', 'pin'];
      } else if (elapsed >= LX_COMBO1_START) {
        combos = ['h', 'p'];
      }
      if (combos.length === 0) {
        const chars: string[] = ['拼', '音'];
        const lineHeight: number = 14;
        for (let index = 0; index < chars.length; index++) {
          const y: number = centerY + (index - (chars.length - 1) / 2) * lineHeight;
          drawText(ctx, chars[index], centerX, y, 10, this.palette.accent, 'center', prefixAppear);
        }
      } else {
        const comboStart: number = elapsed >= LX_COMBO2_START ? LX_COMBO2_START : LX_COMBO1_START;
        const comboAlpha: number = progress(elapsed, comboStart, LX_COMBO_FADE);
        const rowStep: number = rowHeight + gap;
        for (let index = 0; index < combos.length; index++) {
          const y: number = keyboardTop + index * rowStep + rowHeight / 2;
          drawText(ctx, combos[index], centerX, y, 9, this.palette.accent, 'center',
            prefixAppear * comboAlpha, prefixWidth - 6);
        }
      }
    }

    let keyIndex: number = 0;
    for (let rowIndex = 0; rowIndex < 3; rowIndex++) {
      const count: number = rowIndex < 2 ? 6 : 5;
      const top: number = keyboardTop + rowIndex * (rowHeight + gap);
      for (let colIndex = 0; colIndex < count; colIndex++) {
        const left: number = keysLeft + colIndex * (keyWidth + keyGap);
        const pressed: boolean = (keyIndex === 0 && elapsed >= LX_KEY1_START && elapsed <= LX_KEY1_END)
          || (keyIndex === 1 && elapsed >= LX_KEY2_START && elapsed <= LX_KEY2_END);
        const scale: number = pressed ? 0.94 : 1;
        const cx: number = left + keyWidth / 2;
        const cy: number = top + rowHeight / 2;
        const halfW: number = keyWidth / 2 * scale;
        const halfH: number = rowHeight / 2 * scale;
        drawRounded(ctx, cx - halfW, cy - halfH, halfW * 2, halfH * 2, 5,
          pressed ? this.palette.accent : this.palette.card);
        const label: string = keyIndex < LX17_KEYS.length ? LX17_KEYS[keyIndex].label : '';
        drawText(ctx, label, cx, cy, 9.5, pressed ? this.palette.white : this.palette.title, 'center', 1,
          keyWidth - 3);
        keyIndex++;
      }
    }

    const caption: string = this.leftPrefix ? '显示左侧拼音选择栏' : '隐藏左侧拼音选择栏';
    drawText(ctx, caption, padding, height - padding - 6, 10.5, this.palette.label, 'left', 1, innerWidth);
  }

  build() {
    Canvas(this.ctx)
      .width('100%')
      .height(150)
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
