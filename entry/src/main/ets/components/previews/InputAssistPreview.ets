import { common } from '@kit.AbilityKit';
import {
  PreviewPalette, PreviewPlayer, drawCircle, drawRounded, drawText, measureTextWidth, pingPong, progress, resolvePalette
} from './PreviewKit';

// 设置页预览 · 键盘设置 / 输入辅助

const IA_CYCLE: number = 4000;
const IA_IDLE: number = 900;

@Component
export struct InputAssistPreview {
  @Prop @Watch('onControlChanged') active: boolean = false;
  @Prop @Watch('onControlChanged') trigger: number = 0;
  @Prop @Watch('onConfigChanged') spaceSwipeEnabled: boolean = true;
  @Prop @Watch('onSpeedChanged') swipeSpeed: number = 10;
  onRequestPlay: () => void = () => {
  };

  private ctx: CanvasRenderingContext2D = new CanvasRenderingContext2D(new RenderingContextSettings(true));
  private player: PreviewPlayer = new PreviewPlayer();
  private palette: PreviewPalette = new PreviewPalette();
  private canvasReady: boolean = false;

  aboutToAppear(): void {
    const context: common.Context = this.getUIContext().getHostContext() as common.Context;
    this.palette = resolvePalette(context);
    this.player.configure(IA_CYCLE, IA_IDLE, (elapsed: number) => this.draw(elapsed));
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
    this.player.setParams(IA_CYCLE, IA_IDLE);
    this.player.restart();
  }

  // 速度滑杆拖动中只重绘，不打断播放进度
  onSpeedChanged(): void {
    this.player.redraw();
  }

  private onPreviewTap(): void {
    if (!this.player.isPlaying()) {
      this.onRequestPlay();
      return;
    }
    this.player.restart();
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

    const fieldTop: number = padding;
    const fieldHeight: number = 38;
    const fieldBottom: number = fieldTop + fieldHeight;
    drawRounded(ctx, padding, fieldTop, innerWidth, fieldHeight, 8, this.palette.card);

    const text: string = '你好世界';
    const textLeft: number = padding + 12;
    const fieldCenter: number = (fieldTop + fieldBottom) / 2;
    drawText(ctx, text, textLeft, fieldCenter, 14, this.palette.title, 'left');
    const textW: number = measureTextWidth(ctx, text, 14);

    const sweep: number = progress(elapsed, 420, 640 + this.swipeSpeed * 48);
    const cursorX: number = this.spaceSwipeEnabled ? textLeft + textW * pingPong(sweep) : textLeft + textW;
    ctx.globalAlpha = 1;
    ctx.fillStyle = this.palette.accent;
    ctx.fillRect(cursorX + 1.5, fieldCenter - 9, 1.8, 18);

    const spaceTop: number = fieldBottom + 6;
    const spaceHeight: number = 26;
    const spaceBottom: number = spaceTop + spaceHeight;
    drawRounded(ctx, padding, spaceTop, innerWidth, spaceHeight, 7, this.palette.card);
    drawText(ctx, '空格', width / 2, (spaceTop + spaceBottom) / 2, 11, this.palette.label, 'center');
    if (this.spaceSwipeEnabled) {
      const dotRadius: number = 9;
      const dotMinX: number = padding + dotRadius + 4;
      const dotMaxX: number = width - padding - dotRadius - 4;
      const dotX: number = dotMinX + (dotMaxX - dotMinX) * pingPong(sweep);
      const dotY: number = (spaceTop + spaceBottom) / 2;
      drawCircle(ctx, dotX, dotY, dotRadius, this.palette.accent, 70 / 255);
      drawCircle(ctx, dotX, dotY, 3.2, this.palette.accent);
    }

    const symbolTop: number = spaceBottom + 6;
    const symbolHeight: number = 32;
    const symbols: string[] = [',', '。', '?', '！'];
    const gap: number = 5;
    const keyWidth: number = (innerWidth - gap * 3) / 4;
    for (let index = 0; index < symbols.length; index++) {
      const left: number = padding + index * (keyWidth + gap);
      drawRounded(ctx, left, symbolTop, keyWidth, symbolHeight, 6, this.palette.card);
      drawText(ctx, symbols[index], left + keyWidth / 2, symbolTop + symbolHeight / 2, 14, this.palette.title,
        'center');
    }

    const caption: string = this.spaceSwipeEnabled
      ? `空格滑动移光标 开 · 触发距离 ${this.swipeSpeed} vp`
      : '空格滑动移光标 关';
    drawText(ctx, caption, padding, height - padding - 6, 10.5, this.palette.label, 'left', 1, innerWidth);
  }

  build() {
    Canvas(this.ctx)
      .width('100%')
      .height(168)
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
