import { GridKeyboard } from './GridKeyboard';
import { LayoutMode } from './KeyboardTypes';

// 笔画码表用康熙部首码位（U+2F00 段）而不是「一丨丿丶」，视觉上形似笔画又能与汉字区分
const STROKE_GLYPHS: string[] = ['⼀', '⼁', '⼃', '⼂', '⼄', '*'];
const STROKE_CODES: string = 'HSPNZX';

// 笔画：stroke 方案，键面送大写 H/S/P/N/Z/X，预编辑把编码换成形似笔画
export class StrokeKeyboard extends GridKeyboard {
  constructor() {
    super(LayoutMode.STROKE);
  }

  protected chineseSchemaId(): string {
    return 'stroke';
  }

  displayComposition(preedit: string): string {
    let display: string = '';
    for (let i = 0; i < preedit.length; i++) {
      const ch: string = preedit.charAt(i);
      const position: number = STROKE_CODES.indexOf(ch.toUpperCase());
      display += position >= 0 ? STROKE_GLYPHS[position] : ch;
    }
    return display;
  }
}
