import { bundleManager, common } from '@kit.AbilityKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { zlib } from '@kit.BasicServicesKit';
import { util } from '@kit.ArkTS';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { Settings } from './Settings';
import { Clipboard, ClipboardItem } from './Clipboard';

const DOMAIN: number = 0x3200;
const TAG: string = 'YYIRime';

const FORMAT_VERSION: number = 2;
const MODULE_SETTINGS: string = 'settings';
const MODULE_KEYBOARD_LAYOUT: string = 'keyboard_layout';
const MODULE_CLIPBOARD: string = 'clipboard';
// 固定顺序决定 metadata.modules 与导入勾选的展示顺序
const MODULE_ORDER: string[] = [MODULE_SETTINGS, MODULE_KEYBOARD_LAYOUT, MODULE_CLIPBOARD];
const DEFAULT_MODULES: string[] = [MODULE_SETTINGS, MODULE_KEYBOARD_LAYOUT];

interface SettingValue {
  type: string;
  value: boolean | number | string;
}

type SettingsBackup = Record<string, SettingValue>;

export interface BackupMetadata {
  packageName: string;
  versionCode: number;
  versionName: string;
  exportTime: number;
  formatVersion?: number;
  modules?: string[];
}

interface ClipboardBackupEntry {
  content: string;
  isKeep: number;
  time: number;
}

interface ClipboardBackup {
  entries: ClipboardBackupEntry[];
}

// 键盘菜单定制（keyboard_menu_order / keyboard_menu_bar）只影响键盘内菜单顺序与工具栏，不纳入备份；
// 布局模块只记录键盘类型与几何
interface KeyboardLayoutBackup {
  layout?: number;
  keyboardHeight?: number;
  keyboardWidthRatio?: number;
  keyboardOffsetRatio?: number;
  oneHandedKeyboardHeight?: number;
  oneHandedWidthRatio?: number;
  oneHandedOffsetRatio?: number;
}

interface BoolSettingSpec {
  key: string;
  apply: (value: boolean) => void;
}

interface StringSettingSpec {
  key: string;
  values: string[];
  apply: (value: string) => void;
}

interface NumberSettingSpec {
  key: string;
  valid: (value: number) => boolean;
  apply: (value: number) => void;
}

interface ResolvedKeyboardLayout {
  layout: number;
  hasLayout: boolean;
  height: number;
  width: number;
  offset: number;
  hasGeometry: boolean;
  oneHandedHeight: number;
  oneHandedWidth: number;
  oneHandedOffset: number;
  hasOneHandedGeometry: boolean;
}

export interface BackupModuleCount {
  id: string;
  count: number;
}

export interface BackupInfo {
  metadata: BackupMetadata;
  counts: BackupModuleCount[];
}

export interface BackupExportResult {
  zipPath: string;
  fileName: string;
}

export interface BackupImportResult {
  applied: BackupModuleCount[];
}

// 用户数据导出 / 导入：与 Android、iOS 共用 formatVersion 2 的分模块 zip。
// 当前只打包主应用可直接读写的数据（设置、键盘布局与几何、剪贴板历史）；
// 常用语与自造词由键盘进程写入引擎沙箱，待两端数据同步方案统一后再纳入备份。
export class UserDataBackup {
  static allModules(): string[] {
    return MODULE_ORDER.slice();
  }

  static defaultModules(): string[] {
    return DEFAULT_MODULES.slice();
  }

  static moduleLabel(id: string): string {
    if (id === MODULE_SETTINGS) {
      return '设置';
    }
    if (id === MODULE_KEYBOARD_LAYOUT) {
      return '键盘布局与大小';
    }
    if (id === MODULE_CLIPBOARD) {
      return '剪贴板历史';
    }
    return id;
  }

  static moduleDetail(id: string): string {
    if (id === MODULE_SETTINGS) {
      return '输入设置、按键音效与候选词字号';
    }
    if (id === MODULE_KEYBOARD_LAYOUT) {
      return '键盘类型、高度、宽度与位置';
    }
    if (id === MODULE_CLIPBOARD) {
      return `剪贴板历史（最多 ${Settings.CLIPBOARD_LIMIT_MAX} 条）`;
    }
    return '';
  }

