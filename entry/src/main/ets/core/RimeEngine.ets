import { common } from '@kit.AbilityKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import yuyanrime, { RimeContextInfo } from 'libyuyanrime.so';

const DOMAIN: number = 0x3200;
const TAG: string = 'YYIRime';
const DATA_VERSION: string = 'data-v1';

const RAW_DATA_FILES: string[] = [
  'build/pinyin.prism.bin',
  'build/pinyin.table.bin',
  'build/t9_pinyin.prism.bin',
  'build/double_pinyin_abc.prism.bin',
  'build/double_pinyin_flypy.prism.bin',
  'build/double_pinyin_ls17.prism.bin',
  'build/double_pinyin_mspy.prism.bin',
  'build/double_pinyin_natural.prism.bin',
  'build/double_pinyin_sogou.prism.bin',
  'build/double_pinyin_ziguang.prism.bin',
  'build/english.prism.bin',
  'build/english.table.bin',
  'build/stroke.prism.bin',
  'build/stroke.table.bin',
];

// librime 的 simplifier 只在 <shared_data_dir>/opencc/ 下找 s2t.json 与 emoji.json，
// 缺目录不报错，只是 traditionalization / emoji 选项静默失效
const RAW_OPENCC_FILES: string[] = [
  'opencc/STCharacters.txt',
  'opencc/STPhrases.txt',
  'opencc/emoji.json',
  'opencc/emoji.txt',
  'opencc/others.txt',
  'opencc/s2t.json',
];

export class RimeEngine {
  static readonly EXPRESSION_INITIAL_WINDOW: number = 64;
  static readonly EXPRESSION_MAX_WINDOW: number = 4096;
  private static started: boolean = false;
  private static sharedDir: string = '';
  private static userDir: string = '';

  // 应用进程和输入法扩展各有模块沙箱，互相看不到对方的 filesDir，
  // rime 的 user 因此建在应用级目录，常用语清理等应用侧操作才能与引擎共用同一份文件
  static appDir(context: common.Context): string {
    try {
      return context.getApplicationContext().filesDir;
    } catch (error) {
      return context.filesDir;
    }
  }

  static userDataDir(context: common.Context): string {
    return `${RimeEngine.appDir(context)}/rime/user`;
  }

  // 引擎按 codes<TAB>keep<TAB>updated_at<TAB>content 读写这份文件，并在文件 mtime 变化时重新加载
  static phraseFile(context: common.Context): string {
    return `${RimeEngine.userDataDir(context)}/yuyan_phrases.txt`;
  }

  // 旧版本的 rime 目录在模块沙箱下，个人词频与同步状态都在里面，换根目录时得搬走
  private static relocateLegacyDir(context: common.Context, root: string): void {
    const legacy: string = `${context.filesDir}/rime`;
    const target: string = `${root}/rime`;
    if (legacy === target) {
      return;
    }
    for (const name of ['user', 'shared']) {
      const from: string = `${legacy}/${name}`;
      const to: string = `${target}/${name}`;
      try {
        if (!fs.accessSync(from) || fs.accessSync(to)) {
          continue;
        }
        RimeEngine.copyTree(from, to);
        hilog.info(DOMAIN, TAG, 'rime %{public}s dir moved to %{public}s', name, to);
      } catch (error) {
        hilog.error(DOMAIN, TAG, 'move rime %{public}s dir failed: %{public}s', name, `${error}`);
      }
    }
  }

  private static copyTree(from: string, to: string): void {
    fs.mkdirSync(to, true);
    for (const name of fs.listFileSync(from)) {
      const src: string = `${from}/${name}`;
      const dst: string = `${to}/${name}`;
      if (fs.statSync(src).isDirectory()) {
        RimeEngine.copyTree(src, dst);
      } else {
        fs.copyFileSync(src, dst);
      }
    }
  }

  static prepare(context: common.Context): boolean {
    if (RimeEngine.started) {
      return true;
    }
    const root: string = RimeEngine.appDir(context);
    RimeEngine.relocateLegacyDir(context, root);
    RimeEngine.sharedDir = `${root}/rime/shared`;
    RimeEngine.userDir = `${root}/rime/user`;
    try {
      RimeEngine.ensureData(context);
    } catch (error) {
      hilog.error(DOMAIN, TAG, 'ensure rime data failed: %{public}s', `${error}`);
      return false;
    }
    try {
      RimeEngine.started = yuyanrime.startup(RimeEngine.userDir, RimeEngine.sharedDir, false);
    } catch (error) {
      hilog.error(DOMAIN, TAG, 'rime startup failed: %{public}s', `${error}`);
      RimeEngine.started = false;
    }
    if (RimeEngine.started) {
      RimeEngine.ensureSchema('pinyin');
    }
    AppStorage.setOrCreate('rimeReady', RimeEngine.started);
    return RimeEngine.started;
  }

  static isPrepared(): boolean {
    return RimeEngine.started;
  }

  static shutdown(): void {
    try {
      yuyanrime.shutdown();
    } catch (error) {
      hilog.error(DOMAIN, TAG, 'rime shutdown failed: %{public}s', `${error}`);
    }
    RimeEngine.started = false;
    AppStorage.setOrCreate('rimeReady', false);
  }

  // 隐私开关可随时下发，无需重建引擎
  static setPrivacyMode(enabled: boolean): boolean {
    try {
      return yuyanrime.setPrivacyMode(enabled);
    } catch (error) {
      hilog.error(DOMAIN, TAG, 'set privacy mode failed: %{public}s', `${error}`);
      return false;
    }
  }

