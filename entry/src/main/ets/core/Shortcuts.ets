import { common } from '@kit.AbilityKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import yuyanrime from 'libyuyanrime.so';
import { Settings } from './Settings';
import { SecurityState } from './SecurityState';

const DOMAIN: number = 0x3200;
const TAG: string = 'YYIRime';
const LEGACY_FILE_NAME: string = 'yuyan_shortcuts.json';
// 引擎里 T9 键位的代表字母（2~9 键各取首字母），编码只由这几个字母组成时它是九键写法
const T9_KEY_LETTERS: string = 'adgjmptw';

export interface ShortcutItem {
  content: string;
  codes: string[];
  keep: boolean;
  updatedAt: number;
}

interface LegacyRecord {
  content?: string;
}

// 常用语统一走引擎的 PhraseStore（user_data_dir/yuyan_phrases.txt）：
// 默认语、九键/双拼编码补齐与排序都由引擎负责，键盘只负责展示和编辑
export class Shortcuts {
  static readonly MAX_LENGTH: number = 300;
  private static prepared: boolean = false;

  // 常用语只在键盘进程里使用，调用时引擎已就绪，这里只做一次旧数据迁移；
  // 非完整体验模式不展示也不写入，迁移推迟到首次授权后执行
  static init(context: common.Context): void {
    if (Shortcuts.prepared || !SecurityState.isFull()) {
      return;
    }
    Shortcuts.prepared = true;
    Shortcuts.migrateLegacy(context);
  }

  // 引擎已按 置顶优先、更新时间倒序 输出
  static list(): ShortcutItem[] {
    if (!SecurityState.isFull()) {
      return [];
    }
    try {
      return Shortcuts.parse(yuyanrime.getYuyanPhrases());
    } catch (error) {
      hilog.error(DOMAIN, TAG, 'list phrases failed: %{public}s', `${error}`);
      return [];
    }
  }

  static add(content: string, codes: string): boolean {
    if (!SecurityState.isFull()) {
      return false;
    }
    const entry: ShortcutItem | undefined = Shortcuts.make(content, codes);
    if (entry === undefined) {
      return false;
    }
    const items: ShortcutItem[] = Shortcuts.list();
    const existing: number = Shortcuts.indexOf(items, entry.content);
    const keep: boolean = existing >= 0 ? items[existing].keep : false;
    return Shortcuts.nativeAdd(entry.content, entry.codes, keep);
  }

  // 引擎按内容寻址条目，改内容等于删旧加新；先加成功再删旧，避免失败时丢数据
  static update(origin: string, content: string, codes: string): boolean {
    if (!SecurityState.isFull()) {
      return false;
    }
    const entry: ShortcutItem | undefined = Shortcuts.make(content, codes);
    if (entry === undefined) {
      return false;
    }
    const items: ShortcutItem[] = Shortcuts.list();
    const index: number = Shortcuts.indexOf(items, origin);
    const keep: boolean = index >= 0 ? items[index].keep : false;
    if (!Shortcuts.nativeAdd(entry.content, entry.codes, keep)) {
      return false;
    }
    if (entry.content !== origin) {
      Shortcuts.nativeRemove(origin);
    }
    return true;
  }

  static remove(content: string): boolean {
    if (!SecurityState.isFull()) {
      return false;
    }
    return Shortcuts.nativeRemove(content);
  }

  static deriveCode(content: string): string {
    const text: string = content.trim();
    if (text.length === 0) {
      return '';
    }
    try {
      return yuyanrime.deriveYuyanPhraseCode(text);
    } catch (error) {
      hilog.error(DOMAIN, TAG, 'derive phrase code failed: %{public}s', `${error}`);
      return '';
    }
  }

  // 引擎会把拼音编码补出九键与双拼两套写法，编辑与展示只回填拼音那一条；
  // 编码带数字（如 lai1）时没有纯字母那条，退回第一条原样展示
  static displayCode(codes: string[]): string {
    let letters: string = '';
    for (const code of codes) {
      if (!Shortcuts.isLetters(code)) {
        continue;
      }
      if (letters.length === 0) {
        letters = code;
      }
      for (const letter of code) {
        if (T9_KEY_LETTERS.indexOf(letter) < 0) {
          return code;
        }
      }
    }
    if (letters.length > 0) {
      return letters;
    }
    return codes.length > 0 ? codes[0] : '';
  }

  private static nativeAdd(content: string, codes: string[], keep: boolean): boolean {
    try {
      return yuyanrime.addYuyanPhrase(codes.join(','), content, keep);
    } catch (error) {
      hilog.error(DOMAIN, TAG, 'add phrase failed: %{public}s', `${error}`);
      return false;
    }
  }

  private static nativeRemove(content: string): boolean {
    try {
      return yuyanrime.removeYuyanPhrase(content);
    } catch (error) {
      hilog.error(DOMAIN, TAG, 'remove phrase failed: %{public}s', `${error}`);
      return false;
    }
  }

  private static make(content: string, codes: string): ShortcutItem | undefined {
    const text: string = content.trim();
    const list: string[] = Shortcuts.parseCodes(codes);
    if (text.length === 0 || list.length === 0) {
      return undefined;
    }
    return { content: text, codes: list, keep: false, updatedAt: Date.now() };
  }

