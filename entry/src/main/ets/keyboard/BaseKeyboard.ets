import { inputMethodEngine } from '@kit.IMEKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { RimeContextInfo } from 'libyuyanrime.so';
import { RimeEngine } from '../core/RimeEngine';
import { Settings } from '../core/Settings';
import { EnglishShift } from './EnglishShift';
import { CandidateSource, KEY_CODE_BACKSPACE, KEY_CODE_RETURN, KEY_CODE_SPACE, LayoutMode } from './KeyboardTypes';
import { CANDIDATE_PANEL_BATCH } from './PanelMetrics';

const DOMAIN: number = 0x3200;
const TAG: string = 'YYIRime';

// 面板内自托管输入（如键盘内编辑常用语）的输出目标：
// 设置后所有上屏文本改投递到这里，不再进入目标应用的输入框
export interface TextSink {
  insert(text: string): void;
  deleteBackward(count: number): void;
}

// 所有键盘布局的公共基类：负责与 Rime 引擎、输入框客户端交互并应用设置项。
// 具体布局（全键/九键/双拼/手写/笔画/数字…）只需实现方案名与预编辑差异
export abstract class BaseKeyboard {
  layout: LayoutMode = LayoutMode.QWERTY;
  englishMode: boolean = false;
  composition: string = '';
  candidates: string[] = [];
  candidateComments: string[] = [];
  pageNo: number = 0;
  pageSize: number = 9;
  isLastPage: boolean = true;
  // 候选栏内容与来源一致，点击时据此决定是走引擎选词还是直接上屏
  candidateSource: CandidateSource = CandidateSource.ENGINE;
  // 展开候选面板时按整屏容量取候选；0 表示仍用设置里的每页条数
  expandPageSize: number = 0;

  private client: inputMethodEngine.InputClient | undefined = undefined;
  private controller: inputMethodEngine.KeyboardController | undefined = undefined;
  private pendingAssociation: string = '';
  private sink: TextSink | undefined = undefined;
  // 页面持有的英文大小写状态机，与键面共用同一实例，提交后由这里复位临时 Shift
  private shift: EnglishShift = new EnglishShift();

  constructor(layout: LayoutMode) {
    this.layout = layout;
  }

  setEnglishShift(shift: EnglishShift): void {
    this.shift = shift;
  }

  // ---- 子类实现 ----

  // 中文方案 id，英文统一走 english 方案
  protected abstract chineseSchemaId(): string;

  // 预编辑区显示文本，九键需要把字母编码换成数字
  displayComposition(preedit: string): string {
    return preedit;
  }

  // 候选栏上方的预览文本
  previewText(): string {
    return this.composition;
  }

  // 九键左栏候选项点击，行号对应左栏列表；非九键布局忽略
  onLeftItem(index: number): void {
  }

  // 九键数字格，非九键布局忽略
  onGrid(index: number): void {
  }

  // 左栏拼音列表与当前编码，供面板展示
  pinyinList(): string[] {
    return [];
  }

  pinyinCode(): string {
    return '';
  }

  // 刷新后同步布局相关的派生状态
  protected afterRefresh(preedit: string): void {
  }

  // ---- 会话 ----

  attach(client: inputMethodEngine.InputClient | undefined,
    controller: inputMethodEngine.KeyboardController | undefined): void {
    if (client !== undefined) {
      this.client = client;
    }
    if (controller !== undefined) {
      this.controller = controller;
    }
  }

  // ---- 设置与引擎 ----

  // Settings.LAYOUT_* 与 LayoutMode 同值，未知 id 回落到全拼全键
  static modeOf(layout: number): LayoutMode {
    if (layout === Settings.LAYOUT_T9) {
      return LayoutMode.T9;
    }
    if (layout === Settings.LAYOUT_DOUBLE) {
      return LayoutMode.DOUBLE;
    }
    if (layout === Settings.LAYOUT_LX17) {
      return LayoutMode.LX17;
    }
    if (layout === Settings.LAYOUT_STROKE) {
      return LayoutMode.STROKE;
    }
    return LayoutMode.QWERTY;
  }