  static fileName(timestamp: number = Date.now()): string {
    const date = new Date(timestamp);
    const pad = (value: number): string => value < 10 ? `0${value}` : `${value}`;
    return `yuyanIme_${date.getFullYear()}-${pad(date.getMonth() + 1)}-${pad(date.getDate())}`
      + `_${pad(date.getHours())}-${pad(date.getMinutes())}-${pad(date.getSeconds())}.zip`;
  }

  static async exportToCache(context: common.Context, modules: string[]): Promise<BackupExportResult> {
    const selected: string[] = UserDataBackup.normalizeModules(modules);
    if (selected.length === 0) {
      throw new Error('请至少选择一个导出模块');
    }
    const dir: string = `${context.cacheDir}/yuyan_backup_export_${Date.now()}`;
    UserDataBackup.removePath(dir);
    UserDataBackup.ensureDir(dir);
    if (selected.indexOf(MODULE_SETTINGS) >= 0) {
      Settings.init(context);
      UserDataBackup.writeJson(`${dir}/settings.json`, UserDataBackup.collectSettings());
    }
    if (selected.indexOf(MODULE_KEYBOARD_LAYOUT) >= 0) {
      UserDataBackup.writeJson(`${dir}/keyboard_layout.json`, UserDataBackup.collectKeyboardLayout());
    }
    if (selected.indexOf(MODULE_CLIPBOARD) >= 0) {
      Clipboard.init(context);
      Clipboard.refresh();
      const clipboard: ClipboardBackup = { entries: UserDataBackup.collectClipboard() };
      UserDataBackup.writeJson(`${dir}/clipboard.json`, clipboard);
    }

    const bundleInfo: bundleManager.BundleInfo =
      bundleManager.getBundleInfoForSelfSync(bundleManager.BundleFlag.GET_BUNDLE_INFO_DEFAULT);
    const metadata: BackupMetadata = {
      packageName: bundleInfo.name,
      versionCode: bundleInfo.versionCode,
      versionName: bundleInfo.versionName,
      exportTime: Date.now(),
      formatVersion: FORMAT_VERSION,
      modules: selected
    };
    UserDataBackup.writeJson(`${dir}/metadata.json`, metadata);

    const zipPath: string = `${context.cacheDir}/yuyan_backup_export_${Date.now()}.zip`;
    UserDataBackup.removePath(zipPath);
    try {
      await zlib.compressFile(dir, zipPath,
        { level: zlib.CompressLevel.COMPRESS_LEVEL_DEFAULT_COMPRESSION });
    } finally {
      UserDataBackup.removePath(dir);
    }
    return { zipPath: zipPath, fileName: UserDataBackup.fileName() };
  }

  static async inspect(context: common.Context, zipPath: string): Promise<BackupInfo> {
    const dir: string = `${context.cacheDir}/yuyan_backup_inspect_${Date.now()}`;
    UserDataBackup.removePath(dir);
    UserDataBackup.ensureDir(dir);
    try {
      await zlib.decompressFile(zipPath, dir);
      const metadata: BackupMetadata = UserDataBackup.readMetadata(dir);
      const declared: string[] = metadata.modules === undefined ? [] : metadata.modules;
      const counts: BackupModuleCount[] = [];
      for (const id of MODULE_ORDER) {
        if (declared.indexOf(id) < 0) {
          continue;
        }
        const count: number = UserDataBackup.countModule(dir, id);
        if (count > 0) {
          counts.push({ id: id, count: count });
        }
      }
      if (counts.length === 0) {
        throw new Error('备份中没有可导入的数据');
      }
      return { metadata: metadata, counts: counts };
    } finally {
      UserDataBackup.removePath(dir);
    }
  }

