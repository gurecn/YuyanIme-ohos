import { GridKeyboard } from './GridKeyboard';
import { LayoutMode } from './KeyboardTypes';

// 乱序17：double_pinyin_ls17 方案。拼写码是大写末码，schema 只匹配大写输入，
// 小写会被当成单字简拼，所以键面命令在 KeyMaps 里就写成大写
export class Lx17Keyboard extends GridKeyboard {
  constructor() {
    super(LayoutMode.LX17);
  }

  protected chineseSchemaId(): string {
    return 'double_pinyin_ls17';
  }
}
