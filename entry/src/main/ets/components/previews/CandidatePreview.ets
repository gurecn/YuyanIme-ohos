import { common } from '@kit.AbilityKit';
import {
  PreviewPalette, PreviewPlayer, clamp01, drawRounded, drawText, measureTextWidth, resolvePalette
} from './PreviewKit';

// 设置页预览 · 键盘设置 / 候选词

const CAND_CYCLE: number = 3800;
const CAND_IDLE: number = 1000;

@Component
export struct CandidatePreview {
  @Prop @Watch('onControlChanged') active: boolean = false;
  @Prop @Watch('onControlChanged') trigger: number = 0;
  @Prop @Watch('onConfigChanged') candidateSizeDp: number = 24;
  onRequestPlay: () => void = () => {
  };

  private ctx: CanvasRenderingContext2D = new CanvasRenderingContext2D(new RenderingContextSettings(true));
  private player: PreviewPlayer = new PreviewPlayer();
  private palette: PreviewPalette = new PreviewPalette();
  private canvasReady: boolean = false;

  aboutToAppear(): void {
    const context: common.Context = this.getUIContext().getHostContext() as common.Context;
    this.palette = resolvePalette(context);
    this.player.configure(CAND_CYCLE, CAND_IDLE, (elapsed: number) => this.draw(elapsed));
  }

  aboutToDisappear(): void {
    this.player.dispose();
  }

  private previewHeight(): number {
    return Math.max(50, Math.min(96, this.candidateSizeDp * 2.2 + 10));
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

  // 尺寸类滑杆拖动中只重绘，不打断播放进度
  onConfigChanged(): void {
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
    drawRounded(ctx, 0, 0, width, height, 10, this.palette.bar);

    const padding: number = 12;
    const composingArea: number = height * 0.34;
    const candidatesArea: number = height - composingArea;
    const size: number = this.candidateSizeDp;

    drawText(ctx, 'zhong\'guo', padding, composingArea / 2, Math.max(10, size * 0.53), this.palette.keyText, 'left',
      200 / 255, width - padding * 2);

    const candidates: string[] = ['中国', '中国人', '中等', '中'];
    const selectedIndex: number = Math.max(0,
      Math.min(candidates.length - 1, Math.floor((elapsed - 600) / 900)));
    let selectPulse: number = 0;
    if (elapsed >= 600) {
      const phase: number = (elapsed - 600) % 900;
      selectPulse = phase < 160 ? clamp01(phase / 160) : 1;
    }

    const candidateCenter: number = composingArea + candidatesArea / 2;
    let x: number = padding;
    const rightLimit: number = width - padding;
    for (let index = 0; index < candidates.length; index++) {
      const candidate: string = candidates[index];
      const selected: boolean = index === selectedIndex && selectPulse > 0;
      const w: number = measureTextWidth(ctx, candidate, size);
      if (x + w > rightLimit && index > 0) {
        break;
      }
      if (selected) {
        const highlightRight: number = Math.min(x + w + 7, rightLimit);
        drawRounded(ctx, x - 7, composingArea + 4, highlightRight - (x - 7), height - 8, 6,
          this.palette.accent, selectPulse * 235 / 255);
        drawText(ctx, candidate, x, candidateCenter, size, this.palette.white, 'left');
      } else {
        drawText(ctx, candidate, x, candidateCenter, size, this.palette.keyText, 'left');
      }
      x += w + 14;
    }
  }

  build() {
    Canvas(this.ctx)
      .width('100%')
      .height(this.previewHeight())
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