  static clearPhrases(): boolean {
    try {
      return yuyanrime.clearPhrases();
    } catch (error) {
      hilog.error(DOMAIN, TAG, 'clear phrases failed: %{public}s', `${error}`);
      return false;
    }
  }

  static ensureSchema(schemaId: string): boolean {
    try {
      if (yuyanrime.getCurrentSchema() === schemaId) {
        return true;
      }
      return yuyanrime.selectSchema(schemaId);
    } catch (error) {
      hilog.error(DOMAIN, TAG, 'ensure schema failed: %{public}s', `${error}`);
      return false;
    }
  }

  private static ensureDir(path: string): void {
    if (fs.accessSync(path)) {
      return;
    }
    try {
      fs.mkdirSync(path, true);
    } catch (error) {
      // 递归创建在部分场景会误报 File exists，目录确实存在时忽略
      if (!fs.accessSync(path)) {
        throw new Error(`mkdir failed: ${path}, ${error}`);
      }
    }
  }

  private static ensureData(context: common.Context): void {
    RimeEngine.ensureDir(`${RimeEngine.sharedDir}/build`);
    RimeEngine.ensureDir(`${RimeEngine.sharedDir}/opencc`);
    RimeEngine.ensureDir(RimeEngine.userDir);
    // 放在词库版本判断之前：历史版本从未带过 OpenCC，已标记 data-v0 的安装也要补齐，
    // 而按单个文件存在与否复制可以避免为此重拷上百兆的 build/*.bin
    for (const name of RAW_OPENCC_FILES) {
      const targetPath = `${RimeEngine.sharedDir}/${name}`;
      if (!fs.accessSync(targetPath)) {
        RimeEngine.copyRawFile(context, `rime/${name}`, targetPath);
      }
    }
    if (RimeEngine.readMarker() === DATA_VERSION) {
      return;
    }

    for (const name of RAW_DATA_FILES) {
      RimeEngine.copyRawFile(context, `rime/${name}`, `${RimeEngine.sharedDir}/${name}`);
    }
    RimeEngine.writeMarker();
  }

  private static readMarker(): string {
    const markerPath = `${RimeEngine.sharedDir}/.data_version`;
    if (!fs.accessSync(markerPath)) {
      return '';
    }
    return fs.readTextSync(markerPath);
  }

  private static writeMarker(): void {
    const markerPath = `${RimeEngine.sharedDir}/.data_version`;
    const file = fs.openSync(markerPath, fs.OpenMode.CREATE | fs.OpenMode.READ_WRITE | fs.OpenMode.TRUNC);
    try {
      fs.writeSync(file.fd, DATA_VERSION);
    } finally {
      fs.closeSync(file);
    }
  }

  private static copyRawFile(context: common.Context, rawPath: string, targetPath: string): void {
    const content: Uint8Array = context.resourceManager.getRawFileContentSync(rawPath);
    const file = fs.openSync(targetPath, fs.OpenMode.CREATE | fs.OpenMode.READ_WRITE | fs.OpenMode.TRUNC);
    try {
      fs.writeSync(file.fd, content.buffer as ArrayBuffer);
    } finally {
      fs.closeSync(file);
    }
  }

  static processKey(keycode: number, mask: number): boolean {
    return yuyanrime.processKey(keycode, mask);
  }

  static getCommit(): string {
    const text: string | null = yuyanrime.getCommit();
    return text === null ? '' : text;
  }

  static getContext(): RimeContextInfo | undefined {
    const context: RimeContextInfo | null = yuyanrime.getContext();
    return context === null ? undefined : context;
  }

  static selectCandidate(index: number): boolean {
    return yuyanrime.selectCandidate(index);
  }

  // 只有用户词典里学来的词才允许删除，系统词库中的词返回 false
  static isUserDictCandidate(index: number): boolean {
    return yuyanrime.isUserDictCandidate(index);
  }

  static deleteUserDictCandidate(index: number): boolean {
    return yuyanrime.deleteCandidate(index);
  }

  static associates(word: string): string[] {
    return yuyanrime.getAssociateList(word);
  }

  static selectAssociate(index: number): boolean {
    return yuyanrime.selectAssociate(index);
  }

  static clearComposition(): void {
    yuyanrime.clearComposition();
  }

  static setOption(name: string, value: boolean): void {
    yuyanrime.setOption(name, value);
  }

  static setPageSize(pageSize: number): void {
    yuyanrime.setPageSize(pageSize);
  }

  static pinyins(): string[] {
    const raw: string = yuyanrime.getRimePinyins();
    return raw.split('\n').filter(s => s.length > 0);
  }

  static selectPinyin(index: number): boolean {
    return yuyanrime.selectRimePinyin(index);
  }

  // 算式候选：返回 null 表示算式顶到了窗口左边界，需要按更大的窗口重取；
  // 空数组表示窗口里没有算式
  static expressionCandidates(text: string, window: number): string[] | null {
    const raw: string = yuyanrime.getYuyanExpressionCandidates(text, window);
    if (raw === '2') {
      return null;
    }
    if (!raw.startsWith('1\n')) {
      return [];
    }
    return raw.substring(2).split('\n').filter((line: string) => line.length > 0);
  }

  static nextExpressionWindow(window: number): number {
    return Math.min(window * 4, RimeEngine.EXPRESSION_MAX_WINDOW);
  }
}
