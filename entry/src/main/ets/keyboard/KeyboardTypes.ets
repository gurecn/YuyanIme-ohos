// 键盘公共类型与交互命令。面板只负责渲染并通过命令字符串回调页面，
// 页面据此驱动具体键盘（BaseKeyboard 子类）行为，新增布局时无需改动面板协议

export enum LayoutMode {
  QWERTY = 0,
  T9 = 1
}

export enum PanelMode {
  LETTERS = 0,
  SYMBOLS = 1,
  EMOJI = 2,
  SETTINGS = 3,
  LAYOUTS = 4,
  SHORTCUTS = 5,
  CLIPBOARD = 6,
  NUMBER = 7
}

// 候选栏当前内容的来源：引擎候选、联想词、算式结果，点击处理各不相同
export enum CandidateSource {
  ENGINE = 0,
  ASSOCIATE = 1
}

export interface KeyChoices {
  chars: string[];
  initial: number;
  sub: string;
}

export interface CandidateCell {
  index: number;
  span: number;
}

export const KEY_CODE_BACKSPACE: number = 0xFF08;
export const KEY_CODE_RETURN: number = 0xFF0D;
export const KEY_CODE_SPACE: number = 0x20;
export const KEY_CODE_COMMA: number = 0x2C;
export const KEY_CODE_PERIOD: number = 0x2E;
export const KEY_CODE_APOSTROPHE: number = 0x27;
export const KEY_CODE_PAGE_UP: number = 0xFF55;
export const KEY_CODE_PAGE_DOWN: number = 0xFF56;

export class KeyboardCommand {
  static readonly BACKSPACE: string = 'backspace';
  static readonly RETURN: string = 'return';
  static readonly SPACE: string = 'space';
  static readonly APOSTROPHE: string = 'apostrophe';
  static readonly COMMA: string = 'comma';
  static readonly PERIOD: string = 'period';
  static readonly SYMBOLS: string = 'symbols';
  static readonly NUMBER: string = 'number';
  static readonly LETTERS: string = 'letters';
  static readonly EMOJI: string = 'emoji';
  static readonly EMOJI_TOGGLE: string = 'emojiToggle';
  static readonly ENGLISH: string = 'english';
  static readonly HIDE: string = 'hide';
  static readonly LAYOUTS: string = 'layouts';
  static readonly SHORTCUTS: string = 'shortcuts';
  static readonly CLIPBOARD: string = 'clipboard';
  static readonly CLEAR_CLIPBOARD: string = 'clearClipboard';
  static readonly MORE_SETTINGS: string = 'moreSettings';
  static readonly RESET: string = 'reset';
  static readonly PAGE_UP: string = 'pageUp';
  static readonly PAGE_DOWN: string = 'pageDown';
  static readonly CANDIDATE_PANEL: string = 'candidatePanel';
  // 符号面板右侧列：网格纵向翻页与锁定（不经过引擎）
  static readonly SYMBOL_PAGE_UP: string = 'symbolPageUp';
  static readonly SYMBOL_PAGE_DOWN: string = 'symbolPageDown';
  static readonly SYMBOL_LOCK: string = 'symbolLock';

  // 字符上屏：走引擎按键流程（含长按候选、分词）
  static char(ch: string): string {
    return `char:${ch}`;
  }

  // 原样上屏：符号、表情、长按候选等不经过引擎的文本
  static raw(text: string): string {
    return `raw:${text}`;
  }

  // 九键左栏候选项（拼音或标点）：面板按行号渲染，键盘按行号取内容
  static left(index: number): string {
    return `left:${index}`;
  }

  // 候选栏项
  static candidate(index: number): string {
    return `candidate:${index}`;
  }

  // 删除一条剪贴板历史
  static clipboardRemove(id: string): string {
    return `clipboardRemove:${id}`;
  }

  // 九键数字格
  static grid(index: number): string {
    return `t9:${index}`;
  }

  // 切换到指定键盘布局
  static layout(layout: number): string {
    return `layout:${layout}`;
  }
}
