import { common } from '@kit.AbilityKit';
import { fileIo as fs } from '@kit.CoreFileKit';

const KEY_LAYOUT: string = 'layout';
const KEY_DOUBLE_SCHEMA: string = 'double_pinyin_schema_mode';
const KEY_DOUBLE_MNEMONIC: string = 'keyboard_mnemonic_show_enable';
const KEY_TRADITIONAL: string = 'chinese_jian_fan_enable';
const KEY_EXTENDED_CHARSET: string = 'chinese_extended_charset_enable';
const KEY_CHINESE_THINK: string = 'chinese_association_enable';
const KEY_ASSOCIATION_DATE: string = 'chinese_association_date_enable';
const KEY_SPACE_THINK: string = 'space_think_enable';
const KEY_SEARCH_ENGLISH_CELL: string = 'search_english_cell_enable';
const KEY_ABC_SPACE_AUTO: string = 'abc_space_auto_enable';
const KEY_SHOW_EMOJI: string = 'emoji_input_enable';
const KEY_KEY_PRESS_SOUND_ENABLE: string = 'key_press_sound_enable';
const KEY_KEY_PRESS_SOUND_LEVEL: string = 'key_press_sound_level';
const KEY_KEY_PRESS_VIBRATION_ENABLE: string = 'key_press_vibration_enable';
const KEY_KEY_PRESS_VIBRATION_LEVEL: string = 'key_press_vibration_level';
const KEY_KEY_BUBBLE: string = 'keyboard_balloon_show_enable';
const KEY_LONG_PRESS_TIMEOUT: string = 'long_press_timeout';
const KEY_LX17_LEFT_PREFIX: string = 'lx17_with_left_prefix_enable';
const KEY_CANDIDATE_SIZE: string = 'candidate_size';
const KEY_KEYBOARD_HEIGHT: string = 'keyboard_height';
const KEY_KEYBOARD_WIDTH_RATIO: string = 'keyboard_width_ratio';
const KEY_KEYBOARD_OFFSET_RATIO: string = 'keyboard_offset_ratio';
const KEY_ONE_HANDED_ENABLE: string = 'keyboard_one_handed_mod_enable';
const KEY_ONE_HANDED_KEYBOARD_HEIGHT: string = 'keyboard_height_one_handed';
const KEY_ONE_HANDED_WIDTH_RATIO: string = 'keyboard_width_ratio_one_handed';
const KEY_ONE_HANDED_OFFSET_RATIO: string = 'keyboard_offset_ratio_one_handed';
const KEY_SPACE_SWIPE_MOVE_CURSOR: string = 'space_swipe_move_cursor';
const KEY_SWIPE_MOVE_CURSOR_SPEED: string = 'swipe_move_cursor_speed';
const KEY_CLIPBOARD_ENABLE: string = 'clipboard_enable';
const KEY_CLIPBOARD_LIMIT: string = 'clipboard_limit';
const KEY_PRIVACY_AGREED: string = 'privacy_agreed';
const KEY_PRIVACY_DECLINED: string = 'privacy_declined';
const KEY_MENU_ORDER: string = 'keyboard_menu_order';
const KEY_MENU_BAR: string = 'keyboard_menu_bar';