  static async importFromCache(context: common.Context, zipPath: string, modules: string[],
    overwrite: boolean): Promise<BackupImportResult> {
    const selected: string[] = UserDataBackup.normalizeModules(modules);
    if (selected.length === 0) {
      throw new Error('请至少选择一个导入模块');
    }
    const dir: string = `${context.cacheDir}/yuyan_backup_import_${Date.now()}`;
    UserDataBackup.removePath(dir);
    UserDataBackup.ensureDir(dir);
    try {
      await zlib.decompressFile(zipPath, dir);
      const metadata: BackupMetadata = UserDataBackup.readMetadata(dir);
      const declared: string[] = metadata.modules === undefined ? [] : metadata.modules;
      const applied: BackupModuleCount[] = [];
      Settings.init(context);
      for (const id of MODULE_ORDER) {
        if (selected.indexOf(id) < 0 || declared.indexOf(id) < 0) {
          continue;
        }
        let count: number = 0;
        if (id === MODULE_SETTINGS) {
          count = UserDataBackup.applySettings(dir);
        } else if (id === MODULE_KEYBOARD_LAYOUT) {
          count = UserDataBackup.applyKeyboardLayout(dir);
        } else if (id === MODULE_CLIPBOARD) {
          count = UserDataBackup.applyClipboard(context, dir, overwrite);
        }
        if (count > 0) {
          applied.push({ id: id, count: count });
        }
      }
      if (applied.length === 0) {
        throw new Error('所选模块没有可导入的数据');
      }
      hilog.info(DOMAIN, TAG, 'backup import applied=%{public}s',
        applied.map((item: BackupModuleCount) => `${item.id}:${item.count}`).join(','));
      return { applied: applied };
    } finally {
      UserDataBackup.removePath(dir);
    }
  }

  static cleanup(zipPath: string): void {
    UserDataBackup.removePath(zipPath);
  }

  // 文件选择器只给 URI：导出时写回用户选定的 URI，导入时复制到沙箱后再解压
  static copyFile(sourcePath: string, destPath: string): void {
    const source: fs.File = fs.openSync(sourcePath, fs.OpenMode.READ_ONLY);
    let dest: fs.File | undefined = undefined;
    try {
      dest = fs.openSync(destPath, fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC);
      const buffer: ArrayBuffer = new ArrayBuffer(64 * 1024);
      while (true) {
        const read: number = fs.readSync(source.fd, buffer);
        if (read <= 0) {
          break;
        }
        fs.writeSync(dest.fd, buffer.slice(0, read));
      }
    } finally {
      if (dest !== undefined) {
        fs.closeSync(dest);
      }
      fs.closeSync(source);
    }
  }

  private static normalizeModules(modules: string[]): string[] {
    const result: string[] = [];
    for (const id of MODULE_ORDER) {
      if (modules.indexOf(id) >= 0) {
        result.push(id);
      }
    }
    return result;
  }

  // ---- 设置 ----

  private static collectSettings(): SettingsBackup {
    const result: SettingsBackup = {};
    result['chinese_jian_fan_enable'] = { type: 'boolean', value: Settings.getTraditional() };
    result['chinese_association_enable'] = { type: 'boolean', value: Settings.getChineseThink() };
    result['chinese_association_date_enable'] = { type: 'boolean', value: Settings.getAssociationDate() };
    result['space_think_enable'] = { type: 'boolean', value: Settings.getSpaceThink() };
    result['auto_shift_enable'] = { type: 'boolean', value: Settings.getAutoShift() };
    result['emoji_input_enable'] = { type: 'boolean', value: Settings.getShowEmoji() };
    result['keyboard_mnemonic_show_enable'] = {
      type: 'boolean', value: Settings.getDoublePinyinMnemonic()
    };
    result['space_swipe_move_cursor'] = {
      type: 'boolean', value: Settings.getSpaceSwipeMoveCursor()
    };
    result['keyboard_balloon_show_enable'] = { type: 'boolean', value: Settings.getKeyBubble() };
    result['long_press_timeout'] = { type: 'int', value: Settings.getLongPressTimeout() };
    result['lx17_with_left_prefix_enable'] = { type: 'boolean', value: Settings.getLx17WithLeftPrefix() };
    result['clipboard_enable'] = { type: 'boolean', value: Settings.getClipboardCollect() };
    result['double_pinyin_schema_mode'] = {
      type: 'string', value: Settings.getDoublePinyinSchema()
    };
    result['candidate_size'] = { type: 'string', value: `${Settings.getCandidateFontSize()}` };
    result['swipe_move_cursor_speed'] = {
      type: 'int', value: Settings.getSwipeMoveCursorSpeed()
    };
    result['key_press_sound_enable'] = { type: 'boolean', value: Settings.getKeyPressSoundEnable() };
    result['key_press_sound_level'] = { type: 'int', value: Settings.getKeyPressSoundLevel() };
    result['key_press_vibration_enable'] = { type: 'boolean', value: Settings.getKeyPressVibrationEnable() };
    result['key_press_vibration_level'] = { type: 'int', value: Settings.getKeyPressVibrationLevel() };
    result['clipboard_limit'] = { type: 'int', value: Settings.getClipboardLimit() };
    result['keyboard_one_handed_mod_enable'] = {
      type: 'boolean', value: Settings.isOneHandedEnabled()
    };
    return result;
  }

