import { common } from '@kit.AbilityKit';
import {
  PreviewPalette, PreviewPlayer, drawRounded, drawText, measureTextWidth, progress, resolvePalette
} from './PreviewKit';

// 设置页预览 · 输入设置 / 表情输入

const EM_CYCLE: number = 4200;
const EM_IDLE: number = 2000;

@Component
export struct EmojiInputPreview {
  @Prop @Watch('onControlChanged') active: boolean = false;
  @Prop @Watch('onControlChanged') trigger: number = 0;
  @Prop @Watch('onConfigChanged') showEmoji: boolean = true;
  onRequestPlay: () => void = () => {
  };

  private ctx: CanvasRenderingContext2D = new CanvasRenderingContext2D(new RenderingContextSettings(true));
  private player: PreviewPlayer = new PreviewPlayer();
  private palette: PreviewPalette = new PreviewPalette();
  private canvasReady: boolean = false;

  aboutToAppear(): void {
    const context: common.Context = this.getUIContext().getHostContext() as common.Context;
    this.palette = resolvePalette(context);
    this.player.configure(EM_CYCLE, EM_IDLE, (elapsed: number) => this.draw(elapsed));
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
    this.player.setParams(EM_CYCLE, EM_IDLE);
    this.player.restart();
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
    drawRounded(ctx, 0, 0, width, height, 10, this.palette.field);

    const composingTop: number = padding;
    const composingBottom: number = composingTop + 22;
    const barTop: number = composingBottom + 2;
    const barBottom: number = barTop + 42;
    drawRounded(ctx, padding, barTop, width - padding * 2, barBottom - barTop, 8, this.palette.bar);

    let typed: number = 2;
    if (elapsed < 220) {
      typed = 0;
    } else if (elapsed < 460) {
      typed = 1;
    }
    const composing: string = 'ai'.substring(0, typed);
    const composingCenter: number = (composingTop + composingBottom) / 2;
    const textLeft: number = padding + 10;
    drawText(ctx, composing, textLeft, composingCenter, 13, this.palette.accent, 'left');
    if (Math.floor(elapsed / 480) % 2 === 0) {
      const textW: number = measureTextWidth(ctx, composing, 13);
      const cursorX: number = textLeft + textW + 2;
      ctx.globalAlpha = 1;
      ctx.fillStyle = this.palette.accent;
      ctx.fillRect(cursorX, composingCenter - 8, 1.6, 16);
    }

    const barCenter: number = (barTop + barBottom) / 2;
    const appear: number = progress(elapsed, 700, 160);
    const rightLimit: number = width - padding - 10;
    let x: number = padding + 12;
    if (elapsed >= 700) {
      const candidates: string[] = ['爱', '哎', '埃'];
      for (let index = 0; index < candidates.length; index++) {
        const word: string = candidates[index];
        const w: number = measureTextWidth(ctx, word, 17);
        if (x + w > rightLimit) {
          break;
        }
        drawText(ctx, word, x, barCenter, 17, this.palette.keyText, 'left', appear);
        x += w + 16;
      }
      if (this.showEmoji) {
        const emojis: string[] = ['😀', '😍'];
        for (let index = 0; index < emojis.length; index++) {
          const pop: number = progress(elapsed, 1250 + index * 220, 200);
          if (pop <= 0) {
            continue;
          }
          const emoji: string = emojis[index];
          const size: number = 18 * (0.75 + 0.25 * pop);
          const w: number = measureTextWidth(ctx, emoji, size);
          if (x + w > rightLimit) {
            continue;
          }
          drawText(ctx, emoji, x, barCenter + (1 - pop) * 4, size, this.palette.keyText, 'left', pop);
          x += w + 12;
        }
      }
    }

    const caption: string = this.showEmoji ? '候选栏追加 Emoji 表情' : '仅显示文字候选，不显示 Emoji';
    drawText(ctx, caption, padding, height - padding - 6, 10.5, this.palette.label, 'left', 1,
      width - padding * 2);
  }

  build() {
    Canvas(this.ctx)
      .width('100%')
      .height(112)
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