// 应用与输入法扩展的沙箱互相隔离：扩展进程的 filesDir 挂在 +extension-* 目录下，
// 两边各写各的文件。设置文件额外存放在 distributedfiles（bundle 级目录，两个进程挂载到
// 同一物理位置）里实现跨进程同步；常用语、剪贴板等数据仍留在各自沙箱内。
export class Settings {
  static readonly LAYOUT_QWERTY: number = 0;
  static readonly LAYOUT_T9: number = 1;
  static readonly LAYOUT_DOUBLE: number = 2;
  static readonly LAYOUT_LX17: number = 3;
  static readonly LAYOUT_STROKE: number = 4;
  static readonly DEFAULT_PAGE_SIZE: number = 9;
  static readonly SUBTYPE_QWERTY: string = 'yuyan_qwerty';
  static readonly SUBTYPE_T9: string = 'yuyan_t9';
  // 双拼方案 id 与 iOS / Android 同名，rime 方案即 double_pinyin_<id>
  static readonly DOUBLE_SCHEMAS: string[] = ['flypy', 'natural', 'abc', 'mspy', 'sogou', 'ziguang'];
  static readonly DEFAULT_DOUBLE_SCHEMA: string = 'flypy';
  static readonly DEFAULT_DOUBLE_MNEMONIC: boolean = false;
  // 设置页开关 / 滑杆恢复默认时使用，与各 getter 的缺省值保持一致
  static readonly DEFAULT_TRADITIONAL: boolean = false;
  static readonly DEFAULT_EXTENDED_CHARSET: boolean = false;
  static readonly DEFAULT_CHINESE_THINK: boolean = true;
  static readonly DEFAULT_ASSOCIATION_DATE: boolean = true;
  static readonly DEFAULT_SPACE_THINK: boolean = false;
  static readonly DEFAULT_SPELL_MODE: boolean = true;
  static readonly DEFAULT_SPACE_AUTO: boolean = false;
  static readonly DEFAULT_SHOW_EMOJI: boolean = true;
  static readonly DEFAULT_KEY_BUBBLE: boolean = false;
  static readonly DEFAULT_LX17_LEFT_PREFIX: boolean = true;
  static readonly DEFAULT_LONG_PRESS_TIMEOUT: number = 400;
  static readonly LONG_PRESS_TIMEOUT_MIN: number = 100;
  static readonly LONG_PRESS_TIMEOUT_MAX: number = 700;
  static readonly DEFAULT_SPACE_SWIPE_MOVE_CURSOR: boolean = true;
  static readonly DEFAULT_CLIPBOARD_COLLECT: boolean = true;
  // 候选词字号与 Android 一致：小/偏小/标准/偏大/大 对应 18/21/24/30/40
  static readonly CANDIDATE_FONT_SIZES: number[] = [18, 21, 24, 30, 40];
  static readonly DEFAULT_CANDIDATE_FONT_SIZE: number = 24;
  // 键盘调节默认几何：按键区 232vp（总高 300vp）、全宽、居中
  static readonly DEFAULT_KEYBOARD_HEIGHT: number = 232;
  static readonly DEFAULT_KEYBOARD_WIDTH_RATIO: number = 1;
  static readonly DEFAULT_KEYBOARD_OFFSET_RATIO: number = 0;
  // 单手键盘独立几何：默认右手、宽度 80%、高度沿用主键盘默认值
  static readonly DEFAULT_ONE_HANDED_WIDTH_RATIO: number = 0.8;
  static readonly DEFAULT_ONE_HANDED_OFFSET_RATIO: number = 1;
  // 与 PanelMetrics 的按键区上下限、最小宽度比例保持一致，备份导入时用它做范围校验
  static readonly MIN_KEYBOARD_HEIGHT: number = 150;
  static readonly MAX_KEYBOARD_HEIGHT: number = 320;
  static readonly MIN_KEYBOARD_WIDTH_RATIO: number = 0.65;
  static readonly MIN_ONE_HANDED_WIDTH_RATIO: number = 0.5;
  // 按键音效与振动：音效开关独立于 0–100 音量档；振动开关独立于 1–6 档位
  static readonly DEFAULT_KEY_PRESS_SOUND_ENABLE: boolean = true;
  static readonly DEFAULT_KEY_PRESS_SOUND_LEVEL: number = 50;
  static readonly KEY_PRESS_SOUND_LEVEL_MIN: number = 0;
  static readonly KEY_PRESS_SOUND_LEVEL_MAX: number = 100;
  static readonly DEFAULT_KEY_PRESS_VIBRATION_ENABLE: boolean = true;
  static readonly DEFAULT_KEY_PRESS_VIBRATION_LEVEL: number = 1;
  static readonly KEY_PRESS_VIBRATION_LEVEL_MIN: number = 1;
  static readonly KEY_PRESS_VIBRATION_LEVEL_MAX: number = 6;
  static readonly DEFAULT_SWIPE_MOVE_CURSOR_SPEED: number = 10;
  static readonly SWIPE_MOVE_CURSOR_SPEED_MIN: number = 1;
  static readonly SWIPE_MOVE_CURSOR_SPEED_MAX: number = 50;
  static readonly CLIPBOARD_LIMIT_MIN: number = 10;
  static readonly CLIPBOARD_LIMIT_MAX: number = 110;
  static readonly DEFAULT_CLIPBOARD_LIMIT: number = 50;

