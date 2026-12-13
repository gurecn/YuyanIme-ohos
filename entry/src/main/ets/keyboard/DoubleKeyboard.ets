import { Settings } from '../core/Settings';
import { BaseKeyboard } from './BaseKeyboard';
import { DOUBLE_MNEMONICS, QWERTY_KEYS } from './KeyMaps';
import { LayoutMode } from './KeyboardTypes';

// 双拼中文：全键键面 + double_pinyin_<方案>，键面下方标出该方案的韵母
export class DoubleKeyboard extends BaseKeyboard {
  constructor() {
    super(LayoutMode.DOUBLE);
  }

  protected chineseSchemaId(): string {
    return Settings.doublePinyinSchemaId(Settings.getDoublePinyinSchema());
  }

  // 按 QWERTY_KEYS 顺序给出韵母提示；关闭开关或英文模式返回空数组，键面只留数字副符号
  mnemonics(): string[] {
    if (this.englishMode || !Settings.getDoublePinyinMnemonic()) {
      return [];
    }
    const table: Map<string, string> | undefined = DOUBLE_MNEMONICS.get(Settings.getDoublePinyinSchema());
    if (table === undefined) {
      return [];
    }
    return QWERTY_KEYS.map((key: string): string => {
      const value: string | undefined = table.get(key.toUpperCase());
      return value === undefined ? '' : value;
    });
  }
}