  // 布局与语言变化由页面持有并重建键盘，这里只负责把设置读进引擎
  loadSettings(): void {
    // 英文是临时态，始终使用全键，切回中文时恢复偏好布局
    const preferred: LayoutMode = BaseKeyboard.modeOf(Settings.getLayout());
    this.layout = this.englishMode ? LayoutMode.QWERTY : preferred;
    hilog.info(DOMAIN, TAG, 'keyboard layout=%{public}d pageSize=%{public}d',
      this.layout, Settings.getPageSize());
    this.applyEngineSettings();
  }

  applyEngineSettings(): void {
    if (!RimeEngine.isPrepared()) {
      return;
    }
    this.applyPageSize();
    RimeEngine.ensureSchema(this.schemaId());
    RimeEngine.setOption('ascii_mode', false);
    RimeEngine.setOption('traditionalization', Settings.getTraditional());
    RimeEngine.setOption('extended_charset', Settings.getExtendedCharset());
    RimeEngine.setOption('emoji', Settings.getShowEmoji());
    RimeEngine.setOption('yuyan_date', Settings.getAssociationDate());
  }

  // 展开面板用整屏容量当页大小，一屏即一页；收起后回到设置值，候选栏的翻页语义不变
  private applyPageSize(): void {
    if (!RimeEngine.isPrepared()) {
      return;
    }
    RimeEngine.setPageSize(this.expandPageSize > 0 ? this.expandPageSize : Settings.getPageSize());
  }

  // 展开面板一屏放不下：先把引擎每页扩到一批候选，滚到底再由 growCandidatePanel 续取
  openCandidatePanel(): void {
    this.expandPageSize = Math.max(CANDIDATE_PANEL_BATCH, Settings.getPageSize());
    this.applyPageSize();
    this.refresh();
  }

  // 继续扩大引擎页，已取到的候选仍在前，绝对下标不变
  growCandidatePanel(): void {
    if (this.expandPageSize === 0) {
      return;
    }
    this.expandPageSize += CANDIDATE_PANEL_BATCH;
    this.applyPageSize();
    this.refresh();
  }

  closeCandidatePanel(): void {
    if (this.expandPageSize === 0) {
      return;
    }
    this.expandPageSize = 0;
    this.applyPageSize();
    this.refresh();
  }

  private schemaId(): string {
    return this.englishMode ? 'english' : this.chineseSchemaId();
  }

  // 英文候选 / 预编辑 / 上屏文本跟随 Shift：锁定全大写，临时 Shift 首字母大写，其余小写；
  private toCandidateCase(text: string): string {
    if (!this.englishMode) {
      return text;
    }
    return this.shift.applyCase(text);
  }

  refresh(): void {
    const context: RimeContextInfo | undefined = RimeEngine.getContext();
    const preedit: string = context === undefined ? '' : context.composition;
    this.composition = this.englishMode ? this.toCandidateCase(preedit) : this.displayComposition(preedit);
    const rawCandidates: string[] = context === undefined ? [] : context.candidates;
    this.candidates = rawCandidates.map((text: string): string => this.toCandidateCase(text));
    this.candidateComments = context === undefined ? [] : context.comments;
    this.isLastPage = context === undefined ? true : context.isLastPage;
    this.pageNo = context === undefined ? 0 : context.pageNo;
    this.pageSize = context === undefined ? this.pageSize : context.pageSize;
    this.afterRefresh(preedit);
    this.refreshAssociations();
  }