  private static readonly FILE_NAME: string = 'yuyan_settings.txt';
  private static dirs: string[] = [];
  private static values: Map<string, string> = new Map();
  private static listeners: Array<() => void> = [];

  static resolveDirs(context: common.Context): string[] {
    const ownDir: string = context.filesDir;
    let appDir: string = ownDir;
    try {
      appDir = context.getApplicationContext().filesDir;
    } catch (error) {
      appDir = ownDir;
    }
    const dirs: string[] = [];
    for (const dir of [appDir, ownDir]) {
      if (dirs.indexOf(dir) < 0) {
        dirs.push(dir);
      }
    }
    return dirs;
  }

  // 应用与输入法扩展共享 distributedfiles，优先读写共享副本，再退回各沙箱副本
  static resolveSharedDirs(context: common.Context): string[] {
    const dirs: string[] = [];
    try {
      const sharedDir: string = context.distributedFilesDir;
      if (sharedDir.length > 0) {
        dirs.push(sharedDir);
      }
    } catch (error) {
      // 取不到共享目录时退回各沙箱副本
    }
    for (const dir of Settings.resolveDirs(context)) {
      if (dirs.indexOf(dir) < 0) {
        dirs.push(dir);
      }
    }
    return dirs;
  }

  static init(context: common.Context): void {
    // 每次进入输入会话都重新读盘：输入法进程常驻，应用侧改档后内存缓存不会自动更新
    Settings.dirs = Settings.resolveSharedDirs(context);
    const loaded: Map<string, string> | null = Settings.readLocal();
    Settings.values = loaded === null ? new Map<string, string>() : loaded;
  }

  static addListener(listener: () => void): void {
    if (Settings.listeners.indexOf(listener) < 0) {
      Settings.listeners.push(listener);
    }
  }

  static removeListener(listener: () => void): void {
    const index: number = Settings.listeners.indexOf(listener);
    if (index >= 0) {
      Settings.listeners.splice(index, 1);
    }
  }

  private static notify(): void {
    const current: Array<() => void> = Settings.listeners.slice();
    for (const listener of current) {
      listener();
    }
  }

  private static parse(text: string): Map<string, string> {
    const values: Map<string, string> = new Map();
    for (const line of text.split('\n')) {
      const index: number = line.indexOf('=');
      if (index <= 0) {
        continue;
      }
      values.set(line.substring(0, index).trim(), line.substring(index + 1).trim());
    }
    return values;
  }

  // strict 为 true 时任一已存在副本读取失败即返回 null：写盘前读不到最新内容，宁可不写也不用旧值把别的键冲掉
  private static readLocal(strict: boolean = false): Map<string, string> | null {
    const values: Map<string, string> = new Map();
    // 从低优先级开始合并，前面的目录覆盖后面的，避免旧副本缺少新增键
    for (let i = Settings.dirs.length - 1; i >= 0; i--) {
      const path: string = Settings.pathOf(Settings.dirs[i]);
      try {
        if (!fs.accessSync(path)) {
          continue;
        }
        const text: string = fs.readTextSync(path);
        const parsed: Map<string, string> = Settings.parse(text);
        for (const key of parsed.keys()) {
          const value: string | undefined = parsed.get(key);
          if (value !== undefined) {
            values.set(key, value);
          }
        }
      } catch (error) {
        if (strict) {
          return null;
        }
        // 尝试下一个目录
      }
    }
    return values;
  }

