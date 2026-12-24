import { ShortcutItem, Shortcuts } from '../core/Shortcuts';
import { TextSink } from './BaseKeyboard';

export const EDITOR_FIELD_CONTENT: number = 0;
export const EDITOR_FIELD_CODE: number = 1;
// 编码长度上限
const EDITOR_CODE_MAX_LENGTH: number = 30;

// 键盘内编辑时把上屏接到草稿：文字只进当前字段，不会漏到目标应用
export class DraftSink implements TextSink {
  private append: (text: string) => void;
  private remove: (count: number) => void;

  constructor(append: (text: string) => void, remove: (count: number) => void) {
    this.append = append;
    this.remove = remove;
  }

  insert(text: string): void {
    this.append(text);
  }

  deleteBackward(count: number): void {
    this.remove(count);
  }
}

export enum EditorEditResult {
  NONE = 0,
  CHANGED = 1,
  FULL = 2
}

export enum EditorSaveResult {
  EMPTY = 0,
  INVALID = 1,
  ADDED = 2,
  UPDATED = 3
}

// 常用语编辑器的文本模型：编码/内容/光标/当前字段与保存规则。
// 页面只负责把这里的状态镜像到 @State，并处理英文态切换、光标滚动与提示文案
export class ShortcutEditor {
  origin: string = '';
  codes: string = '';
  content: string = '';
  cursor: number = 0;
  field: number = EDITOR_FIELD_CONTENT;
  // 用户手动改过编码后，内容变化不再覆盖编码
  private codeEdited: boolean = false;

  begin(item?: ShortcutItem): void {
    this.origin = item === undefined ? '' : item.content;
    this.codeEdited = item !== undefined;
    this.codes = item === undefined ? '' : Shortcuts.displayCode(item.codes);
    this.content = item === undefined ? '' : item.content;
    // 新建或编辑都在末尾起光标
    this.cursor = this.content.length;
    this.field = EDITOR_FIELD_CONTENT;
  }

  reset(): void {
    this.origin = '';
    this.codes = '';
    this.content = '';
    this.cursor = 0;
    this.field = EDITOR_FIELD_CONTENT;
    this.codeEdited = false;
  }

  setField(field: number): boolean {
    if (this.field === field) {
      return false;
    }
    this.field = field;
    return true;
  }

  // 返回结果用于页面判断是否需要弹提示、刷新光标位置
  insert(text: string): EditorEditResult {
    if (this.field === EDITOR_FIELD_CODE) {
      const filtered: string = text.replace(/[^a-zA-Z0-9]/g, '');
      if (filtered.length === 0) {
        return EditorEditResult.NONE;
      }
      this.codes = (this.codes + filtered).substring(0, EDITOR_CODE_MAX_LENGTH);
      this.codeEdited = true;
      return EditorEditResult.CHANGED;
    }
    const remain: number = Shortcuts.MAX_LENGTH - this.content.length;
    if (remain <= 0) {
      return EditorEditResult.FULL;
    }
    // 在光标处插入，余量不足时截断，再把光标推进到插入内容之后
    const insert: string = text.substring(0, remain);
    const cursor: number = this.cursorClamped();
    this.content = this.content.substring(0, cursor) + insert + this.content.substring(cursor);
    this.cursor = cursor + insert.length;
    this.refreshCodeIfNeeded();
    return EditorEditResult.CHANGED;
  }

  delete(count: number): boolean {
    if (this.field === EDITOR_FIELD_CODE) {
      if (count <= 0 || this.codes.length === 0) {
        return false;
      }
      this.codes = this.codes.substring(0, Math.max(0, this.codes.length - count));
      this.codeEdited = true;
      return true;
    }
    if (count <= 0 || this.content.length === 0 || this.cursor === 0) {
      return false;
    }
    // 按合成字符边界回退，避免把 emoji 等拆成半个
    const cursor: number = this.cursorClamped();
    const start: number = this.nthBoundaryBefore(this.boundaries(this.content), cursor, count);
    this.content = this.content.substring(0, start) + this.content.substring(cursor);
    this.cursor = start;
    this.refreshCodeIfNeeded();
    return true;
  }

  canSave(): boolean {
    return this.content.trim().length > 0 && this.codes.trim().length > 0;
  }

  // 编码框窄且只在末尾追加，超长时省略头部、露出最近输入的尾部（对齐 iOS 的截头显示）
  codePreview(): string {
    const code: string = this.codes;
    return code.length <= 7 ? code : `…${code.substring(code.length - 5)}`;
  }

  save(): EditorSaveResult {
    if (!this.canSave()) {
      return EditorSaveResult.EMPTY;
    }
    const content: string = this.content.trim();
    const codes: string = this.codes.trim();
    const isEdit: boolean = this.origin.length > 0;
    const saved: boolean = isEdit
      ? Shortcuts.update(this.origin, content, codes)
      : Shortcuts.add(content, codes);
    if (!saved) {
      return EditorSaveResult.INVALID;
    }
    return isEdit ? EditorSaveResult.UPDATED : EditorSaveResult.ADDED;
  }

  showsCaret(): boolean {
    return this.field === EDITOR_FIELD_CONTENT && this.content.length > 0;
  }

  prefix(): string {
    return this.content.substring(0, this.cursorClamped());
  }

  suffix(): string {
    return this.content.substring(this.cursorClamped());
  }

  cursorClamped(): number {
    return Math.min(this.cursor, this.content.length);
  }

  // 每个合成字符结尾处的 UTF-16 下标，0 在首位
  boundaries(text: string): number[] {
    const boundaries: number[] = [0];
    let index: number = 0;
    for (const ch of text) {
      index += ch.length;
      boundaries.push(index);
    }
    return boundaries;
  }

  // 用户没手动改过编码时，内容变化后用引擎派生的默认码做预览
  private refreshCodeIfNeeded(): void {
    if (this.codeEdited) {
      return;
    }
    this.codes = Shortcuts.deriveCode(this.content);
  }

  private nthBoundaryBefore(boundaries: number[], cursor: number, count: number): number {
    let start: number = cursor;
    for (let i = 0; i < count && start > 0; i++) {
      let prev: number = 0;
      for (const boundary of boundaries) {
        if (boundary >= start) {
          break;
        }
        prev = boundary;
      }
      start = prev;
    }
    return start;
  }
}
