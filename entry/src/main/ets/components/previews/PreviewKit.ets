import { common } from '@kit.AbilityKit';

// 设置页预览的共享层：16ms 播放器、资源色解析与 Canvas 绘制助手。
// 行为与 Android AnimatedPreviewView 对齐：静止在代表帧，由页面调整对应条目触发播放。

export class PreviewPlayer {
  private playingFlag: boolean = false;
  private elapsedMs: number = 0;
  private startTs: number = 0;
  private timer: number = -1;
  private cycleMs: number = 1000;
  private idleMs: number = 0;
  private draw: (elapsed: number) => void = () => {
  };

  configure(cycleMs: number, idleMs: number, draw: (elapsed: number) => void): void {
    this.cycleMs = cycleMs;
    this.idleMs = idleMs;
    this.draw = draw;
    this.elapsedMs = idleMs;
    this.draw(this.elapsedMs);
  }

  setParams(cycleMs: number, idleMs: number): void {
    this.cycleMs = cycleMs;
    this.idleMs = idleMs;
    if (!this.playingFlag) {
      this.elapsedMs = idleMs;
      this.draw(this.elapsedMs);
    }
  }

  isPlaying(): boolean {
    return this.playingFlag;
  }

  getElapsed(): number {
    return this.elapsedMs;
  }

  play(): void {
    this.playingFlag = true;
    this.elapsedMs = 0;
    this.startTs = Date.now();
    this.startTimer();
    this.draw(0);
  }

  stop(): void {
    this.playingFlag = false;
    this.stopTimer();
    this.elapsedMs = this.idleMs;
    this.draw(this.elapsedMs);
  }

  restart(): void {
    if (this.playingFlag) {
      this.elapsedMs = 0;
      this.startTs = Date.now();
      this.startTimer();
      this.draw(0);
    } else {
      this.stopTimer();
      this.elapsedMs = this.idleMs;
      this.draw(this.elapsedMs);
    }
  }

  seekTo(ms: number): void {
    const target: number = Math.max(0, Math.min(this.cycleMs, ms));
    this.elapsedMs = target;
    if (this.playingFlag) {
      this.startTs = Date.now() - target;
      this.startTimer();
    }
    this.draw(target);
  }

  refreshIdle(): void {
    if (!this.playingFlag) {
      this.elapsedMs = this.idleMs;
    }
    this.draw(this.elapsedMs);
  }

  redraw(): void {
    this.draw(this.elapsedMs);
  }

  dispose(): void {
    this.playingFlag = false;
    this.stopTimer();
  }

  private startTimer(): void {
    this.stopTimer();
    this.timer = setInterval(() => {
      const current: number = Date.now() - this.startTs;
      if (this.cycleMs <= 0) {
        return;
      }
      this.elapsedMs = current % this.cycleMs;
      this.draw(this.elapsedMs);
    }, 16);
  }

  private stopTimer(): void {
    if (this.timer >= 0) {
      clearInterval(this.timer);
      this.timer = -1;
    }
  }
}

export class PreviewPalette {
  accent: string = '#2891FF';
  field: string = '#F2F3F5';
  card: string = '#FFFFFF';
  label: string = '#888888';
  title: string = '#131415';
  bar: string = '#D5D8DC';
  keyText: string = '#131415';
  white: string = '#FFFFFF';
  popup: string = '#FFFFFF';
}

const RES_ACCENT: Resource = $r('app.color.app_accent');
const RES_FIELD: Resource = $r('app.color.app_field_bg');
const RES_CARD: Resource = $r('app.color.app_card_bg');
const RES_LABEL: Resource = $r('app.color.app_detail');
const RES_TITLE: Resource = $r('app.color.app_title');
const RES_BAR: Resource = $r('app.color.kbd_candidate_bg');
const RES_KEY_TEXT: Resource = $r('app.color.kbd_key_color');
const RES_POPUP: Resource = $r('app.color.kbd_bubble_bg');