  // 编码栏允许用逗号或空格分隔多套编码
  private static parseCodes(raw: string): string[] {
    const codes: string[] = [];
    let current: string = '';
    const push = (): void => {
      if (current.length > 0 && codes.indexOf(current) < 0 && Shortcuts.isKeyCode(current)) {
        codes.push(current);
      }
      current = '';
    };
    for (const ch of raw.toLowerCase()) {
      if (ch === ',' || ch === ' ' || ch === '\t' || ch === '\n' || ch === '，') {
        push();
      } else {
        current += ch;
      }
    }
    push();
    return codes;
  }

  // 编码要能靠键盘敲出来，只留字母与数字
  private static isKeyCode(code: string): boolean {
    for (const ch of code) {
      const charCode: number = ch.charCodeAt(0);
      const isKeyCode: boolean = (charCode >= 97 && charCode <= 122) || (charCode >= 48 && charCode <= 57);
      if (!isKeyCode) {
        return false;
      }
    }
    return code.length > 0;
  }

  private static isLetters(code: string): boolean {
    for (const ch of code) {
      const charCode: number = ch.charCodeAt(0);
      if (charCode < 97 || charCode > 122) {
        return false;
      }
    }
    return code.length > 0;
  }

  private static indexOf(items: ShortcutItem[], content: string): number {
    for (let i = 0; i < items.length; i++) {
      if (items[i].content === content) {
        return i;
      }
    }
    return -1;
  }

  private static parse(text: string): ShortcutItem[] {
    const items: ShortcutItem[] = [];
    for (const line of text.split('\n')) {
      if (line.length === 0 || line.charAt(0) === '#') {
        continue;
      }
      const fields: string[] = line.split('\t');
      if (fields.length < 4) {
        continue;
      }
      const codes: string[] = fields[0].split(',').filter((code: string) => code.length > 0);
      const content: string = Shortcuts.unescape(fields[3]);
      if (codes.length === 0 || content.length === 0) {
        continue;
      }
      const updatedAt: number = Number.parseInt(fields[2].trim(), 10);
      items.push({
        content: content,
        codes: codes,
        keep: fields[1].trim() === '1',
        updatedAt: Number.isNaN(updatedAt) ? 0 : updatedAt
      });
    }
    return items;
  }

  private static unescape(value: string): string {
    let text: string = '';
    for (let i = 0; i < value.length; i++) {
      const ch: string = value.charAt(i);
      if (ch !== '\\' || i + 1 >= value.length) {
        text += ch;
        continue;
      }
      const next: string = value.charAt(++i);
      if (next === 't') {
        text += '\t';
      } else if (next === 'n') {
        text += '\n';
      } else if (next === 'r') {
        text += '\r';
      } else {
        text += next === '\\' ? '\\' : `\\${next}`;
      }
    }
    return text;
  }

  // 旧版常用语存在 JSON 里且没有编码：按内容首部的字母数字补一个可改的编码，
  // 剩下的用序号兜底；写入统一走引擎，存在失败时保留 JSON 以便下次重试
  private static migrateLegacy(context: common.Context): void {
    for (const dir of Settings.resolveDirs(context)) {
      const path: string = `${dir}/${LEGACY_FILE_NAME}`;
      try {
        if (!fs.accessSync(path)) {
          continue;
        }
        const records: LegacyRecord[] = JSON.parse(fs.readTextSync(path)) as LegacyRecord[];
        const items: ShortcutItem[] = Shortcuts.list();
        let added: number = 0;
        let failed: boolean = false;
        for (let i = 0; i < records.length; i++) {
          const record: LegacyRecord | undefined = records[i];
          const raw: string | undefined = record === undefined ? undefined : record.content;
          const content: string = typeof raw === 'string' ? raw.trim() : '';
          if (content.length === 0 || Shortcuts.indexOf(items, content) >= 0) {
            continue;
          }
          const code: string = Shortcuts.legacyCode(content, i + 1);
          if (Shortcuts.nativeAdd(content, [code], false)) {
            items.push({ content: content, codes: [code], keep: false, updatedAt: Date.now() - i });
            added++;
          } else {
            failed = true;
          }
        }
        hilog.info(DOMAIN, TAG, 'legacy phrases imported: %{public}d', added);
        if (!failed) {
          // 改名而不是删除，避免下次启动把已删掉的常用语又导回来
          fs.renameSync(path, `${path}.imported`);
        }
      } catch (error) {
        hilog.error(DOMAIN, TAG, 'migrate legacy phrases failed: %{public}s', `${error}`);
      }
    }
  }

  private static legacyCode(content: string, ordinal: number): string {
    let code: string = '';
    for (const ch of content.toLowerCase()) {
      const charCode: number = ch.charCodeAt(0);
      const isAlnum: boolean = (charCode >= 97 && charCode <= 122) || (charCode >= 48 && charCode <= 57);
      if (!isAlnum) {
        break;
      }
      code += ch;
      if (code.length >= 4) {
        break;
      }
    }
    return code.length >= 2 ? code : `cy${ordinal}`;
  }
}
