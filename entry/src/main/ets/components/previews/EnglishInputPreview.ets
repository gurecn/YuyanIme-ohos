import { common } from '@kit.AbilityKit';
import {
  PreviewPalette, PreviewPlayer, drawRounded, drawText, measureTextWidth, progress, resolvePalette
} from './PreviewKit';

// 设置页预览 · 输入设置 / 英文输入（拼写模式 / 直输模式与自动追加空格）

const EN_CYCLE: number = 4800;
const EN_IDLE: number = 1800;
const EN_WORD: string = 'hello';
const EN_PREFIX: string = 'hel';
const EN_TYPING_START: number = 200;
const EN_CHAR_INTERVAL: number = 240;
const EN_CANDIDATES_AT: number = 1000;
const EN_SELECT_AT: number = 1600;
const EN_COMMIT_AT: number = 2100;
const EN_COMPLETIONS: string[] = ['hello', 'help', 'hell', 'helmet'];

@Component
export struct EnglishInputPreview {
  @Prop @Watch('onControlChanged') active: boolean = false;
  @Prop @Watch('onControlChanged') trigger: number = 0;
  @Prop @Watch('onConfigChanged') completionEnabled: boolean = true;
  @Prop @Watch('onConfigChanged') spaceAuto: boolean = false;
  onRequestPlay: () => void = () => {
  };

  private ctx: CanvasRenderingContext2D = new CanvasRenderingContext2D(new RenderingContextSettings(true));
  private player: PreviewPlayer = new PreviewPlayer();
  private palette: PreviewPalette = new PreviewPalette();
  private canvasReady: boolean = false;

  aboutToAppear(): void {
    const context: common.Context = this.getUIContext().getHostContext() as common.Context;
    this.palette = resolvePalette(context);
    this.player.configure(EN_CYCLE, EN_IDLE, (elapsed: number) => this.draw(elapsed));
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
    this.player.setParams(EN_CYCLE, EN_IDLE);
    this.player.restart();
  }

  private onPreviewTap(): void {
    if (!this.player.isPlaying()) {
      this.onRequestPlay();
      return;
    }
    if (!this.handlePreviewClick(this.player.getElapsed())) {
      this.player.restart();
    }
  }

  private handlePreviewClick(elapsed: number): boolean {
    if (this.completionEnabled && elapsed < EN_COMMIT_AT) {
      this.player.seekTo(EN_COMMIT_AT + 60);
      return true;
    }
    return false;
  }

  private typedCount(elapsed: number, total: number): number {
    if (elapsed < EN_TYPING_START) {
      return 0;
    }
    const count: number = Math.floor((elapsed - EN_TYPING_START) / EN_CHAR_INTERVAL) + 1;
    return Math.max(0, Math.min(total, count));
  }