  // 应用与输入法是两个进程、各持一份内存快照。写盘只叠加本次改动的键：
  // 若用整份内存快照覆盖，会把另一进程期间改过的键（如在键盘里切到九键后的布局）写回旧值
  private static writeKeys(updates: Map<string, string>): void {
    const disk: Map<string, string> | null = Settings.readLocal(true);
    if (disk === null) {
      return;
    }
    let merged: Map<string, string> = disk;
    if (merged.size === 0 && Settings.values.size > 0) {
      // 磁盘副本为空（首次写入或另一进程正覆盖写）时用本进程快照建底，避免只剩本次改动键
      merged = new Map<string, string>(Settings.values);
    }
    for (const key of updates.keys()) {
      const value: string | undefined = updates.get(key);
      if (value !== undefined) {
        merged.set(key, value);
      }
    }
    Settings.values = merged;
    let text: string = '';
    for (const key of merged.keys()) {
      text += `${key}=${merged.get(key)}\n`;
    }
    for (const dir of Settings.dirs) {
      try {
        const path: string = Settings.pathOf(dir);
        const file = fs.openSync(path, fs.OpenMode.CREATE | fs.OpenMode.READ_WRITE | fs.OpenMode.TRUNC);
        try {
          fs.writeSync(file.fd, text);
        } finally {
          fs.closeSync(file);
        }
      } catch (error) {
        // 单个目录写入失败不影响其他副本
      }
    }
  }

  private static pathOf(dir: string): string {
    return `${dir}/${Settings.FILE_NAME}`;
  }

  private static setValue(key: string, value: string): void {
    const changed: boolean = Settings.values.get(key) !== value;
    Settings.values.set(key, value);
    const updates: Map<string, string> = new Map<string, string>();
    updates.set(key, value);
    Settings.writeKeys(updates);
    if (changed) {
      Settings.notify();
    }
  }

  // 菜单定制在拖拽/增删时频繁写盘，直接落盘不通知监听者：通知会触发整页 loadSettings 重载，
  // 界面状态由 Keyboard 页自己的 @State 即时刷新
  private static setValueSilent(key: string, value: string): void {
    Settings.values.set(key, value);
    const updates: Map<string, string> = new Map<string, string>();
    updates.set(key, value);
    Settings.writeKeys(updates);
  }

  // 菜单定制：逗号分隔的菜单项 ID 串，缺失键（undefined）与空串语义不同，由 MenuConfig 区分
  static getMenuOrderRaw(): string | undefined {
    return Settings.values.get(KEY_MENU_ORDER);
  }

  static setMenuOrderRaw(raw: string): void {
    Settings.setValueSilent(KEY_MENU_ORDER, raw);
  }

  static getMenuBarRaw(): string | undefined {
    return Settings.values.get(KEY_MENU_BAR);
  }

  static setMenuBarRaw(raw: string): void {
    Settings.setValueSilent(KEY_MENU_BAR, raw);
  }

  private static getNumber(key: string, fallback: number): number {
    const raw: string | undefined = Settings.values.get(key);
    if (raw === undefined) {
      return fallback;
    }
    const parsed: number = Number.parseInt(raw, 10);
    return Number.isNaN(parsed) ? fallback : parsed;
  }

  private static getFloat(key: string, fallback: number): number {
    const raw: string | undefined = Settings.values.get(key);
    if (raw === undefined) {
      return fallback;
    }
    const parsed: number = Number.parseFloat(raw);
    return Number.isNaN(parsed) ? fallback : parsed;
  }

  private static getFlag(key: string): boolean {
    return Settings.values.get(key) === '1';
  }

  private static getFlagOr(key: string, fallback: boolean): boolean {
    const raw: string | undefined = Settings.values.get(key);
    return raw === undefined ? fallback : raw === '1';
  }

  // 系统子类型只有全键 / 九键两档：双拼走全键面，乱序17 与笔画走九键面
  static isGridFamily(layout: number): boolean {
    return layout === Settings.LAYOUT_T9 || layout === Settings.LAYOUT_LX17
      || layout === Settings.LAYOUT_STROKE;
  }

  // 系统切子类型时保留同族的细分布局：从语燕九键切回语燕全键不该把双拼抹成全拼
  static layoutOfSubtype(code: string): number {
    if (code !== Settings.SUBTYPE_T9 && code !== Settings.SUBTYPE_QWERTY) {
      return -1;
    }
    const wantGrid: boolean = code === Settings.SUBTYPE_T9;
    const current: number = Settings.getLayout();
    if (Settings.isGridFamily(current) === wantGrid) {
      return current;
    }
    return wantGrid ? Settings.LAYOUT_T9 : Settings.LAYOUT_QWERTY;
  }