  // 选词上屏后引擎候选已经空了，联想词得单独查；还在编码中就不能占候选栏
  private refreshAssociations(): void {
    this.candidateSource = CandidateSource.ENGINE;
    const word: string = this.pendingAssociation;
    this.pendingAssociation = '';
    const hasEngineCandidates: boolean = this.candidates.length > 0 || this.composition.length > 0;
    if (word.length === 0 || hasEngineCandidates || this.englishMode || !Settings.getChineseThink()) {
      return;
    }
    try {
      const words: string[] = RimeEngine.associates(word);
      if (words.length === 0) {
        return;
      }
      this.showOwnCandidates(words);
      this.candidateSource = CandidateSource.ASSOCIATE;
    } catch (error) {
      hilog.error(DOMAIN, TAG, 'fetch associates failed: %{public}s', `${error}`);
    }
  }

  // 非引擎候选统一走这里：不分页，注释留空
  private showOwnCandidates(values: string[]): void {
    this.candidates = values;
    this.candidateComments = [];
    this.pageNo = 0;
    this.isLastPage = true;
  }

  // ---- 输出目标 ----

  // 键盘内编辑时由页面接管上屏，避免文字漏到目标应用
  setTextSink(sink: TextSink | undefined): void {
    this.sink = sink === undefined ? undefined : sink;
  }

  protected output(text: string): void {
    if (this.sink !== undefined) {
      this.sink.insert(text);
      return;
    }
    this.inputClient()?.insertText(text);
  }

  protected erase(count: number): void {
    if (this.sink !== undefined) {
      this.sink.deleteBackward(count);
      return;
    }
    this.inputClient()?.deleteForward(count);
  }

  // ---- 上屏 ----

  protected commit(): void {
    try {
      let text: string = this.toCandidateCase(RimeEngine.getCommit());
      if (text.length > 0) {
        // 英文单词自动追加空格：英文候选上屏后补一个空格
        if (this.englishMode && Settings.getAbcSpaceAuto()) {
          text = `${text} `;
        }
        this.output(text);
        this.pendingAssociation = text;
        // 单词上屏即当前词结束：临时 Shift 复位，锁定大写保持
        this.shift.endWord(this.englishMode);
      }
    } catch (error) {
      hilog.error(DOMAIN, TAG, 'commit failed: %{public}s', `${error}`);
    }
  }

  sendKey(keycode: number): void {
    // 引擎尚未就绪时 processKey 返回 false，继续走下分支会把按键当普通字符直接上屏
    if (!RimeEngine.isPrepared()) {
      return;
    }
    try {
      const handled: boolean = RimeEngine.processKey(keycode, 0);
      if (!handled) {
        if (keycode === KEY_CODE_BACKSPACE) {
          this.erase(1);
        } else if (keycode === KEY_CODE_RETURN) {
          this.output('\n');
        } else {
          this.output(String.fromCharCode(keycode));
        }
      }
      this.commit();
      this.refresh();
      // 退格把编码删空说明当前词已放弃，复位临时 Shift
      if (keycode === KEY_CODE_BACKSPACE && this.composition.length === 0 && this.candidates.length === 0) {
        this.shift.endWord(this.englishMode);
      }
    } catch (error) {
      hilog.error(DOMAIN, TAG, 'sendKey failed: %{public}s', `${error}`);
    }
  }

  // 光标左右移动一个字符：键盘内编辑（常用语草稿）没有编辑器光标接口，直接忽略
  moveCursor(dir: number): void {
    if (this.sink !== undefined) {
      return;
    }
    const client = this.inputClient();
    if (client === undefined) {
      return;
    }
    try {
      client.moveCursorSync(dir < 0
        ? inputMethodEngine.Direction.CURSOR_LEFT
        : inputMethodEngine.Direction.CURSOR_RIGHT);
    } catch (error) {
      hilog.error(DOMAIN, TAG, 'move cursor failed: %{public}s', `${error}`);
    }
  }

