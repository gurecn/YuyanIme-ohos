import { common } from '@kit.AbilityKit';
import {
  PreviewPalette, PreviewPlayer, drawRounded, drawText, measureTextWidth, progress, resolvePalette
} from './PreviewKit';

// 设置页预览 · 输入设置 / 中文输入

const CN_TYPING_START: number = 100;
const CN_CHAR_INTERVAL: number = 95;
const CN_CANDIDATES_AT: number = 850;
const CN_SELECT_AT: number = 1200;
const CN_COMMIT_AT: number = 1600;
const CN_ASSOC_STAGGER: number = 100;
const CN_DATE_NOTE_AT: number = 2500;
const CN_CYCLE: number = 4600;

@Component
export struct ChineseInputPreview {
  @Prop @Watch('onControlChanged') active: boolean = false;
  @Prop @Watch('onControlChanged') trigger: number = 0;
  @Prop @Watch('onConfigChanged') traditional: boolean = false;
  @Prop @Watch('onConfigChanged') association: boolean = true;
  @Prop @Watch('onConfigChanged') associationDate: boolean = true;
  onRequestPlay: () => void = () => {
  };

  private ctx: CanvasRenderingContext2D = new CanvasRenderingContext2D(new RenderingContextSettings(true));
  private player: PreviewPlayer = new PreviewPlayer();
  private palette: PreviewPalette = new PreviewPalette();
  private canvasReady: boolean = false;

  aboutToAppear(): void {
    const context: common.Context = this.getUIContext().getHostContext() as common.Context;
    this.palette = resolvePalette(context);
    this.player.configure(CN_CYCLE, this.idleTime(), (elapsed: number) => this.draw(elapsed));
  }

  aboutToDisappear(): void {
    this.player.dispose();
  }

  private idleTime(): number {
    if (this.associationDate) {
      return CN_SELECT_AT + 120;
    }
    return this.association ? CN_COMMIT_AT + 520 : CN_COMMIT_AT + 260;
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
    this.player.setParams(CN_CYCLE, this.idleTime());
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
    if (elapsed < CN_CANDIDATES_AT) {
      this.player.seekTo(CN_CANDIDATES_AT + 120);
      return true;
    }
    if (elapsed < CN_COMMIT_AT) {
      this.player.seekTo(CN_COMMIT_AT + 80);
      return true;
    }
    return false;
  }

  private composingText(elapsed: number): string {
    if (elapsed < CN_TYPING_START || elapsed >= CN_COMMIT_AT) {
      return '';
    }
    const full: string = 'shijian';
    const typed: number = Math.max(0,
      Math.min(full.length, Math.floor((elapsed - CN_TYPING_START) / CN_CHAR_INTERVAL) + 1));
    if (typed <= 0) {
      return '';
    }
    if (typed <= 3) {
      return full.substring(0, typed);
    }
    return `${full.substring(0, 3)}'${full.substring(3, typed)}`;
  }

  private selectionCandidates(): string[] {
    const words: string[] = this.traditional ? ['時間', '實踐', '事件'] : ['时间', '实践', '事件'];
    if (this.associationDate) {
      return words.concat([this.currentTimeText()]);
    }
    return words;
  }

  private currentTimeText(): string {
    const now: Date = new Date();
    return `${now.getHours()}:${now.getMinutes()}`;
  }

  private currentDateText(): string {
    const now: Date = new Date();
    return `${now.getMonth() + 1}月${now.getDate()}日`;
  }

  private primaryWord(): string {
    return this.traditional ? '時間' : '时间';
  }

  private associationWords(): string[] {
    if (this.traditional) {
      return ['長', '短', '緊', '段'];
    }
    return ['长', '短', '紧', '段'];
  }