  // 校验与写入共用同一组声明，导入计数和实际应用不会走偏
  private static boolSettingSpecs(): BoolSettingSpec[] {
    return [
      { key: 'chinese_jian_fan_enable', apply: (value: boolean) => Settings.setTraditional(value) },
      { key: 'chinese_association_enable', apply: (value: boolean) => Settings.setChineseThink(value) },
      {
        key: 'chinese_association_date_enable',
        apply: (value: boolean) => Settings.setAssociationDate(value)
      },
      { key: 'space_think_enable', apply: (value: boolean) => Settings.setSpaceThink(value) },
      { key: 'auto_shift_enable', apply: (value: boolean) => Settings.setAutoShift(value) },
      { key: 'emoji_input_enable', apply: (value: boolean) => Settings.setShowEmoji(value) },
      {
        key: 'keyboard_mnemonic_show_enable',
        apply: (value: boolean) => Settings.setDoublePinyinMnemonic(value)
      },
      { key: 'space_swipe_move_cursor', apply: (value: boolean) => Settings.setSpaceSwipeMoveCursor(value) },
      { key: 'keyboard_balloon_show_enable', apply: (value: boolean) => Settings.setKeyBubble(value) },
      {
        key: 'lx17_with_left_prefix_enable',
        apply: (value: boolean) => Settings.setLx17WithLeftPrefix(value)
      },
      { key: 'clipboard_enable', apply: (value: boolean) => Settings.setClipboardCollect(value) },
      {
        key: 'keyboard_one_handed_mod_enable',
        apply: (value: boolean) => Settings.setOneHandedEnabled(value)
      },
      { key: 'key_press_sound_enable', apply: (value: boolean) => Settings.setKeyPressSoundEnable(value) },
      {
        key: 'key_press_vibration_enable',
        apply: (value: boolean) => Settings.setKeyPressVibrationEnable(value)
      }
    ];
  }

  private static stringSettingSpecs(): StringSettingSpec[] {
    return [
      {
        key: 'double_pinyin_schema_mode',
        values: Settings.DOUBLE_SCHEMAS,
        apply: (value: string) => Settings.setDoublePinyinSchema(value)
      }
    ];
  }

  private static numberSettingSpecs(): NumberSettingSpec[] {
    return [
      {
        key: 'candidate_size',
        valid: (value: number) => Settings.CANDIDATE_FONT_SIZES.indexOf(value) >= 0,
        apply: (value: number) => Settings.setCandidateFontSize(value)
      },
      {
        key: 'swipe_move_cursor_speed',
        valid: (value: number) => value >= Settings.SWIPE_MOVE_CURSOR_SPEED_MIN
          && value <= Settings.SWIPE_MOVE_CURSOR_SPEED_MAX,
        apply: (value: number) => Settings.setSwipeMoveCursorSpeed(value)
      },
      {
        key: 'long_press_timeout',
        valid: (value: number) => value >= Settings.LONG_PRESS_TIMEOUT_MIN
          && value <= Settings.LONG_PRESS_TIMEOUT_MAX,
        apply: (value: number) => Settings.setLongPressTimeout(value)
      },
      {
        key: 'key_press_sound_level',
        valid: (value: number) => value >= Settings.KEY_PRESS_SOUND_LEVEL_MIN
          && value <= Settings.KEY_PRESS_SOUND_LEVEL_MAX,
        apply: (value: number) => Settings.setKeyPressSoundLevel(value)
      },
      {
        key: 'key_press_vibration_level',
        valid: (value: number) => value >= Settings.KEY_PRESS_VIBRATION_LEVEL_MIN
          && value <= Settings.KEY_PRESS_VIBRATION_LEVEL_MAX,
        apply: (value: number) => Settings.setKeyPressVibrationLevel(value)
      },
      {
        key: 'clipboard_limit',
        valid: (value: number) => value >= Settings.CLIPBOARD_LIMIT_MIN
          && value <= Settings.CLIPBOARD_LIMIT_MAX,
        apply: (value: number) => Settings.setClipboardLimit(value)
      }
    ];
  }