  insertRaw(text: string): void {
    try {
      if (this.composition.length > 0) {
        RimeEngine.clearComposition();
      }
      this.output(text);
      this.shift.endWord(this.englishMode);
      this.refresh();
    } catch (error) {
      hilog.error(DOMAIN, TAG, 'insert raw failed: %{public}s', `${error}`);
    }
  }

  selectCandidate(index: number): void {
    if (this.candidateSource === CandidateSource.ASSOCIATE) {
      this.selectAssociate(index);
      return;
    }
    try {
      if (RimeEngine.selectCandidate(this.engineIndex(index))) {
        this.commit();
        this.refresh();
      }
    } catch (error) {
      hilog.error(DOMAIN, TAG, 'select candidate failed: %{public}s', `${error}`);
    }
  }

  // 候选栏是当前页的候选，引擎按全局下标索引，需要补上页偏移
  private engineIndex(index: number): number {
    return this.pageNo * this.pageSize + index;
  }

  // 仅用户词典学来的词可删；联想/算式候选与被删后的系统词都返回 false
  isUserDictCandidate(index: number): boolean {
    if (this.candidateSource !== CandidateSource.ENGINE) {
      return false;
    }
    try {
      return RimeEngine.isUserDictCandidate(this.engineIndex(index));
    } catch (error) {
      hilog.error(DOMAIN, TAG, 'check user dict candidate failed: %{public}s', `${error}`);
      return false;
    }
  }

  deleteUserDictCandidate(index: number): boolean {
    if (this.candidateSource !== CandidateSource.ENGINE) {
      return false;
    }
    try {
      const deleted: boolean = RimeEngine.deleteUserDictCandidate(this.engineIndex(index));
      if (deleted) {
        this.refresh();
      }
      return deleted;
    } catch (error) {
      hilog.error(DOMAIN, TAG, 'delete user dict candidate failed: %{public}s', `${error}`);
      return false;
    }
  }

  // 引擎的 select_associate 只更新词频权重，上屏文本还得宿主自己插
  private selectAssociate(index: number): void {
    const word: string | undefined = this.candidates[index];
    if (word === undefined) {
      return;
    }
    try {
      RimeEngine.selectAssociate(index);
      this.output(word);
      this.pendingAssociation = word;
      this.refresh();
    } catch (error) {
      hilog.error(DOMAIN, TAG, 'select associate failed: %{public}s', `${error}`);
    }
  }

  sendSpace(): void {
    if (this.composition.length > 0 && this.candidates.length > 0) {
      this.selectCandidate(0);
    } else {
      this.sendKey(KEY_CODE_SPACE);
    }
  }

  sendReturn(): void {
    if (this.composition.length > 0) {
      this.sendKey(KEY_CODE_RETURN);
      return;
    }
    try {
      this.output('\n');
    } catch (error) {
      hilog.error(DOMAIN, TAG, 'send return failed: %{public}s', `${error}`);
    }
  }

  pageKey(keycode: number): void {
    RimeEngine.processKey(keycode, 0);
    this.refresh();
  }

  resetComposition(): void {
    RimeEngine.clearComposition();
    this.shift.endWord(this.englishMode);
    this.refresh();
  }

  hideKeyboard(): void {
    const controller = this.keyboardController();
    if (controller === undefined) {
      return;
    }
    controller.hide().catch((error: Error) => {
      hilog.error(DOMAIN, TAG, 'hide keyboard failed: %{public}s', error.message);
    });
  }

  // 面板可能晚于 inputStart 创建，客户端与控制器放在 AppStorage 兜底
  protected inputClient(): inputMethodEngine.InputClient | undefined {
    if (this.client !== undefined) {
      return this.client;
    }
    return AppStorage.get<inputMethodEngine.InputClient>('imeClient');
  }

  protected keyboardController(): inputMethodEngine.KeyboardController | undefined {
    if (this.controller !== undefined) {
      return this.controller;
    }
    return AppStorage.get<inputMethodEngine.KeyboardController>('imeController');
  }
}