  static subtypeOfLayout(layout: number): string {
    return Settings.isGridFamily(layout) ? Settings.SUBTYPE_T9 : Settings.SUBTYPE_QWERTY;
  }

  static getLayout(): number {
    return Settings.getNumber(KEY_LAYOUT, Settings.LAYOUT_T9);
  }

  static setLayout(layout: number): void {
    Settings.setValue(KEY_LAYOUT, `${layout}`);
  }

  // 双拼方案：未知值（历史版本或手改文件）回落到小鹤
  static getDoublePinyinSchema(): string {
    const raw: string | undefined = Settings.values.get(KEY_DOUBLE_SCHEMA);
    return raw !== undefined && Settings.DOUBLE_SCHEMAS.indexOf(raw) >= 0 ? raw : Settings.DEFAULT_DOUBLE_SCHEMA;
  }

  static setDoublePinyinSchema(schema: string): void {
    Settings.setValue(KEY_DOUBLE_SCHEMA, schema);
  }

  static doublePinyinSchemaId(schema: string): string {
    return `double_pinyin_${schema}`;
  }

  static doublePinyinDisplayName(schema: string): string {
    if (schema === 'natural') {
      return '自然码';
    }
    if (schema === 'abc') {
      return '智能ABC';
    }
    if (schema === 'mspy') {
      return '微软双拼';
    }
    if (schema === 'sogou') {
      return '搜狗双拼';
    }
    if (schema === 'ziguang') {
      return '紫光双拼';
    }
    return '小鹤双拼';
  }

  // 双拼键面的韵母提示，默认关闭
  static getDoublePinyinMnemonic(): boolean {
    return Settings.getFlagOr(KEY_DOUBLE_MNEMONIC, false);
  }

  static setDoublePinyinMnemonic(enabled: boolean): void {
    Settings.setValue(KEY_DOUBLE_MNEMONIC, enabled ? '1' : '0');
  }

  // 候选词数量固定为 9，不再作为可调设置暴露
  static getPageSize(): number {
    return Settings.DEFAULT_PAGE_SIZE;
  }

  static getTraditional(): boolean {
    return Settings.getFlag(KEY_TRADITIONAL);
  }

  static setTraditional(traditional: boolean): void {
    Settings.setValue(KEY_TRADITIONAL, traditional ? '1' : '0');
  }

  // 生僻字（扩展区汉字）：开启后引擎不过滤扩展区字符，默认关闭；
  static getExtendedCharset(): boolean {
    return Settings.getFlagOr(KEY_EXTENDED_CHARSET, Settings.DEFAULT_EXTENDED_CHARSET);
  }

  static setExtendedCharset(enabled: boolean): void {
    Settings.setValue(KEY_EXTENDED_CHARSET, enabled ? '1' : '0');
  }

  // 输入设置：默认值（联想、Emoji、英文拼写模式默认开启，空格联想、英文自动追加空格默认关闭）
  static getChineseThink(): boolean {
    return Settings.getFlagOr(KEY_CHINESE_THINK, true);
  }

  static setChineseThink(enabled: boolean): void {
    Settings.setValue(KEY_CHINESE_THINK, enabled ? '1' : '0');
  }

  // 中文联想候选追加当前时间与日期快捷码，对应引擎选项 yuyan_date，默认开启
  static getAssociationDate(): boolean {
    return Settings.getFlagOr(KEY_ASSOCIATION_DATE, Settings.DEFAULT_ASSOCIATION_DATE);
  }

  static setAssociationDate(enabled: boolean): void {
    Settings.setValue(KEY_ASSOCIATION_DATE, enabled ? '1' : '0');
  }

  static getSpaceThink(): boolean {
    return Settings.getFlagOr(KEY_SPACE_THINK, false);
  }

  static setSpaceThink(enabled: boolean): void {
    Settings.setValue(KEY_SPACE_THINK, enabled ? '1' : '0');
  }

  // 英文拼写模式：开启时字母进入引擎组词补全，关闭时为直输模式；与 Android search_english_cell_enable 对齐
  static getSpellMode(): boolean {
    return Settings.getFlagOr(KEY_SEARCH_ENGLISH_CELL, Settings.DEFAULT_SPELL_MODE);
  }