  private captionText(elapsed: number): string {
    if (elapsed < CN_CANDIDATES_AT) {
      return '输入 shijian';
    }
    if (elapsed < CN_COMMIT_AT) {
      return `选择候选「${this.primaryWord()}」`;
    }
    if (this.associationDate && elapsed >= CN_DATE_NOTE_AT) {
      return `候选含当前时间 ${this.currentTimeText()} · 日期快捷码 rq → ${this.currentDateText()}`;
    }
    if (!this.association) {
      return '未开启中文联想，选择后候选栏为空';
    }
    return '选择后显示联想词';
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

    const composing: string = this.composingText(elapsed);
    const composingCenter: number = (composingTop + composingBottom) / 2;
    const composingStart: number = padding + 10;
    drawText(ctx, composing, composingStart, composingCenter, 13, this.palette.accent, 'left');
    if (elapsed >= CN_TYPING_START && elapsed < CN_COMMIT_AT && Math.floor(elapsed / 480) % 2 === 0) {
      const textW: number = measureTextWidth(ctx, composing, 13);
      const cursorX: number = composingStart + textW + 2;
      ctx.globalAlpha = 1;
      ctx.fillStyle = this.palette.accent;
      ctx.fillRect(cursorX, composingCenter - 8, 1.6, 16);
    }

    const candidateCenter: number = (barTop + barBottom) / 2;
    const tagText: string = elapsed >= CN_COMMIT_AT && this.association ? '联想' : '';
    const tagWidth: number = tagText.length > 0 ? measureTextWidth(ctx, tagText, 10, true) + 14 : 0;
    const tagLeft: number = width - padding - 8 - tagWidth;
    const rightLimit: number = tagText.length > 0 ? tagLeft - 8 : width - padding - 8;
    let x: number = padding + 10;

    if (elapsed >= CN_CANDIDATES_AT && elapsed < CN_COMMIT_AT) {
      const candidates: string[] = this.selectionCandidates();
      const primary: string = this.primaryWord();
      const primaryIndex: number = Math.max(0, candidates.indexOf(primary));
      const timeIndex: number = this.associationDate ? candidates.length - 1 : -1;
      const appear: number = progress(elapsed, CN_CANDIDATES_AT, 160);
      const selectProgress: number = progress(elapsed, CN_SELECT_AT, 180);
      for (let index = 0; index < candidates.length; index++) {
        const word: string = candidates[index];
        const selected: boolean = index === primaryIndex && selectProgress > 0;
        const w: number = measureTextWidth(ctx, word, 17);
        if (x + w > rightLimit && index > 0) {
          break;
        }
        if (selected) {
          const highlightRight: number = Math.min(x + w + 8, rightLimit + 8);
          drawRounded(ctx, x - 8, barTop + 6, highlightRight - (x - 8), barBottom - barTop - 12, 6,
            this.palette.accent, selectProgress * 235 / 255);
          drawText(ctx, word, x, candidateCenter, 17, this.palette.white, 'left');
        } else {
          const alpha: number = index === primaryIndex ? 1 : appear;
          const color: string = index === timeIndex ? this.palette.accent : this.palette.keyText;
          drawText(ctx, word, x, candidateCenter, 17, color, 'left', alpha);
        }
        x += w + 14;
      }
    } else if (elapsed >= CN_COMMIT_AT && this.association) {
      const words: string[] = this.associationWords();
      const tagAlpha: number = progress(elapsed, CN_COMMIT_AT, 160);
      for (let index = 0; index < words.length; index++) {
        const alpha: number = progress(elapsed, CN_COMMIT_AT + index * CN_ASSOC_STAGGER, 200);
        if (alpha <= 0) {
          continue;
        }
        const word: string = words[index];
        const w: number = measureTextWidth(ctx, word, 17);
        if (x + w > rightLimit && index > 0) {
          break;
        }
        drawText(ctx, word, x, candidateCenter + (1 - alpha) * 4, 17, this.palette.keyText, 'left', alpha);
        x += w + 16;
      }
      if (tagText.length > 0) {
        const tagTop: number = candidateCenter - 9;
        drawRounded(ctx, tagLeft, tagTop, tagWidth, 18, 9, this.palette.accent, tagAlpha);
        drawText(ctx, tagText, tagLeft + tagWidth / 2, candidateCenter, 10, this.palette.white, 'center', tagAlpha, 0,
          true);
      }
    }

    drawText(ctx, this.captionText(elapsed), padding, height - padding - 6, 10.5, this.palette.label, 'left', 1,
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
