import { BaseKeyboard } from './BaseKeyboard';
import { LayoutMode } from './KeyboardTypes';

// 全键中文：pinyin 方案。英文模式由基类切到 english 方案，
// 布局仍是全键，所以这里只声明中文方案
export class QwertyKeyboard extends BaseKeyboard {
  constructor() {
    super(LayoutMode.QWERTY);
  }

  protected chineseSchemaId(): string {
    return 'pinyin';
  }
}