  static setSpellMode(enabled: boolean): void {
    Settings.setValue(KEY_SEARCH_ENGLISH_CELL, enabled ? '1' : '0');
  }

  // 英文单词自动追加空格：英文候选上屏后追加一个空格，依赖拼写模式
  static getAbcSpaceAuto(): boolean {
    return Settings.getFlagOr(KEY_ABC_SPACE_AUTO, Settings.DEFAULT_SPACE_AUTO);
  }

  static setAbcSpaceAuto(enabled: boolean): void {
    Settings.setValue(KEY_ABC_SPACE_AUTO, enabled ? '1' : '0');
  }

  static getShowEmoji(): boolean {
    return Settings.getFlagOr(KEY_SHOW_EMOJI, true);
  }

  static setShowEmoji(enabled: boolean): void {
    Settings.setValue(KEY_SHOW_EMOJI, enabled ? '1' : '0');
  }

  // 记录剪贴板历史默认开启，实际采集仍受隐私同意与系统权限门禁约束
  static getClipboardCollect(): boolean {
    return Settings.getFlagOr(KEY_CLIPBOARD_ENABLE, true);
  }

  static setClipboardCollect(enabled: boolean): void {
    Settings.setValue(KEY_CLIPBOARD_ENABLE, enabled ? '1' : '0');
  }

  // 隐私政策同意状态存共享目录：应用与输入法扩展都要在读剪贴板前检查
  static isPrivacyAgreed(): boolean {
    return Settings.getFlag(KEY_PRIVACY_AGREED);
  }

  static setPrivacyAgreed(agreed: boolean): void {
    Settings.setValue(KEY_PRIVACY_AGREED, agreed ? '1' : '0');
  }

  // 「暂不同意」是有效选择：允许进入应用与使用输入法，但共享目录仍按未同意处理，剪贴板门禁全部关闭
  static isPrivacyDeclined(): boolean {
    return Settings.getFlag(KEY_PRIVACY_DECLINED);
  }

  static setPrivacyDeclined(declined: boolean): void {
    Settings.setValue(KEY_PRIVACY_DECLINED, declined ? '1' : '0');
  }

  static getClipboardLimit(): number {
    const limit: number = Settings.getNumber(KEY_CLIPBOARD_LIMIT, Settings.DEFAULT_CLIPBOARD_LIMIT);
    return Math.max(Settings.CLIPBOARD_LIMIT_MIN, Math.min(Settings.CLIPBOARD_LIMIT_MAX, limit));
  }

  static setClipboardLimit(limit: number): void {
    const clamped: number = Math.max(Settings.CLIPBOARD_LIMIT_MIN,
      Math.min(Settings.CLIPBOARD_LIMIT_MAX, Math.round(limit)));
    Settings.setValue(KEY_CLIPBOARD_LIMIT, `${clamped}`);
  }

  // 键盘设置：按键音效、按键振动、按键气泡、候选词字号
  static getKeyPressSoundEnable(): boolean {
    return Settings.getFlagOr(KEY_KEY_PRESS_SOUND_ENABLE, Settings.DEFAULT_KEY_PRESS_SOUND_ENABLE);
  }

  static setKeyPressSoundEnable(enabled: boolean): void {
    Settings.setValue(KEY_KEY_PRESS_SOUND_ENABLE, enabled ? '1' : '0');
  }

  static getKeyPressSoundLevel(): number {
    const level: number = Settings.getNumber(KEY_KEY_PRESS_SOUND_LEVEL,
      Settings.DEFAULT_KEY_PRESS_SOUND_LEVEL);
    return Math.max(Settings.KEY_PRESS_SOUND_LEVEL_MIN,
      Math.min(Settings.KEY_PRESS_SOUND_LEVEL_MAX, level));
  }

  static setKeyPressSoundLevel(level: number): void {
    const clamped: number = Math.max(Settings.KEY_PRESS_SOUND_LEVEL_MIN,
      Math.min(Settings.KEY_PRESS_SOUND_LEVEL_MAX, Math.round(level)));
    Settings.setValue(KEY_KEY_PRESS_SOUND_LEVEL, `${clamped}`);
  }