function colorOf(context: common.Context, res: Resource, fallback: string): string {
  try {
    const raw: number = context.resourceManager.getColorSync(res.id);
    const argb: number = raw >>> 0;
    const r: number = (argb >>> 16) & 0xFF;
    const g: number = (argb >>> 8) & 0xFF;
    const b: number = argb & 0xFF;
    const a: number = ((argb >>> 24) & 0xFF) / 255;
    if (a >= 0.999) {
      return `rgb(${r}, ${g}, ${b})`;
    }
    return `rgba(${r}, ${g}, ${b}, ${a.toFixed(3)})`;
  } catch (error) {
    return fallback;
  }
}

export function resolvePalette(context: common.Context): PreviewPalette {
  const palette: PreviewPalette = new PreviewPalette();
  palette.accent = colorOf(context, RES_ACCENT, '#2891FF');
  palette.field = colorOf(context, RES_FIELD, '#F2F3F5');
  palette.card = colorOf(context, RES_CARD, '#FFFFFF');
  palette.label = colorOf(context, RES_LABEL, '#888888');
  palette.title = colorOf(context, RES_TITLE, '#131415');
  palette.bar = colorOf(context, RES_BAR, '#D5D8DC');
  palette.keyText = colorOf(context, RES_KEY_TEXT, '#131415');
  palette.popup = colorOf(context, RES_POPUP, '#FFFFFF');
  return palette;
}

export function clamp01(value: number): number {
  return Math.max(0, Math.min(1, value));
}

export function progress(elapsed: number, start: number, duration: number): number {
  if (duration <= 0) {
    return 1;
  }
  return clamp01((elapsed - start) / duration);
}

export function easeOut(value: number): number {
  const inv: number = 1 - clamp01(value);
  return 1 - inv * inv;
}

export function easeInOut(value: number): number {
  const v: number = clamp01(value);
  return v * v * (3 - 2 * v);
}

export function pingPong(value: number): number {
  const v: number = clamp01(value);
  return v <= 0.5 ? v * 2 : (1 - v) * 2;
}

function fontOf(size: number, bold: boolean = false): string {
  return `${bold ? 'bold ' : ''}${size}vp sans-serif`;
}

export function drawRounded(ctx: CanvasRenderingContext2D, x: number, y: number, w: number, h: number, radius: number,
  color: string, alpha: number = 1): void {
  if (w <= 0 || h <= 0 || alpha <= 0) {
    return;
  }
  const r: number = Math.max(0, Math.min(radius, Math.min(w, h) / 2));
  ctx.globalAlpha = clamp01(alpha);
  ctx.beginPath();
  ctx.roundRect(x, y, w, h, r);
  ctx.fillStyle = color;
  ctx.fill();
  ctx.globalAlpha = 1;
}

export function drawCircle(ctx: CanvasRenderingContext2D, cx: number, cy: number, radius: number,
  color: string, alpha: number = 1): void {
  if (radius <= 0 || alpha <= 0) {
    return;
  }
  ctx.globalAlpha = clamp01(alpha);
  ctx.beginPath();
  ctx.arc(cx, cy, radius, 0, Math.PI * 2);
  ctx.fillStyle = color;
  ctx.fill();
  ctx.globalAlpha = 1;
}

export function measureTextWidth(ctx: CanvasRenderingContext2D, text: string, size: number,
  bold: boolean = false): number {
  ctx.font = fontOf(size, bold);
  ctx.textBaseline = 'middle';
  return ctx.measureText(text).width;
}

// 以垂直中心定位文本；超宽时按可用宽度水平压缩并还原
export function drawText(ctx: CanvasRenderingContext2D, text: string, x: number, centerY: number, size: number,
  color: string, align: CanvasTextAlign, alpha: number = 1, maxWidth: number = 0, bold: boolean = false): void {
  if (text.length === 0 || alpha <= 0) {
    return;
  }
  ctx.font = fontOf(size, bold);
  ctx.fillStyle = color;
  ctx.textAlign = align;
  ctx.textBaseline = 'middle';
  ctx.globalAlpha = clamp01(alpha);
  const measured: number = ctx.measureText(text).width;
  if (maxWidth > 0 && measured > maxWidth) {
    ctx.save();
    const scale: number = maxWidth / measured;
    ctx.translate(x, 0);
    ctx.scale(scale, 1);
    ctx.translate(-x, 0);
    ctx.fillText(text, x, centerY);
    ctx.restore();
  } else {
    ctx.fillText(text, x, centerY);
  }
  ctx.globalAlpha = 1;
}
