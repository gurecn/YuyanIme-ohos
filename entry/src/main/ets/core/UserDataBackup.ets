import { bundleManager, common } from '@kit.AbilityKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { zlib } from '@kit.BasicServicesKit';
import { util } from '@kit.ArkTS';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { EngineControl } from './EngineControl';
import { RimeEngine } from './RimeEngine';
import { Settings } from './Settings';
import { Clipboard, ClipboardItem } from './Clipboard';
import { SecurityState } from './SecurityState';

const DOMAIN: number = 0x3200;
const TAG: string = 'YYIRime';

const FORMAT_VERSION: number = 2;
const MODULE_SETTINGS: string = 'settings';
const MODULE_PHRASES: string = 'phrases';
const MODULE_USER_DICT: string = 'user_dict';
const MODULE_KEYBOARD_LAYOUT: string = 'keyboard_layout';
const MODULE_CLIPBOARD: string = 'clipboard';
// 固定顺序决定 metadata.modules 与导入勾选的展示顺序，与 Android 的模块声明保持一致
const MODULE_ORDER: string[] =
  [MODULE_SETTINGS, MODULE_PHRASES, MODULE_USER_DICT, MODULE_KEYBOARD_LAYOUT, MODULE_CLIPBOARD];
const DEFAULT_MODULES: string[] =
  [MODULE_SETTINGS, MODULE_PHRASES, MODULE_USER_DICT, MODULE_KEYBOARD_LAYOUT];
// 常用语与用户词库由引擎持有，zip 里的位置与 Android 相同，两端可直接互导
const PHRASE_HEADER: string = '# yuyan phrases: codes<TAB>keep<TAB>updated_at<TAB>content';
const USER_DICT_DIR: string = 'user_dict/rime';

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

interface PhraseBackupEntry {
  codes: string[];
  content: string;
  keep: boolean;
  updatedAt: number;
}

interface PhrasesBackup {
  entries: PhraseBackupEntry[];
}

export type BackupProgress = (text: string) => void;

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
// 常用语与用户自造词由常驻的键盘扩展进程持有（LevelDB 文件锁 + 进程内缓存），读写这两项
// 之前先经 EngineControl.runPaused 让扩展收起引擎，完成后扩展自己把引擎恢复回来。
export class UserDataBackup {
  static allModules(): string[] {
    return MODULE_ORDER.slice();
  }

  // 未开启完整体验模式时常用语、自造词与剪贴板不可备份 / 导入；
  // 设置与键盘布局随设置副本走、宿主始终可读写，不受门禁影响（D3）
  static requiresFullExperience(id: string): boolean {
    return id === MODULE_PHRASES || id === MODULE_USER_DICT || id === MODULE_CLIPBOARD;
  }

  static isFullExperience(context: common.Context): boolean {
    return SecurityState.refresh(context);
  }

  static defaultModules(fullExperience: boolean = true): string[] {
    const result: string[] = [];
    for (const id of DEFAULT_MODULES) {
      if (fullExperience || !UserDataBackup.requiresFullExperience(id)) {
        result.push(id);
      }
    }
    return result;
  }

  private static validateFullExperience(context: common.Context, selected: string[]): void {
    if (SecurityState.refresh(context)) {
      return;
    }
    for (const id of selected) {
      if (UserDataBackup.requiresFullExperience(id)) {
        throw new Error('需开启完整体验模式后才能导出或导入常用语、自造词与剪贴板历史');
      }
    }
  }