  static getKeyPressVibrationEnable(): boolean {
    return Settings.getFlagOr(KEY_KEY_PRESS_VIBRATION_ENABLE,
      Settings.DEFAULT_KEY_PRESS_VIBRATION_ENABLE);
  }

  static setKeyPressVibrationEnable(enabled: boolean): void {
    Settings.setValue(KEY_KEY_PRESS_VIBRATION_ENABLE, enabled ? '1' : '0');
  }

  static getKeyPressVibrationLevel(): number {
    const level: number = Settings.getNumber(KEY_KEY_PRESS_VIBRATION_LEVEL,
      Settings.DEFAULT_KEY_PRESS_VIBRATION_LEVEL);
    return Math.max(Settings.KEY_PRESS_VIBRATION_LEVEL_MIN,
      Math.min(Settings.KEY_PRESS_VIBRATION_LEVEL_MAX, level));
  }

  static setKeyPressVibrationLevel(level: number): void {
    const clamped: number = Math.max(Settings.KEY_PRESS_VIBRATION_LEVEL_MIN,
      Math.min(Settings.KEY_PRESS_VIBRATION_LEVEL_MAX, Math.round(level)));
    Settings.setValue(KEY_KEY_PRESS_VIBRATION_LEVEL, `${clamped}`);
  }

  // 按下按键时是否在键帽上方显示放大气泡，默认关闭
  static getKeyBubble(): boolean {
    return Settings.getFlagOr(KEY_KEY_BUBBLE, false);
  }

  static setKeyBubble(enabled: boolean): void {
    Settings.setValue(KEY_KEY_BUBBLE, enabled ? '1' : '0');
  }

  // 按键长按选择弹窗的触发延时（毫秒），与 Android 同范围 100~700
  static getLongPressTimeout(): number {
    const timeout: number = Settings.getNumber(KEY_LONG_PRESS_TIMEOUT,
      Settings.DEFAULT_LONG_PRESS_TIMEOUT);
    return Math.max(Settings.LONG_PRESS_TIMEOUT_MIN,
      Math.min(Settings.LONG_PRESS_TIMEOUT_MAX, timeout));
  }

  static setLongPressTimeout(timeout: number): void {
    const clamped: number = Math.max(Settings.LONG_PRESS_TIMEOUT_MIN,
      Math.min(Settings.LONG_PRESS_TIMEOUT_MAX, Math.round(timeout)));
    Settings.setValue(KEY_LONG_PRESS_TIMEOUT, `${clamped}`);
  }

  // 乱序17 键盘左侧拼音选择栏，默认显示
  static getLx17WithLeftPrefix(): boolean {
    return Settings.getFlagOr(KEY_LX17_LEFT_PREFIX, Settings.DEFAULT_LX17_LEFT_PREFIX);
  }

  static setLx17WithLeftPrefix(enabled: boolean): void {
    Settings.setValue(KEY_LX17_LEFT_PREFIX, enabled ? '1' : '0');
  }

  static getCandidateFontSize(): number {
    const size: number = Settings.getNumber(KEY_CANDIDATE_SIZE, Settings.DEFAULT_CANDIDATE_FONT_SIZE);
    return Settings.CANDIDATE_FONT_SIZES.indexOf(size) >= 0 ? size : Settings.DEFAULT_CANDIDATE_FONT_SIZE;
  }

  static setCandidateFontSize(size: number): void {
    const value: number =
      Settings.CANDIDATE_FONT_SIZES.indexOf(size) >= 0 ? size : Settings.DEFAULT_CANDIDATE_FONT_SIZE;
    Settings.setValue(KEY_CANDIDATE_SIZE, `${value}`);
  }