  // 校验一次得到待写入项：导入直接执行，inspect 只取条数，两处不会走偏
  private static validSettingAppliers(backup: SettingsBackup): Array<() => void> {
    const appliers: Array<() => void> = [];
    for (const spec of UserDataBackup.boolSettingSpecs()) {
      const value: boolean | undefined = UserDataBackup.boolValue(backup[spec.key]);
      if (value !== undefined) {
        appliers.push(() => spec.apply(value));
      }
    }
    for (const spec of UserDataBackup.stringSettingSpecs()) {
      const value: string | undefined = UserDataBackup.stringValue(backup[spec.key]);
      if (value !== undefined && spec.values.indexOf(value) >= 0) {
        appliers.push(() => spec.apply(value));
      }
    }
    for (const spec of UserDataBackup.numberSettingSpecs()) {
      const value: number | undefined = UserDataBackup.numberValue(backup[spec.key]);
      if (value !== undefined && spec.valid(value)) {
        appliers.push(() => spec.apply(value));
      }
    }
    return appliers;
  }

  private static applySettings(dir: string): number {
    const backup: SettingsBackup | undefined =
      UserDataBackup.readJson<SettingsBackup>(`${dir}/settings.json`);
    if (backup === undefined || backup === null) {
      return 0;
    }
    const appliers: Array<() => void> = UserDataBackup.validSettingAppliers(backup);
    for (const apply of appliers) {
      apply();
    }
    return appliers.length;
  }

  private static countSettings(backup: SettingsBackup): number {
    return UserDataBackup.validSettingAppliers(backup).length;
  }

  private static boolValue(item: SettingValue | undefined): boolean | undefined {
    if (item === undefined || item === null) {
      return undefined;
    }
    const value: boolean | number | string = item.value;
    if (typeof value === 'boolean') {
      return value;
    }
    if (typeof value === 'number') {
      return value === 0 ? false : value === 1 ? true : undefined;
    }
    if (typeof value !== 'string') {
      return undefined;
    }
    const text: string = value.trim().toLowerCase();
    if (text === 'true' || text === '1') {
      return true;
    }
    if (text === 'false' || text === '0') {
      return false;
    }
    return undefined;
  }

  private static numberValue(item: SettingValue | undefined): number | undefined {
    if (item === undefined || item === null) {
      return undefined;
    }
    const value: boolean | number | string = item.value;
    if (typeof value === 'number') {
      return Number.isFinite(value) ? Math.round(value) : undefined;
    }
    if (typeof value === 'string') {
      const parsed: number = Number.parseInt(value, 10);
      return Number.isNaN(parsed) ? undefined : parsed;
    }
    return undefined;
  }

  private static stringValue(item: SettingValue | undefined): string | undefined {
    if (item === undefined || item === null) {
      return undefined;
    }
    const value: boolean | number | string = item.value;
    if (typeof value === 'string') {
      return value;
    }
    if (typeof value === 'number' || typeof value === 'boolean') {
      return `${value}`;
    }
    return undefined;
  }

  // ---- 键盘布局与几何 ----
  private static collectKeyboardLayout(): KeyboardLayoutBackup {
    return {
      layout: Settings.getLayout(),
      keyboardHeight: Settings.getKeyboardHeight(),
      keyboardWidthRatio: Settings.getKeyboardWidthRatio(),
      keyboardOffsetRatio: Settings.getKeyboardOffsetRatio(),
      oneHandedKeyboardHeight: Settings.getOneHandedKeyboardHeight(),
      oneHandedWidthRatio: Settings.getOneHandedWidthRatio(),
      oneHandedOffsetRatio: Settings.getOneHandedOffsetRatio()
    };
  }

