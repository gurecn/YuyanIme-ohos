import { hilog } from '@kit.PerformanceAnalysisKit';
import { RimeEngine } from '../core/RimeEngine';
import { BaseKeyboard } from './BaseKeyboard';
import { T9_PUNCTUATIONS } from './KeyMaps';
import { LayoutMode } from './KeyboardTypes';

const DOMAIN: number = 0x3200;
const TAG: string = 'YYIRime';

// 笔画与乱序17 共用九键族的左列（编码中是引擎拼音，空闲时是标点），
// 预编辑又直接就是引擎输入串，不像九键要把字母换成数字
export abstract class GridKeyboard extends BaseKeyboard {
  private codeList: string[] = [];
  private code: string = '';

  constructor(layout: LayoutMode) {
    super(layout);
  }

  pinyinList(): string[] {
    return this.codeList;
  }

  pinyinCode(): string {
    return this.code;
  }

  // 左列的候选拼音按当前编码串筛选，英文模式不编码所以直接清空
  protected afterRefresh(preedit: string): void {
    if (this.englishMode) {
      this.clearCode();
      return;
    }
    // 已上屏的中文不是编码，只保留键面送出的 ASCII 部分
    let code: string = '';
    for (let i = 0; i < preedit.length; i++) {
      if (preedit.charCodeAt(i) <= 0xFF) {
        code += preedit.charAt(i);
      }
    }
    this.code = code;
    this.codeList = code.length > 0 ? RimeEngine.pinyins() : [];
  }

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

  private clearCode(): void {
    this.code = '';
    this.codeList = [];
  }
}
