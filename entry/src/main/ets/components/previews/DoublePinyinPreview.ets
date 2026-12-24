import { common } from '@kit.AbilityKit';
import { DOUBLE_MNEMONICS } from '../../keyboard/KeyMaps';
import {
  PreviewPalette, PreviewPlayer, clamp01, drawRounded, drawText, measureTextWidth, progress, resolvePalette
} from './PreviewKit';

// 设置页预览 · 输入设置 / 双拼输入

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
