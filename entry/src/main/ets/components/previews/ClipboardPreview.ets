import { common } from '@kit.AbilityKit';
import {
  PreviewPalette, PreviewPlayer, drawRounded, drawText, easeOut, progress, resolvePalette
} from './PreviewKit';

// 设置页预览 · 剪切板设置 / 剪贴板

const CB_CYCLE: number = 4600;
const CB_IDLE: number = 3000;
const CB_NEW_ITEM_AT: number = 1900;
const CB_BASE_ITEMS: string[] = [
  'https://example.com/...',
  '这是一段示例文本',
  '123456',
  '今天的天气不错',
  '剪贴板内容'
];

@Component
export struct ClipboardPreview {
  @Prop @Watch('onControlChanged') active: boolean = false;
  @Prop @Watch('onControlChanged') trigger: number = 0;
  @Prop @Watch('onConfigChanged') historyEnabled: boolean = true;
  @Prop @Watch('onLimitChanged') historyLimit: number = 50;
  onRequestPlay: () => void = () => {
  };

  private ctx: CanvasRenderingContext2D = new CanvasRenderingContext2D(new RenderingContextSettings(true));
  private player: PreviewPlayer = new PreviewPlayer();
  private palette: PreviewPalette = new PreviewPalette();
  private canvasReady: boolean = false;

  aboutToAppear(): void {
    const context: common.Context = this.getUIContext().getHostContext() as common.Context;
    this.palette = resolvePalette(context);
    this.player.configure(CB_CYCLE, CB_IDLE, (elapsed: number) => this.draw(elapsed));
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
    this.player.setParams(CB_CYCLE, CB_IDLE);
    this.player.restart();
  }

  // 条数滑杆拖动中只重绘，不打断播放进度
  onLimitChanged(): void {
    this.player.redraw();
  }

  private onPreviewTap(): void {
    if (!this.player.isPlaying()) {
      this.onRequestPlay();
      return;
    }
    this.player.restart();
  }

  private drawItem(left: number, top: number, right: number, bottom: number, text: string,
    alpha: number, highlight: boolean): void {
    if (right - left <= 0 || bottom - top <= 0 || alpha <= 0) {
      return;
    }
    const ctx: CanvasRenderingContext2D = this.ctx;
    drawRounded(ctx, left, top, right - left, bottom - top, 6,
      highlight ? this.palette.accent : this.palette.card, alpha * (highlight ? 46 / 255 : 1));
    drawText(ctx, text, left + 8, (top + bottom) / 2, 12, this.palette.title, 'left', alpha, right - left - 16);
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

    if (!this.historyEnabled) {
      drawText(ctx, '已关闭剪贴板历史记录', width / 2, height / 2, 13, this.palette.label, 'center', 1,
        width - padding * 2);
      return;
    }

    const left: number = padding;
    const right: number = width - padding;
    const top: number = padding;
    const captionArea: number = 18;
    const bottom: number = height - padding - captionArea;
    const gap: number = 6;
    const rowHeight: number = 26;
    const pitch: number = rowHeight + gap;
    const showNew: boolean = elapsed >= CB_NEW_ITEM_AT;
    const slide: number = showNew ? easeOut(progress(elapsed, CB_NEW_ITEM_AT, 320)) : 0;
    const items: string[] = [];
    if (showNew) {
      items.push('新复制的文本');
    }
    for (const item of CB_BASE_ITEMS) {
      items.push(item);
    }
    const limit: number = Math.max(1, this.historyLimit);
    const visibleCount: number = Math.min(items.length, limit);
    const shiftY: number = showNew ? -(1 - slide) * pitch : 0;

    for (let index = 0; index < visibleCount; index++) {
      const enter: number = progress(elapsed, index * 70, 240);
      if (enter <= 0) {
        continue;
      }
      const y: number = top + index * pitch + shiftY + (1 - enter) * 4;
      if (y + rowHeight <= top || y >= bottom) {
        continue;
      }
      const highlight: boolean = index === 0 && showNew;
      this.drawItem(left, y, right, Math.min(y + rowHeight, bottom), items[index], enter, highlight);
    }

    const caption: string = `上限 ${this.historyLimit} 条`;
    drawText(ctx, caption, padding, height - padding - 6, 10.5, this.palette.label, 'left', 1, width - padding * 2);
  }

  build() {
    Canvas(this.ctx)
      .width('100%')
      .height(164)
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