  private static resolveKeyboardLayout(backup: KeyboardLayoutBackup): ResolvedKeyboardLayout {
    const rawLayout: number | undefined = backup.layout;
    const rawHeight: number | undefined = backup.keyboardHeight;
    const rawWidth: number | undefined = backup.keyboardWidthRatio;
    const rawOffset: number | undefined = backup.keyboardOffsetRatio;
    const rawOneHandedHeight: number | undefined = backup.oneHandedKeyboardHeight;
    const rawOneHandedWidth: number | undefined = backup.oneHandedWidthRatio;
    const rawOneHandedOffset: number | undefined = backup.oneHandedOffsetRatio;
    const layout: number = typeof rawLayout === 'number' ? rawLayout : 0;
    return {
      layout: layout,
      hasLayout: typeof rawLayout === 'number' && layout >= Settings.LAYOUT_QWERTY
        && layout <= Settings.LAYOUT_STROKE && Math.round(layout) === layout,
      height: typeof rawHeight === 'number' && Number.isFinite(rawHeight)
        ? Math.max(Settings.MIN_KEYBOARD_HEIGHT, Math.min(Settings.MAX_KEYBOARD_HEIGHT, rawHeight))
        : Settings.getKeyboardHeight(),
      width: typeof rawWidth === 'number' && Number.isFinite(rawWidth)
        ? Math.max(Settings.MIN_KEYBOARD_WIDTH_RATIO, Math.min(1, rawWidth))
        : Settings.getKeyboardWidthRatio(),
      offset: typeof rawOffset === 'number' && Number.isFinite(rawOffset)
        ? Math.max(-1, Math.min(1, rawOffset))
        : Settings.getKeyboardOffsetRatio(),
      hasGeometry: typeof rawHeight === 'number' || typeof rawWidth === 'number'
        || typeof rawOffset === 'number',
      oneHandedHeight: typeof rawOneHandedHeight === 'number' && Number.isFinite(rawOneHandedHeight)
        ? Math.max(Settings.MIN_KEYBOARD_HEIGHT, Math.min(Settings.MAX_KEYBOARD_HEIGHT, rawOneHandedHeight))
        : Settings.getOneHandedKeyboardHeight(),
      oneHandedWidth: typeof rawOneHandedWidth === 'number' && Number.isFinite(rawOneHandedWidth)
        ? Math.max(Settings.MIN_ONE_HANDED_WIDTH_RATIO, Math.min(1, rawOneHandedWidth))
        : Settings.getOneHandedWidthRatio(),
      oneHandedOffset: typeof rawOneHandedOffset === 'number' && Number.isFinite(rawOneHandedOffset)
        ? Math.max(-1, Math.min(1, rawOneHandedOffset))
        : Settings.getOneHandedOffsetRatio(),
      hasOneHandedGeometry: typeof rawOneHandedHeight === 'number' || typeof rawOneHandedWidth === 'number'
        || typeof rawOneHandedOffset === 'number'
    };
  }

  private static applyKeyboardLayout(dir: string): number {
    const backup: KeyboardLayoutBackup | undefined =
      UserDataBackup.readJson<KeyboardLayoutBackup>(`${dir}/keyboard_layout.json`);
    if (backup === undefined || backup === null) {
      return 0;
    }
    const resolved: ResolvedKeyboardLayout = UserDataBackup.resolveKeyboardLayout(backup);
    if (!resolved.hasLayout && !resolved.hasGeometry && !resolved.hasOneHandedGeometry) {
      return 0;
    }
    if (resolved.hasLayout) {
      Settings.setLayout(resolved.layout);
    }
    if (resolved.hasGeometry) {
      Settings.setKeyboardGeometry(resolved.height, resolved.width, resolved.offset);
    }
    if (resolved.hasOneHandedGeometry) {
      Settings.setKeyboardGeometry(resolved.oneHandedHeight, resolved.oneHandedWidth,
        resolved.oneHandedOffset, true);
    }
    // 布局与几何同属一个模块，计数与 inspect 阶段的展示保持一致
    return 1;
  }

  // ---- 剪贴板 ----
  private static collectClipboard(): ClipboardBackupEntry[] {
    const entries: ClipboardBackupEntry[] = [];
    for (const item of Clipboard.list()) {
      entries.push({ content: item.content, isKeep: 0, time: item.time });
    }
    return entries;
  }

  private static readClipboardItems(backup: ClipboardBackup | undefined): ClipboardItem[] {
    const items: ClipboardItem[] = [];
    if (backup === undefined || backup === null || !Array.isArray(backup.entries)) {
      return items;
    }
    for (const entry of backup.entries) {
      if (entry === undefined || entry === null) {
        continue;
      }
      const content: string = typeof entry.content === 'string' ? entry.content : '';
      if (content.length === 0) {
        continue;
      }
      const time: number = typeof entry.time === 'number' && entry.time > 0 ? entry.time : Date.now();
      items.push({ id: util.generateRandomUUID(true), content: content, time: time });
    }
    return items;
  }