  private captionText(elapsed: number): string {
    if (!this.completionEnabled) {
      return '拼写模式已关闭：按键直接上屏';
    }
    if (elapsed < EN_CANDIDATES_AT) {
      return `输入 ${EN_PREFIX}`;
    }
    if (elapsed < EN_COMMIT_AT) {
      return `选择候选「${EN_WORD}」`;
    }
    return this.spaceAuto ? '选择候选后自动追加空格' : '选择候选后不追加空格';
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

    const fieldTop: number = padding;
    const fieldBottom: number = fieldTop + 34;
    drawRounded(ctx, padding, fieldTop, width - padding * 2, fieldBottom - fieldTop, 8, this.palette.card);

    const barTop: number = fieldBottom + 8;
    const barBottom: number = barTop + 42;
    drawRounded(ctx, padding, barTop, width - padding * 2, barBottom - barTop, 8, this.palette.bar);

    let committed: string = '';
    let composing: string = '';
    if (this.completionEnabled) {
      if (elapsed >= EN_COMMIT_AT) {
        committed = EN_WORD;
      } else {
        composing = EN_WORD.substring(0, this.typedCount(elapsed, EN_PREFIX.length));
      }
    } else {
      committed = EN_WORD.substring(0, this.typedCount(elapsed, EN_WORD.length));
    }

    const textCenterY: number = (fieldTop + fieldBottom) / 2;
    let cursorX: number = padding + 10;
    if (committed.length > 0) {
      drawText(ctx, committed, cursorX, textCenterY, 15, this.palette.keyText, 'left');
      cursorX += measureTextWidth(ctx, committed, 15);
    }

    if (this.completionEnabled && elapsed >= EN_COMMIT_AT && this.spaceAuto) {
      const spaceAlpha: number = progress(elapsed, EN_COMMIT_AT, 220) * 70 / 255;
      const spaceWidth: number = measureTextWidth(ctx, ' ', 15);
      drawRounded(ctx, cursorX, textCenterY - 9, spaceWidth, 18, 3, this.palette.accent, spaceAlpha);
      cursorX += spaceWidth;
    }

    if (composing.length > 0) {
      drawText(ctx, composing, cursorX, textCenterY, 13, this.palette.accent, 'left');
      cursorX += measureTextWidth(ctx, composing, 13);
    }
    if (Math.floor(elapsed / 480) % 2 === 0) {
      ctx.globalAlpha = 1;
      ctx.fillStyle = this.palette.accent;
      ctx.fillRect(cursorX + 1.5, textCenterY - 8, 1.6, 16);
    }

    const barCenter: number = (barTop + barBottom) / 2;
    if (!this.completionEnabled) {
      drawText(ctx, '直输模式', padding + 12, barCenter, 13, this.palette.keyText, 'left',
        150 / 255, width - padding * 2 - 24);
    } else if (elapsed >= EN_CANDIDATES_AT) {
      const appear: number = progress(elapsed, EN_CANDIDATES_AT, 160);
      const selectProgress: number = progress(elapsed, EN_SELECT_AT, 180);
      const committedNow: boolean = elapsed >= EN_COMMIT_AT;
      const tagText: string = committedNow ? '' : '补全';
      const tagPad: number = 7;
      const tagHeight: number = 18;
      const tagWidth: number = tagText.length > 0 ? measureTextWidth(ctx, tagText, 10) + tagPad * 2 : 0;
      const tagLeft: number = width - padding - 8 - tagWidth;
      const rightLimit: number = tagText.length > 0 ? tagLeft - 8 : width - padding - 8;

      let x: number = padding + 12;
      for (let index = 0; index < EN_COMPLETIONS.length; index++) {
        const word: string = EN_COMPLETIONS[index];
        const selected: boolean = index === 0 && selectProgress > 0 && !committedNow;
        const textWidth: number = measureTextWidth(ctx, word, 17);
        if (x + textWidth > rightLimit && index > 0) {
          break;
        }
        if (selected) {
          const padH: number = 8;
          const left: number = x - padH;
          const right: number = Math.min(x + textWidth + padH, rightLimit + padH);
          drawRounded(ctx, left, barTop + 6, right - left, (barBottom - 6) - (barTop + 6), 6,
            this.palette.accent, selectProgress * 235 / 255);
          drawText(ctx, word, x, barCenter, 17, this.palette.white, 'left');
        } else {
          const fadeOut: number = committedNow ? 1 - progress(elapsed, EN_COMMIT_AT, 260) : 1;
          const alpha: number = (index === 0 ? 1 : appear) * fadeOut;
          drawText(ctx, word, x, barCenter, 17, this.palette.keyText, 'left', alpha);
        }
        x += textWidth + 14;
      }
      if (tagText.length > 0) {
        const alpha: number = progress(elapsed, EN_CANDIDATES_AT, 160);
        const tagTop: number = barCenter - tagHeight / 2;
        drawRounded(ctx, tagLeft, tagTop, tagWidth, tagHeight, tagHeight / 2, this.palette.accent, alpha);
        drawText(ctx, tagText, tagLeft + tagWidth / 2, barCenter, 10, this.palette.white, 'center', alpha);
      }
    }

    drawText(ctx, this.captionText(elapsed), padding, height - padding - 6, 10.5, this.palette.label, 'left',
      1, width - padding * 2);
  }

  build() {
    Canvas(this.ctx)
      .width('100%')
      .height(132)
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
