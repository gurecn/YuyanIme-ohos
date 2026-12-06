import { hilog } from '@kit.PerformanceAnalysisKit';
import { RimeEngine } from '../core/RimeEngine';
import { BaseKeyboard } from './BaseKeyboard';
import { KEY_CODE_APOSTROPHE, LayoutMode } from './KeyboardTypes';
import { T9_DIGITS, T9_KEYS, T9_PUNCTUATIONS } from './KeyMaps';

const DOMAIN: number = 0x3200;
const TAG: string = 'YYIRime';

// 九键中文：t9_pinyin 方案。按键送分组大写字母，界面显示数字；
// 左栏把当前编码拆成拼音供点选，候选上方的预览取首候选的真实拼音
export class T9Keyboard extends BaseKeyboard {
  private codeList: string[] = [];
  private code: string = '';
  private preedit: string = '';
  private spelling: string = '';

  constructor() {
    super(LayoutMode.T9);
  }

  protected chineseSchemaId(): string {
    return 't9_pinyin';
  }

  // 预编辑区把字母编码换成数字，如 ADG -> 236
  displayComposition(preedit: string): string {
    let display: string = '';
    for (let i = 0; i < preedit.length; i++) {
      const ch: string = preedit.charAt(i);
      const keyIndex: number = T9_KEYS.indexOf(ch);
      display += keyIndex >= 0 ? T9_DIGITS[keyIndex] : ch;
    }
    return display;
  }

  // 候选上方预览
  previewText(): string {
    return this.t9Composition(this.spelling);
  }

  pinyinList(): string[] {
    return this.codeList;
  }

  pinyinCode(): string {
    return this.code;
  }

  // 刷新后同步左栏拼音；英文模式下九键实例不会使用，仍然清空避免残留
  protected afterRefresh(preedit: string): void {
    // 预览要按原始编码串分段，composition 已经被换成数字
    this.preedit = preedit;
    // 引擎按分页只回当页候选，预览固定取首页首候选的注释，翻页不改拼音显示
    if (this.pageNo === 0) {
      this.spelling = this.firstSpelling();
    }
    if (this.englishMode) {
      this.clearCode();
      return;
    }
    this.syncCode(preedit);
  }

  private firstSpelling(): string {
    for (const comment of this.candidateComments) {
      // yuyan_translator 的候选注释是 "yuyan:<编码>"，不是拼音，跳过它取下一个
      if (!comment.startsWith('yuyan:')) {
        return comment;
      }
    }
    return '';
  }

  // 有编码时左栏是拼音，按行号选音节；没有编码时是标点，直接上屏
  onLeftItem(index: number): void {
    if (this.code.length > 0) {
      this.selectPinyinAt(index);
      return;
    }
    const punct: string | undefined = T9_PUNCTUATIONS[index];
    if (punct !== undefined) {
      this.insertRaw(punct);
    }
  }

  // 九键数字格：0 号是分词键，其余按分组送字母
  onGrid(index: number): void {
    if (index === 0) {
      this.sendSeparator();
    } else {
      this.sendT9Key(index - 1);
    }
  }

  private sendSeparator(): void {
    try {
      RimeEngine.processKey(KEY_CODE_APOSTROPHE, 0);
      this.commit();
      this.refresh();
    } catch (error) {
      hilog.error(DOMAIN, TAG, 'send separator failed: %{public}s', `${error}`);
    }
  }

  private sendT9Key(index: number): void {
    try {
      const handled: boolean = RimeEngine.processKey(T9_KEYS[index].charCodeAt(0), 0);
      if (handled) {
        this.commit();
      } else {
        this.output(T9_DIGITS[index]);
      }
      this.refresh();
    } catch (error) {
      hilog.error(DOMAIN, TAG, 'sendT9Key failed: %{public}s', `${error}`);
    }
  }

  // 点选拼音只传行号，替换音节、补分词符都由引擎完成
  private selectPinyinAt(index: number): void {
    if (index < 0 || index >= this.codeList.length) {
      return;
    }
    try {
      if (RimeEngine.selectPinyin(index)) {
        this.commit();
      }
      this.refresh();
    } catch (error) {
      hilog.error(DOMAIN, TAG, 'select pinyin failed: %{public}s', `${error}`);
    }
  }

  private syncCode(preedit: string): void {
    let start: number = -1;
    for (let i = 0; i < preedit.length; i++) {
      if (T9_KEYS.indexOf(preedit.charAt(i)) >= 0) {
        start = i;
        break;
      }
    }
    if (start < 0) {
      this.clearCode();
      return;
    }
    // 预编辑区里的大写编码串
    let letters: string = '';
    for (let i = start; i < preedit.length; i++) {
      const ch: string = preedit.charAt(i);
      if (T9_KEYS.indexOf(ch) >= 0 || ch === '\'') {
        letters += ch;
      } else {
        break;
      }
    }
    this.code = letters.replace(/'/g, '');
    // 候选拼音在引擎内筛选
    this.codeList = RimeEngine.pinyins();
  }

  private clearCode(): void {
    this.code = '';
    this.codeList = [];
  }

  // 编码串形如 ADG'JM，按注释拼音逐段替换，每段只保留到实际按键数；
  private t9Composition(comment: string): string {
    // 没有注释，或注释是字典补全的 "~<剩余编码>"，显示按键本身
    if (comment.length === 0 || comment.startsWith('~')) {
      return this.composition;
    }
    // 已经上屏的中文不是按键编码，挪到最前面不参与分段
    let converted: string = '';
    let codes: string = '';
    for (let i = 0; i < this.preedit.length; i++) {
      const ch: string = this.preedit.charAt(i);
      if (ch.charCodeAt(0) <= 0xFF) {
        codes += ch;
      } else {
        converted += ch;
      }
    }
    const codeParts: string[] = codes.split('\'');
    const pinyins: string[] = comment.split('\'').filter((s: string) => s.length > 0);
    // 段数对不上说明注释和编码串不是同一套切分，退回显示按键串
    if (pinyins.length !== codeParts.length) {
      return this.composition;
    }
    let result: string = converted;
    for (let i = 0; i < pinyins.length; i++) {
      const length: number = Math.min(pinyins[i].length, codeParts[i].length);
      result += pinyins[i].substring(0, length) + '\'';
    }
    // 编码串本身没有结尾分词符时，逐段补齐多出来的那个 ' 不显示
    if (!this.preedit.endsWith('\'') && result.endsWith('\'')) {
      result = result.substring(0, result.length - 1);
    }
    return result;
  }
}