  static moduleLabel(id: string): string {
    if (id === MODULE_SETTINGS) {
      return '设置';
    }
    if (id === MODULE_PHRASES) {
      return '常用语';
    }
    if (id === MODULE_USER_DICT) {
      return '自造词';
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
    if (id === MODULE_PHRASES) {
      return '自定义短语与快捷编码';
    }
    if (id === MODULE_USER_DICT) {
      return '输入学习得到的词与词频';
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

  static async exportToCache(context: common.Context, modules: string[],
    onProgress?: BackupProgress): Promise<BackupExportResult> {
    const selected: string[] = UserDataBackup.normalizeModules(modules);
    if (selected.length === 0) {
      throw new Error('请至少选择一个导出模块');
    }
    UserDataBackup.validateFullExperience(context, selected);
    const dir: string = `${context.cacheDir}/yuyan_backup_export_${Date.now()}`;
    UserDataBackup.removePath(dir);
    UserDataBackup.ensureDir(dir);
    const collect: () => Promise<void> = async (): Promise<void> => {
      UserDataBackup.collectModules(context, dir, selected, onProgress);
    };
    if (UserDataBackup.needsEngineFiles(selected)) {
      await EngineControl.runPaused(context, collect);
    } else {
      await collect();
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
      if (onProgress !== undefined) {
        onProgress('正在打包…');
      }
      await zlib.compressFile(dir, zipPath,
        { level: zlib.CompressLevel.COMPRESS_LEVEL_DEFAULT_COMPRESSION });
    } finally {
      UserDataBackup.removePath(dir);
    }
    return { zipPath: zipPath, fileName: UserDataBackup.fileName() };
  }

  private static needsEngineFiles(selected: string[]): boolean {
    return selected.indexOf(MODULE_PHRASES) >= 0 || selected.indexOf(MODULE_USER_DICT) >= 0;
  }

  // 页面据此决定等待提示：这两项要先把常驻的键盘引擎收起来，会多花一两秒
  static needsEnginePause(modules: string[]): boolean {
    return UserDataBackup.needsEngineFiles(UserDataBackup.normalizeModules(modules));
  }

  private static collectModules(context: common.Context, dir: string, selected: string[],
    onProgress?: BackupProgress): void {
    if (onProgress !== undefined && UserDataBackup.needsEngineFiles(selected)) {
      onProgress('正在读取引擎数据…');
    }
    if (selected.indexOf(MODULE_SETTINGS) >= 0) {
      Settings.init(context);
      UserDataBackup.writeJson(`${dir}/settings.json`, UserDataBackup.collectSettings());
    }
    if (selected.indexOf(MODULE_PHRASES) >= 0) {
      const phrases: PhrasesBackup =
        { entries: UserDataBackup.readPhraseFile(RimeEngine.phraseFile(context)) };
      UserDataBackup.writeJson(`${dir}/phrases.json`, phrases);
    }
    if (selected.indexOf(MODULE_USER_DICT) >= 0) {
      UserDataBackup.copyOutUserDict(context, dir);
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
    overwrite: boolean, onProgress?: BackupProgress): Promise<BackupImportResult> {
    const selected: string[] = UserDataBackup.normalizeModules(modules);
    if (selected.length === 0) {
      throw new Error('请至少选择一个导入模块');
    }
    UserDataBackup.validateFullExperience(context, selected);
    const dir: string = `${context.cacheDir}/yuyan_backup_import_${Date.now()}`;
    UserDataBackup.removePath(dir);
    UserDataBackup.ensureDir(dir);
    try {
      await zlib.decompressFile(zipPath, dir);
      const metadata: BackupMetadata = UserDataBackup.readMetadata(dir);
      const declared: string[] = metadata.modules === undefined ? [] : metadata.modules;
      const targets: string[] = [];
      for (const id of MODULE_ORDER) {
        if (selected.indexOf(id) >= 0 && declared.indexOf(id) >= 0) {
          targets.push(id);
        }
      }
      const apply: () => Promise<BackupModuleCount[]> = async (): Promise<BackupModuleCount[]> => {
        if (onProgress !== undefined && UserDataBackup.needsEngineFiles(targets)) {
          onProgress('正在写入引擎数据…');
        }
        const result: BackupModuleCount[] = [];
        Settings.init(context);
        for (const id of targets) {
          let count: number = 0;
          if (id === MODULE_SETTINGS) {
            count = UserDataBackup.applySettings(dir);
          } else if (id === MODULE_PHRASES) {
            count = UserDataBackup.applyPhrases(context, dir, overwrite);
          } else if (id === MODULE_USER_DICT) {
            count = UserDataBackup.applyUserDict(context, dir, overwrite);
          } else if (id === MODULE_KEYBOARD_LAYOUT) {
            count = UserDataBackup.applyKeyboardLayout(dir);
          } else if (id === MODULE_CLIPBOARD) {
            count = UserDataBackup.applyClipboard(context, dir, overwrite);
          }
          if (count > 0) {
            result.push({ id: id, count: count });
          }
        }
        return result;
      };
      const applied: BackupModuleCount[] = UserDataBackup.needsEngineFiles(targets)
        ? await EngineControl.runPaused(context, apply)
        : await apply();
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
    result['chinese_extended_charset_enable'] = { type: 'boolean', value: Settings.getExtendedCharset() };
    result['chinese_association_enable'] = { type: 'boolean', value: Settings.getChineseThink() };
    result['chinese_association_date_enable'] = { type: 'boolean', value: Settings.getAssociationDate() };
    result['space_think_enable'] = { type: 'boolean', value: Settings.getSpaceThink() };
    result['search_english_cell_enable'] = { type: 'boolean', value: Settings.getSpellMode() };
    result['abc_space_auto_enable'] = { type: 'boolean', value: Settings.getAbcSpaceAuto() };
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
      {
        key: 'chinese_extended_charset_enable',
        apply: (value: boolean) => Settings.setExtendedCharset(value)
      },
      { key: 'chinese_association_enable', apply: (value: boolean) => Settings.setChineseThink(value) },
      {
        key: 'chinese_association_date_enable',
        apply: (value: boolean) => Settings.setAssociationDate(value)
      },
      { key: 'space_think_enable', apply: (value: boolean) => Settings.setSpaceThink(value) },
      { key: 'search_english_cell_enable', apply: (value: boolean) => Settings.setSpellMode(value) },
      { key: 'abc_space_auto_enable', apply: (value: boolean) => Settings.setAbcSpaceAuto(value) },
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

  // ---- 常用语 ----
  // 引擎侧格式：codes<TAB>keep<TAB>updated_at<TAB>content，转义规则与 librime PhraseStore 一致。
  // 宿主只在引擎收起时读写；扩展重新启动时按文件内容重建内存，常用语不需要额外的交接。
  private static readPhraseFile(path: string): PhraseBackupEntry[] {
    const entries: PhraseBackupEntry[] = [];
    let text: string = '';
    try {
      if (!fs.accessSync(path)) {
        return entries;
      }
      text = fs.readTextSync(path);
    } catch (error) {
      hilog.error(DOMAIN, TAG, 'read phrases file failed: %{public}s', `${error}`);
      return entries;
    }
    for (const raw of text.split('\n')) {
      const line: string = raw.endsWith('\r') ? raw.substring(0, raw.length - 1) : raw;
      if (line.length === 0 || line.charAt(0) === '#') {
        continue;
      }
      const fields: string[] = line.split('\t');
      if (fields.length < 4) {
        continue;
      }
      const codes: string[] = fields[0].split(',').filter((code: string) => code.trim().length > 0)
        .map((code: string) => code.trim());
      const content: string = UserDataBackup.unescapePhrase(fields[3]);
      if (codes.length === 0 || content.length === 0) {
        continue;
      }
      const parsed: number = Number.parseInt(fields[2].trim(), 10);
      entries.push({
        codes: codes,
        content: content,
        keep: fields[1].trim() === '1',
        updatedAt: Number.isNaN(parsed) ? 0 : parsed
      });
    }
    return entries;
  }

  private static writePhraseFile(path: string, entries: PhraseBackupEntry[]): void {
    let text: string = `${PHRASE_HEADER}\n`;
    for (const entry of entries) {
      text += `${entry.codes.join(',')}\t${entry.keep ? '1' : '0'}\t${entry.updatedAt}\t`
        + `${UserDataBackup.escapePhrase(entry.content)}\n`;
    }
    UserDataBackup.ensureDir(path.substring(0, path.lastIndexOf('/')));
    // 先写临时文件再改名，避免引擎或下次导入读到写了一半的文件
    const temp: string = `${path}.tmp`;
    const file = fs.openSync(temp, fs.OpenMode.CREATE | fs.OpenMode.READ_WRITE | fs.OpenMode.TRUNC);
    try {
      fs.writeSync(file.fd, text);
    } finally {
      fs.closeSync(file);
    }
    try {
      if (fs.accessSync(path)) {
        fs.unlinkSync(path);
      }
      fs.renameSync(temp, path);
    } catch (error) {
      // 覆盖失败时退回直接写目标文件，至少不留下半截的临时文件
      UserDataBackup.removePath(temp);
      UserDataBackup.writeText(path, text);
      hilog.error(DOMAIN, TAG, 'rename phrases file failed: %{public}s', `${error}`);
    }
  }

  private static escapePhrase(content: string): string {
    let text: string = '';
    for (const ch of content) {
      if (ch === '\\') {
        text += '\\\\';
      } else if (ch === '\t') {
        text += '\\t';
      } else if (ch === '\n') {
        text += '\\n';
      } else if (ch === '\r') {
        text += '\\r';
      } else {
        text += ch;
      }
    }
    return text;
  }

  private static unescapePhrase(value: string): string {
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

  // 备份包里的条目可能来自别的端，逐字段校验后再写入
  private static validPhrases(backup: PhrasesBackup | undefined): PhraseBackupEntry[] {
    const entries: PhraseBackupEntry[] = [];
    if (backup === undefined || backup === null || !Array.isArray(backup.entries)) {
      return entries;
    }
    const seen: Set<string> = new Set<string>();
    for (const entry of backup.entries) {
      if (entry === undefined || entry === null) {
        continue;
      }
      const content: string = typeof entry.content === 'string' ? entry.content.trim() : '';
      if (content.length === 0 || seen.has(content) || !Array.isArray(entry.codes)) {
        continue;
      }
      const codes: string[] = entry.codes
        .filter((code: string) => typeof code === 'string' && code.trim().length > 0)
        .map((code: string) => code.trim().toLowerCase());
      if (codes.length === 0) {
        continue;
      }
      const updatedAt: number = typeof entry.updatedAt === 'number' && entry.updatedAt > 0
        ? Math.round(entry.updatedAt) : Date.now();
      seen.add(content);
      entries.push({ codes: codes, content: content, keep: entry.keep === true, updatedAt: updatedAt });
    }
    return entries;
  }

  private static applyPhrases(context: common.Context, dir: string, overwrite: boolean): number {
    const backup: PhrasesBackup | undefined =
      UserDataBackup.readJson<PhrasesBackup>(`${dir}/phrases.json`);
    const entries: PhraseBackupEntry[] = UserDataBackup.validPhrases(backup);
    if (entries.length === 0) {
      return 0;
    }
    const path: string = RimeEngine.phraseFile(context);
    const merged: PhraseBackupEntry[] = overwrite ? [] : UserDataBackup.readPhraseFile(path);
    const known: Set<string> = new Set<string>();
    for (const item of merged) {
      known.add(item.content);
    }
    let added: number = 0;
    for (const entry of entries) {
      if (known.has(entry.content)) {
        continue;
      }
      known.add(entry.content);
      merged.push(entry);
      added++;
    }
    UserDataBackup.writePhraseFile(path, merged);
    return overwrite ? merged.length : added;
  }

  // ---- 自造词 ----
  // LevelDB 一个方案一个目录（如 pinyin.userdb），整套替换才不会混用两份 MANIFEST。
  // zip 内位置与 Android 相同：user_dict/rime/<unit>/<文件>。
  private static userDictUnits(root: string): string[] {
    const units: string[] = [];
    let names: string[] = [];
    try {
      if (!fs.accessSync(root)) {
        return units;
      }
      names = fs.listFileSync(root);
    } catch (error) {
      return units;
    }
    for (const name of names) {
      if (name.indexOf('.userdb') < 0 || !UserDataBackup.isSafeSegment(name)) {
        continue;
      }
      try {
        if (fs.statSync(`${root}/${name}`).isDirectory()) {
          units.push(name);
        }
      } catch (error) {
        hilog.error(DOMAIN, TAG, 'stat %{public}s failed: %{public}s', name, `${error}`);
      }
    }
    return units;
  }

  private static isSafeSegment(name: string): boolean {
    if (name.length === 0 || name.indexOf('/') >= 0) {
      return false;
    }
    for (const ch of name) {
      const code: number = ch.charCodeAt(0);
      const isAlpha: boolean = (code >= 97 && code <= 122) || (code >= 65 && code <= 90);
      const isDigit: boolean = code >= 48 && code <= 57;
      if (!isAlpha && !isDigit && ch !== '.' && ch !== '_' && ch !== '-') {
        return false;
      }
    }
    return true;
  }

  private static copyOutUserDict(context: common.Context, dir: string): void {
    const source: string = RimeEngine.userDataDir(context);
    const units: string[] = UserDataBackup.userDictUnits(source);
    if (units.length === 0) {
      return;
    }
    const dest: string = `${dir}/${USER_DICT_DIR}`;
    UserDataBackup.ensureDir(dest);
    for (const unit of units) {
      UserDataBackup.copyTree(`${source}/${unit}`, `${dest}/${unit}`);
    }
  }

  private static copyTree(sourceDir: string, destDir: string): void {
    UserDataBackup.ensureDir(destDir);
    for (const name of fs.listFileSync(sourceDir)) {
      const source: string = `${sourceDir}/${name}`;
      if (fs.statSync(source).isDirectory()) {
        UserDataBackup.copyTree(source, `${destDir}/${name}`);
      } else if (UserDataBackup.isSafeSegment(name)) {
        UserDataBackup.copyFile(source, `${destDir}/${name}`);
      } else {
        hilog.error(DOMAIN, TAG, 'skip unexpected user dict file: %{public}s', name);
      }
    }
  }

  private static applyUserDict(context: common.Context, dir: string, overwrite: boolean): number {
    const sourceRoot: string = `${dir}/${USER_DICT_DIR}`;
    const units: string[] = UserDataBackup.userDictUnits(sourceRoot);
    if (units.length === 0) {
      return 0;
    }
    const destRoot: string = RimeEngine.userDataDir(context);
    // 暂存目录是 rime/user 的同级，整套解完之后才改名进位：
    // 拷贝中途失败（磁盘满、进程被杀）时本机词库还是原样，不会留下半截 LevelDB
    const stageRoot: string = `${destRoot}_stage`;
    UserDataBackup.ensureDir(destRoot);
    UserDataBackup.removePath(stageRoot);
    UserDataBackup.ensureDir(stageRoot);
    try {
      for (const unit of units) {
        UserDataBackup.copyTree(`${sourceRoot}/${unit}`, `${stageRoot}/${unit}`);
      }
      if (overwrite) {
        for (const local of UserDataBackup.userDictUnits(destRoot)) {
          UserDataBackup.removePath(`${destRoot}/${local}`);
        }
      }
      for (const unit of units) {
        const dest: string = `${destRoot}/${unit}`;
        // 合并导入也是整套替换同名方案的用户词，半新半旧的 LevelDB 不可用
        UserDataBackup.removePath(dest);
        try {
          fs.renameSync(`${stageRoot}/${unit}`, dest);
        } catch (error) {
          UserDataBackup.copyTree(`${stageRoot}/${unit}`, dest);
        }
      }
    } finally {
      UserDataBackup.removePath(stageRoot);
    }
    return units.length;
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
    if (id === MODULE_PHRASES) {
      const backup: PhrasesBackup | undefined =
        UserDataBackup.readJson<PhrasesBackup>(`${dir}/phrases.json`);
      return UserDataBackup.validPhrases(backup).length;
    }
    if (id === MODULE_USER_DICT) {
      return UserDataBackup.userDictUnits(`${dir}/${USER_DICT_DIR}`).length;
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