  private static applyClipboard(context: common.Context, dir: string, overwrite: boolean): number {
    const backup: ClipboardBackup | undefined =
      UserDataBackup.readJson<ClipboardBackup>(`${dir}/clipboard.json`);
    const items: ClipboardItem[] = UserDataBackup.readClipboardItems(backup);
    if (items.length === 0) {
      return 0;
    }
    Clipboard.init(context);
    Clipboard.refresh();
    if (!Clipboard.restore(items, overwrite)) {
      throw new Error('写入剪贴板失败');
    }
    return items.length;
  }

  // ---- 元数据与校验 ----
  private static readMetadata(dir: string): BackupMetadata {
    const path: string = `${dir}/metadata.json`;
    const metadata: BackupMetadata | undefined = UserDataBackup.readJson<BackupMetadata>(path);
    if (metadata === undefined || metadata === null) {
      throw new Error('备份缺少 metadata.json');
    }
    if (metadata.formatVersion !== FORMAT_VERSION) {
      throw new Error('仅支持 formatVersion 2 的备份');
    }
    if (metadata.modules !== undefined && !Array.isArray(metadata.modules)) {
      throw new Error('metadata.json 的 modules 字段无效');
    }
    return metadata;
  }

  private static countModule(dir: string, id: string): number {
    if (id === MODULE_SETTINGS) {
      const backup: SettingsBackup | undefined =
        UserDataBackup.readJson<SettingsBackup>(`${dir}/settings.json`);
      return backup === undefined || backup === null ? 0 : UserDataBackup.countSettings(backup);
    }
    if (id === MODULE_CLIPBOARD) {
      const backup: ClipboardBackup | undefined =
        UserDataBackup.readJson<ClipboardBackup>(`${dir}/clipboard.json`);
      return UserDataBackup.readClipboardItems(backup).length;
    }
    if (id === MODULE_KEYBOARD_LAYOUT) {
      const backup: KeyboardLayoutBackup | undefined =
        UserDataBackup.readJson<KeyboardLayoutBackup>(`${dir}/keyboard_layout.json`);
      if (backup === undefined || backup === null) {
        return 0;
      }
      const resolved: ResolvedKeyboardLayout = UserDataBackup.resolveKeyboardLayout(backup);
      return resolved.hasLayout || resolved.hasGeometry ? 1 : 0;
    }
    return 0;
  }

  // ---- 通用文件工具 ----
  private static ensureDir(path: string): void {
    if (path.length === 0 || fs.accessSync(path)) {
      return;
    }
    try {
      fs.mkdirSync(path, true);
    } catch (error) {
      if (!fs.accessSync(path)) {
        throw new Error(`mkdir failed: ${path}, ${error}`);
      }
    }
  }

  private static removePath(path: string): void {
    try {
      if (!fs.accessSync(path)) {
        return;
      }
      const stat: fs.Stat = fs.lstatSync(path);
      if (stat.isDirectory()) {
        for (const child of fs.listFileSync(path)) {
          UserDataBackup.removePath(`${path}/${child}`);
        }
        fs.rmdirSync(path);
      } else {
        fs.unlinkSync(path);
      }
    } catch (error) {
      hilog.error(DOMAIN, TAG, 'remove %{public}s failed: %{public}s', path, `${error}`);
    }
  }

  private static writeText(path: string, text: string): void {
    const file = fs.openSync(path, fs.OpenMode.CREATE | fs.OpenMode.READ_WRITE | fs.OpenMode.TRUNC);
    try {
      fs.writeSync(file.fd, text);
    } finally {
      fs.closeSync(file);
    }
  }

  private static writeJson(path: string, value: Object): void {
    UserDataBackup.writeText(path, JSON.stringify(value));
  }

  private static readJson<T>(path: string): T | undefined {
    try {
      if (!fs.accessSync(path)) {
        return undefined;
      }
      return JSON.parse(fs.readTextSync(path)) as T;
    } catch (error) {
      hilog.error(DOMAIN, TAG, 'parse %{public}s failed: %{public}s', path, `${error}`);
      return undefined;
    }
  }
}