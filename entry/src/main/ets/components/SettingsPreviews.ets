import { common } from '@kit.AbilityKit';
import { DOUBLE_MNEMONICS, LX17_KEYS } from '../keyboard/KeyMaps';

// 设置页按需播放的动效预览：静止在代表帧，由页面调整对应条目触发播放，行为与 Android AnimatedPreviewView 对齐。

class PreviewPlayer {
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

class PreviewPalette {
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

function resolvePalette(context: common.Context): PreviewPalette {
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

function clamp01(value: number): number {
  return Math.max(0, Math.min(1, value));
}

function progress(elapsed: number, start: number, duration: number): number {
  if (duration <= 0) {
    return 1;
  }
  return clamp01((elapsed - start) / duration);
}

function easeOut(value: number): number {
  const inv: number = 1 - clamp01(value);
  return 1 - inv * inv;
}

function easeInOut(value: number): number {
  const v: number = clamp01(value);
  return v * v * (3 - 2 * v);
}

function pingPong(value: number): number {
  const v: number = clamp01(value);
  return v <= 0.5 ? v * 2 : (1 - v) * 2;
}

function fontOf(size: number, bold: boolean = false): string {
  return `${bold ? 'bold ' : ''}${size}vp sans-serif`;
}

function drawRounded(ctx: CanvasRenderingContext2D, x: number, y: number, w: number, h: number, radius: number,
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

function drawCircle(ctx: CanvasRenderingContext2D, cx: number, cy: number, radius: number,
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

function measureTextWidth(ctx: CanvasRenderingContext2D, text: string, size: number,
  bold: boolean = false): number {
  ctx.font = fontOf(size, bold);
  ctx.textBaseline = 'middle';
  return ctx.measureText(text).width;
}

// 以垂直中心定位文本；超宽时按可用宽度水平压缩并还原
function drawText(ctx: CanvasRenderingContext2D, text: string, x: number, centerY: number, size: number,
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

// ---------------- 输入设置 / 中文输入 ----------------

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

// ---------------- 输入设置 / 双拼输入 ----------------

const DP_CYCLE: number = 4600;
const DP_IDLE: number = 2300;
const DP_CANDIDATE_AT: number = 1620;
const DP_SELECT_AT: number = 2080;
const DP_FIRST_START: number = 260;
const DP_FIRST_END: number = 900;
const DP_SECOND_START: number = 920;
const DP_SECOND_END: number = 1560;
const DP_KEY_ROWS: string[][] = [
  ['Q', 'W', 'E', 'R', 'T', 'Y', 'U', 'I', 'O', 'P'],
  ['A', 'S', 'D', 'F', 'G', 'H', 'J', 'K', 'L'],
  ['Z', 'X', 'C', 'V', 'B', 'N', 'M']
];

function progressInOut(elapsed: number, start: number, end: number): number {
  if (elapsed <= start || elapsed >= end) {
    return 0;
  }
  const mid: number = (start + end) / 2;
  if (elapsed <= mid) {
    return clamp01((elapsed - start) / (mid - start));
  }
  return clamp01(1 - (elapsed - mid) / (end - mid));
}

function mnemonicMapOf(schema: string): Map<string, string> {
  const map: Map<string, string> | undefined = DOUBLE_MNEMONICS.get(schema);
  if (map !== undefined) {
    return map;
  }
  const fallback: Map<string, string> | undefined = DOUBLE_MNEMONICS.get('flypy');
  return fallback !== undefined ? fallback : new Map<string, string>();
}

function mnemonicTokensOf(map: Map<string, string>, letter: string): string[] {
  const raw: string | undefined = map.get(letter);
  if (raw === undefined || raw.length === 0) {
    return [];
  }
  const tokens: string[] = [];
  for (const token of raw.split(' ')) {
    if (token.length > 0) {
      tokens.push(token);
    }
  }
  return tokens;
}

function findKeyForToken(map: Map<string, string>, token: string): string {
  let found: string = '';
  map.forEach((value: string, key: string) => {
    if (found.length > 0) {
      return;
    }
    for (const part of value.split(' ')) {
      if (part.toLowerCase() === token.toLowerCase()) {
        found = key;
        return;
      }
    }
  });
  return found;
}

@Component
export struct DoublePinyinPreview {
  @Prop @Watch('onControlChanged') active: boolean = false;
  @Prop @Watch('onControlChanged') trigger: number = 0;
  @Prop @Watch('onConfigChanged') schema: string = 'flypy';
  @Prop @Watch('onConfigChanged') showMnemonic: boolean = true;
  onRequestPlay: () => void = () => {
  };

  private ctx: CanvasRenderingContext2D = new CanvasRenderingContext2D(new RenderingContextSettings(true));
  private player: PreviewPlayer = new PreviewPlayer();
  private palette: PreviewPalette = new PreviewPalette();
  private canvasReady: boolean = false;

  aboutToAppear(): void {
    const context: common.Context = this.getUIContext().getHostContext() as common.Context;
    this.palette = resolvePalette(context);
    this.player.configure(DP_CYCLE, DP_IDLE, (elapsed: number) => this.draw(elapsed));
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
    this.player.setParams(DP_CYCLE, DP_IDLE);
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

    const mnemonicMap: Map<string, string> = mnemonicMapOf(this.schema);
    let firstLetter: string = findKeyForToken(mnemonicMap, 'sh');
    if (firstLetter.length === 0) {
      firstLetter = 'U';
    }
    let secondLetter: string = findKeyForToken(mnemonicMap, 'uang');
    if (secondLetter.length === 0) {
      secondLetter = 'L';
    }
    const keyString: string = `${firstLetter.toLowerCase()}${secondLetter.toLowerCase()}`;

    const composingTop: number = padding;
    const composingBottom: number = composingTop + 22;
    const composingCenter: number = (composingTop + composingBottom) / 2;
    if (elapsed >= DP_CANDIDATE_AT) {
      drawText(ctx, keyString, padding + 2, composingCenter, 13, this.palette.accent, 'left');
      drawText(ctx, '双拼按键串', width - padding - 2, composingCenter, 10, this.palette.label, 'right', 1,
        (width - padding * 2) * 0.5);
    }

    const barTop: number = composingBottom + 6;
    const barBottom: number = barTop + 30;
    const keysTop: number = barBottom + 6;
    const keyHeight: number = 28;
    const keyGap: number = 3;
    const rowGap: number = 3;
    const keyboardWidth: number = width - padding * 2;
    const keyWidth: number = (keyboardWidth - keyGap * 9) / 10;
    drawRounded(ctx, padding, barTop, keyboardWidth, barBottom - barTop, 8, this.palette.bar);

    const barCenter: number = (barTop + barBottom) / 2;
    if (elapsed >= DP_CANDIDATE_AT) {
      const appear: number = progress(elapsed, DP_CANDIDATE_AT, 160);
      const selectProgress: number = progress(elapsed, DP_SELECT_AT, 180);
      const candidates: string[] = ['双', '爽', '霜', '双十一'];
      let x: number = padding + 12;
      const rightLimit: number = width - padding - 10;
      for (let index = 0; index < candidates.length; index++) {
        const word: string = candidates[index];
        const selected: boolean = index === 0 && selectProgress > 0;
        const w: number = measureTextWidth(ctx, word, 15);
        if (x + w > rightLimit && index > 0) {
          break;
        }
        if (selected) {
          const highlightRight: number = Math.min(x + w + 8, rightLimit + 8);
          drawRounded(ctx, x - 8, barTop + 4, highlightRight - (x - 8), barBottom - barTop - 8, 6,
            this.palette.accent, selectProgress * 235 / 255);
          drawText(ctx, word, x, barCenter, 15, this.palette.white, 'left');
        } else {
          const alpha: number = index === 0 ? 1 : appear;
          drawText(ctx, word, x, barCenter, 15, this.palette.keyText, 'left', alpha);
        }
        x += w + 16;
      }
    }

    const firstPress: number = elapsed >= DP_FIRST_START && elapsed <= DP_FIRST_END
      ? progressInOut(elapsed, DP_FIRST_START, DP_FIRST_END) : 0;
    const secondPress: number = elapsed >= DP_SECOND_START && elapsed <= DP_SECOND_END
      ? progressInOut(elapsed, DP_SECOND_START, DP_SECOND_END) : 0;

    for (let rowIndex = 0; rowIndex < DP_KEY_ROWS.length; rowIndex++) {
      const row: string[] = DP_KEY_ROWS[rowIndex];
      const rowWidth: number = keyWidth * row.length + keyGap * (row.length - 1);
      const rowLeft: number = padding + (keyboardWidth - rowWidth) / 2;
      const top: number = keysTop + rowIndex * (keyHeight + rowGap);
      for (let colIndex = 0; colIndex < row.length; colIndex++) {
        const letter: string = row[colIndex];
        const left: number = rowLeft + colIndex * (keyWidth + keyGap);
        const press: number = letter === firstLetter ? firstPress : (letter === secondLetter ? secondPress : 0);
        const pressed: boolean = press > 0;
        const scale: number = 1 + 0.12 * press;
        const cx: number = left + keyWidth / 2;
        const cy: number = top + keyHeight / 2;
        const halfW: number = keyWidth / 2 * scale;
        const halfH: number = keyHeight / 2 * scale;
        drawRounded(ctx, cx - halfW, cy - halfH, halfW * 2, halfH * 2, 4,
          pressed ? this.palette.accent : this.palette.card);
        const tokens: string[] = mnemonicTokensOf(mnemonicMap, letter);
        const hasMnemonic: boolean = this.showMnemonic && tokens.length > 0;
        const textColor: string = pressed ? this.palette.white : this.palette.title;
        if (hasMnemonic) {
          drawText(ctx, letter, cx, top + 9, 11.5, textColor, 'center');
          const mnemonicColor: string = pressed ? this.palette.white : this.palette.label;
          const count: number = Math.min(tokens.length, 2);
          for (let tokenIndex = 0; tokenIndex < count; tokenIndex++) {
            drawText(ctx, tokens[tokenIndex], cx, top + 18.5 + tokenIndex * 6.8, 6.2, mnemonicColor, 'center', 1,
              keyWidth - 2);
          }
        } else {
          drawText(ctx, letter, cx, cy, 11.5, textColor, 'center');
        }
      }
    }

    let caption: string = `双拼按键 ${keyString}`;
    if (elapsed < DP_FIRST_START) {
      caption = '输入 shuang';
    } else if (elapsed < DP_SECOND_START) {
      caption = `按下首键 ${firstLetter}（sh）`;
    } else if (elapsed < DP_SECOND_END) {
      caption = `按下次键 ${secondLetter}（uang）`;
    }
    drawText(ctx, caption, padding, height - padding - 6, 10.5, this.palette.label, 'left', 1,
      width - padding * 2);
  }

  build() {
    Canvas(this.ctx)
      .width('100%')
      .height(198)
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

// ---------------- 输入设置 / 表情输入 ----------------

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

// ---------------- 键盘设置 / 候选词 ----------------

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

// ---------------- 键盘设置 / 输入辅助 ----------------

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

// ---------------- 键盘设置 / 按键（短按气泡与长按选择弹窗） ----------------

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

// ---------------- 键盘设置 / 键盘布局（乱序17 左侧拼音选择） ----------------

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

// ---------------- 剪切板设置 / 剪贴板 ----------------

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