  // 键盘调节几何：三项一次写入并合并通知，避免拖动结束触发多次刷新
  static setKeyboardGeometry(height: number, widthRatio: number, offsetRatio: number,
    oneHanded: boolean = false): void {
    const heightKey: string = oneHanded ? KEY_ONE_HANDED_KEYBOARD_HEIGHT : KEY_KEYBOARD_HEIGHT;
    const widthKey: string = oneHanded ? KEY_ONE_HANDED_WIDTH_RATIO : KEY_KEYBOARD_WIDTH_RATIO;
    const offsetKey: string = oneHanded ? KEY_ONE_HANDED_OFFSET_RATIO : KEY_KEYBOARD_OFFSET_RATIO;
    const heightText: string = `${Math.round(height)}`;
    const widthText: string = `${Number(widthRatio.toFixed(4))}`;
    const offsetText: string = `${Number(offsetRatio.toFixed(4))}`;
    const changed: boolean =
      Settings.values.get(heightKey) !== heightText ||
      Settings.values.get(widthKey) !== widthText ||
      Settings.values.get(offsetKey) !== offsetText;
    const updates: Map<string, string> = new Map<string, string>();
    updates.set(heightKey, heightText);
    updates.set(widthKey, widthText);
    updates.set(offsetKey, offsetText);
    Settings.values.set(heightKey, heightText);
    Settings.values.set(widthKey, widthText);
    Settings.values.set(offsetKey, offsetText);
    Settings.writeKeys(updates);
    if (changed) {
      Settings.notify();
    }
  }

  static getKeyboardHeight(): number {
    return Settings.getNumber(KEY_KEYBOARD_HEIGHT, Settings.DEFAULT_KEYBOARD_HEIGHT);
  }

  static getKeyboardWidthRatio(): number {
    return Settings.getFloat(KEY_KEYBOARD_WIDTH_RATIO, Settings.DEFAULT_KEYBOARD_WIDTH_RATIO);
  }

  static getKeyboardOffsetRatio(): number {
    return Settings.getFloat(KEY_KEYBOARD_OFFSET_RATIO, Settings.DEFAULT_KEYBOARD_OFFSET_RATIO);
  }

  // 单手模式开关：沿用 Android 键名，只在键盘设置面板切换
  static isOneHandedEnabled(): boolean {
    return Settings.getFlagOr(KEY_ONE_HANDED_ENABLE, false);
  }

  static setOneHandedEnabled(enabled: boolean): void {
    Settings.setValue(KEY_ONE_HANDED_ENABLE, enabled ? '1' : '0');
  }

  static getOneHandedKeyboardHeight(): number {
    return Settings.getNumber(KEY_ONE_HANDED_KEYBOARD_HEIGHT, Settings.DEFAULT_KEYBOARD_HEIGHT);
  }

  static getOneHandedWidthRatio(): number {
    return Settings.getFloat(KEY_ONE_HANDED_WIDTH_RATIO, Settings.DEFAULT_ONE_HANDED_WIDTH_RATIO);
  }

  static getOneHandedOffsetRatio(): number {
    return Settings.getFloat(KEY_ONE_HANDED_OFFSET_RATIO, Settings.DEFAULT_ONE_HANDED_OFFSET_RATIO);
  }

  // 滑动空格键移动光标，默认开启
  static getSpaceSwipeMoveCursor(): boolean {
    return Settings.getFlagOr(KEY_SPACE_SWIPE_MOVE_CURSOR, true);
  }

  static setSpaceSwipeMoveCursor(enabled: boolean): void {
    Settings.setValue(KEY_SPACE_SWIPE_MOVE_CURSOR, enabled ? '1' : '0');
  }

  // 触发移动光标所需距离（vp），有效范围 1~50，越界值回落到默认 10
  static getSwipeMoveCursorSpeed(): number {
    const speed: number = Settings.getNumber(KEY_SWIPE_MOVE_CURSOR_SPEED,
      Settings.DEFAULT_SWIPE_MOVE_CURSOR_SPEED);
    if (speed < Settings.SWIPE_MOVE_CURSOR_SPEED_MIN || speed > Settings.SWIPE_MOVE_CURSOR_SPEED_MAX) {
      return Settings.DEFAULT_SWIPE_MOVE_CURSOR_SPEED;
    }
    return speed;
  }

  static setSwipeMoveCursorSpeed(speed: number): void {
    const clamped: number = Math.max(Settings.SWIPE_MOVE_CURSOR_SPEED_MIN,
      Math.min(Settings.SWIPE_MOVE_CURSOR_SPEED_MAX, Math.round(speed)));
    Settings.setValue(KEY_SWIPE_MOVE_CURSOR_SPEED, `${clamped}`);
  }
}
