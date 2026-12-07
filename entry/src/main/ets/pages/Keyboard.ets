import { InputMethodExtensionContext, inputMethod, inputMethodEngine, InputMethodSubtype } from '@kit.IMEKit';
import { abilityAccessCtrl, bundleManager, common, Permissions, Want } from '@kit.AbilityKit';
import { BusinessError, pasteboard } from '@kit.BasicServicesKit';
import { display } from '@kit.ArkUI';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { RimeEngine } from '../core/RimeEngine';
import { Settings } from '../core/Settings';
import { PrivacyManager } from '../core/PrivacyMode';
import { ShortcutItem, Shortcuts } from '../core/Shortcuts';
import { ClipboardItem, Clipboard } from '../core/Clipboard';
import { Recents } from '../core/Recents';
import { BaseKeyboard, TextSink } from '../keyboard/BaseKeyboard';
import {
  CandidateCell,
  CandidateSource,
  KeyboardCommand,
  KEY_CODE_APOSTROPHE,
  KEY_CODE_BACKSPACE,
  KEY_CODE_COMMA,
  KEY_CODE_PAGE_DOWN,
  KEY_CODE_PAGE_UP,
  KEY_CODE_PERIOD,
  KeyChoices,
  LayoutMode,
  PanelMode
} from '../keyboard/KeyboardTypes';
import {
  EMOJI_COMMON,
  EMOJI_GROUPS,
  GridGroup,
  NUM_PUNCTUATIONS,
  NUM_ROWS,
  QWERTY_CHOICES,
  QWERTY_ROW_BOTTOM,
  QWERTY_ROW_MIDDLE,
  QWERTY_ROW_TOP,
  SYMBOL_COMMON,
  SYMBOL_GROUPS,
  T9_CHOICES,
  T9_DIGITS,
  T9_INITIAL,
  T9_LETTERS,
  T9_PUNCTUATIONS,
  T9_ROWS
} from '../keyboard/KeyMaps';
import {
  ACCENT_COLOR,
  CATEGORY_ACTIVE,
  CATEGORY_BG,
  CATEGORY_TEXT,
  EMOJI_PANEL_BG,
  FUNCTION_BG,
  KEY_BG,
  KEY_COLOR,
  KEY_PRESSED,
  PANEL_BG,
  SIDE_KEY_BG,
  SUB_COLOR,
  SYMBOL_PANEL_BG
} from '../keyboard/KeyboardTheme';
import { QwertyKeyboard } from '../keyboard/QwertyKeyboard';
import { T9Keyboard } from '../keyboard/T9Keyboard';
import {
  CANDIDATE_PANEL_COLUMNS,
  CANDIDATE_PANEL_ROWS,
  CANDIDATE_PANEL_SIDE_WIDTH,
  EDITOR_STRIP_HEIGHT_VP,
  PANEL_BASE_HEIGHT_VP
} from '../keyboard/PanelMetrics';

const DOMAIN: number = 0x3200;
const TAG: string = 'YYIRime';
const PERMISSION_PASTEBOARD: Permissions = 'ohos.permission.READ_PASTEBOARD';
const EDITOR_FIELD_CONTENT: number = 0;
const EDITOR_FIELD_CODE: number = 1;
// 编码长度上限，与 iOS 一致
const EDITOR_CODE_MAX_LENGTH: number = 30;
// 中英切换键里非当前语言的字符色，对齐 iOS YYIKeyButton 的 #5D5D5D
const LANG_DIM_COLOR: string = '#5D5D5D';

// 键盘内编辑时把上屏接到草稿，文字只进当前字段，不会漏到目标应用
class EditorSink implements TextSink {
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

// 键盘面板只负责渲染与手势/气泡，输入逻辑按布局委托给 BaseKeyboard 子类，
// 按键通过 KeyboardCommand 命令字符串回传，新增布局无需改页面
@Entry
@Component
struct Keyboard {
  @State candidates: string[] = [];
  // 候选是否来自引擎：联想词没有可翻页的引擎候选，不显示展开入口
  @State candidatesFromEngine: boolean = true;
  // 展开候选面板：候选铺满候选栏与键盘区域
  @State candidatesExpanded: boolean = false;
  @State expandGridWidth: number = 0;
  @State expandGridHeight: number = 0;
  @State composition: string = '';
  // 预览栏文本由 @State 驱动：直接调方法读非响应式的 keyboard 对象不会触发刷新
  @State preview: string = '';
  @State englishMode: boolean = false;
  // 英文大小写：shiftOn 为临时大写态（打一个字母后自动复位），shiftLock 为双击锁定的大写
  @State shiftOn: boolean = false;
  @State shiftLock: boolean = false;
  @State isLastPage: boolean = true;
  @State pageNo: number = 0;
  @State layoutMode: LayoutMode = LayoutMode.QWERTY;
  @State panelMode: PanelMode = PanelMode.LETTERS;
  @State pinyinList: string[] = [];
  @State pinyinCode: string = '';
  @State shortcutList: ShortcutItem[] = [];
  // 常用语编辑：键盘输出改投到当前字段，避免文字漏到目标应用
  @State shortcutEditing: boolean = false;
  // origin 为空表示新建；编辑保存时按内容寻址做删旧加新
  @State editorOrigin: string = '';
  @State editorCodes: string = '';
  @State editorContent: string = '';
  // 内容框光标（UTF-16 下标），插入/删除与点击定位都围绕它进行
  @State editorCursor: number = 0;
  @State editorField: number = EDITOR_FIELD_CONTENT;
  @State clipboardList: ClipboardItem[] = [];
  @State pasteboardGranted: boolean = false;
  @State incognito: boolean = false;
  // 符号/表情面板：底部横向分类 + 分类内纵向滚动网格（与 iOS 一致）
  @State symbolGroups: GridGroup[] = [];
  @State symbolCategory: number = 0;
  @State symbolLocked: boolean = false;
  @State symbolGridHeight: number = 0;
  @State emojiGroups: GridGroup[] = [];
  @State emojiCategory: number = 0;
  @State emojiGridWidth: number = 0;
  @State emojiGridHeight: number = 0;
  @State symbolPressedIndex: number = -1;
  @State emojiPressedIndex: number = -1;
  @State expandPressedIndex: number = -1;
  // 展开候选网格的内容高度，上翻/下翻与自动续取据此判断是否到底
  @State expandContentHeight: number = 0;
  // 展开期间的编码快照：编码变化说明候选换了一批，网格回到顶部
  private expandComposition: string = '';
  // 续取候选后待执行的一屏滚动，等内容高度测量更新后再滚，避免滚动范围还是旧的
  private pendingGrowScroll: boolean = false;
  // 续取一批候选尚未排版完成，避免滚动事件连续触发重复续取
  private loadingMore: boolean = false;
  @State pressedKey: string = '';
  @State sideKeyPressed: string = '';
  private keyBubbleOn: boolean = true;
  @State bubbleVisible: boolean = false;
  @State bubbleLabel: string = '';
  @State bubbleX: number = 0;
  @State bubbleY: number = 0;
  @State choiceVisible: boolean = false;
  @State choiceChars: string[] = [];
  @State choiceIndex: number = 0;
  @State panelWidth: number = 360;
  @State candidateFontSize: number = Settings.DEFAULT_CANDIDATE_FONT_SIZE;
  private panelTop: number = 0;
  @StorageProp('rimeReady') @Watch('onEngineReady') rimeReady: boolean = false;
  @StorageProp('yuyanLayout') @Watch('onLayoutChanged') activeLayout: number = -1;
  private keyboard: BaseKeyboard = new QwertyKeyboard();
  // 进入编辑前的中/英状态，退出或切回内容字段时还原
  private englishBeforeEditor: boolean = false;
  // 编码是否由用户手动改过；NO 时内容变化自动预览引擎派生的默认码
  private codeEditedByUser: boolean = false;
  // 英文最近输入的文本尾部，用于自动首字母大写判断句首
  private englishTail: string = '';
  // 内容框横向滚动器与可视宽度（vp），用于让光标始终可见
  private contentScroller: Scroller = new Scroller();
  private contentFieldWidth: number = 0;
  private pressTimer: number = -1;
  private pressStartX: number = 0;
  private pressStartY: number = 0;
  private pressKeyX: number = 0;
  private pressKeyY: number = 0;
  private pressKeyW: number = 48;
  private pressMoved: boolean = false;
  private pressLong: boolean = false;
  private pressChoices: string[] = [];
  private pressInitial: number = 0;
  private pressCommand: string = '';
  // 删除键长按连删：按住 400ms 后每 50ms 删一次
  private deleteHoldTimer: number = -1;
  private deleteRepeatTimer: number = -1;
  private deleteRepeating: boolean = false;
  private symbolScroller: Scroller = new Scroller();
  private emojiScroller: Scroller = new Scroller();
  private expandScroller: Scroller = new Scroller();
  // 符号/数字/表情之间的切换栈，对应 iOS 的 _keyboardRecoderArray：返回键回到上一个键盘
  private panelHistory: PanelMode[] = [];
  private settingsListener: () => void = () => {};
  private pasteboardListener: () => void = () => {};
  private pasteboardWatching: boolean = false;
  private controller: inputMethodEngine.KeyboardController | undefined = undefined;
  private client: inputMethodEngine.InputClient | undefined = undefined;
  private ability: inputMethodEngine.InputMethodAbility = inputMethodEngine.getInputMethodAbility();
  private inputStartHandler: (controller: inputMethodEngine.KeyboardController,
    client: inputMethodEngine.InputClient) => void = () => {};

  aboutToAppear(): void {
    Recents.init(this.getUIContext().getHostContext() as common.Context);
    this.reloadGrids();
    this.loadSettings();
    this.inputStartHandler = (controller: inputMethodEngine.KeyboardController,
      client: inputMethodEngine.InputClient) => {
      // 新输入会话不继承上一次的草稿重定向，避免把文字吞进面板
      this.exitShortcutEditor();
      // 换输入框也不带着展开候选面板，回到键盘再收
      this.closeCandidatePanel();
      this.controller = controller;
      this.client = client;
      this.loadSettings();
      // 新会话清空英文大小写临时态，按自动大写设置回到句首状态
      this.resetShiftState();
    };
    this.ability.on('inputStart', this.inputStartHandler);
    this.settingsListener = () => {
      this.loadSettings();
    };
    Settings.addListener(this.settingsListener);
  }

  aboutToDisappear(): void {
    this.ability.off('inputStart', this.inputStartHandler);
    Settings.removeListener(this.settingsListener);
    if (this.pressTimer >= 0) {
      clearTimeout(this.pressTimer);
      this.pressTimer = -1;
    }
    this.stopDeleteRepeat();
    this.stopPasteboardWatch();
  }

  private loadSettings(): void {
    const context: common.Context = this.getUIContext().getHostContext() as common.Context;
    Settings.init(context);
    PrivacyManager.init(context);
    this.incognito = PrivacyManager.isIncognito();
    if (this.incognito) {
      this.stopPasteboardWatch();
    }
    this.checkPasteboardPermission();
    this.candidateFontSize = Settings.getCandidateFontSize();
    this.keyBubbleOn = Settings.getKeyBubble();
    // 英文是临时态，面板始终按全键渲染，避免与英文 schema 不一致
    this.layoutMode = !this.englishMode && Settings.getLayout() === Settings.LAYOUT_T9
      ? LayoutMode.T9 : LayoutMode.QWERTY;
    hilog.info(DOMAIN, TAG, 'keyboard layout=%{public}d pageSize=%{public}d',
      this.layoutMode, Settings.getPageSize());
    this.ensureKeyboard();
  }

  // 布局/语言变化时清空组合再切换实例，避免九键拼音残留在全键上
  private reloadKeyboard(): void {
    if (RimeEngine.isPrepared()) {
      RimeEngine.clearComposition();
    }
    this.ensureKeyboard();
  }

  private ensureKeyboard(): void {
    const wantT9: boolean = !this.englishMode && this.layoutMode === LayoutMode.T9;
    const currentT9: boolean = this.keyboard instanceof T9Keyboard;
    if (wantT9 !== currentT9) {
      this.keyboard = wantT9 ? new T9Keyboard() : new QwertyKeyboard();
    }
    this.keyboard.englishMode = this.englishMode;
    this.keyboard.attach(this.client, this.controller);
    if (this.shortcutEditing) {
      this.keyboard.setTextSink(this.makeSink());
    }
    this.keyboard.loadSettings();
    this.keyboard.layout = this.englishMode ? LayoutMode.QWERTY : this.layoutMode;
    // 布局/会话变化后重读引擎上下文，等价于旧实现里的 refresh()
    this.keyboard.refresh();
    this.syncFromKeyboard();
  }

  private syncFromKeyboard(): void {
    const keyboard: BaseKeyboard = this.keyboard;
    this.composition = keyboard.composition;
    this.candidates = keyboard.candidates.slice();
    this.candidatesFromEngine = keyboard.candidateSource === CandidateSource.ENGINE;
    this.pageNo = keyboard.pageNo;
    this.isLastPage = keyboard.isLastPage;
    this.pinyinList = keyboard.pinyinList().slice();
    this.pinyinCode = keyboard.pinyinCode();
    this.preview = keyboard.previewText();
    if (this.candidatesExpanded && this.candidates.length === 0) {
      this.closeCandidatePanel();
    }
    // 编码变了说明候选换了一批，网格回到顶部
    if (this.candidatesExpanded && this.composition !== this.expandComposition) {
      this.expandComposition = this.composition;
      this.pendingGrowScroll = false;
      this.loadingMore = false;
      this.scrollExpandToTop();
    }
  }

  // ---- 展开候选面板 ----
  // 展开时先向引擎取一批候选，滚到底再续取，翻页靠滚动
  private toggleCandidatePanel(): void {
    if (this.candidatesExpanded) {
      this.closeCandidatePanel();
      return;
    }
    this.candidatesExpanded = true;
    this.expandComposition = '';
    this.expandContentHeight = 0;
    this.pendingGrowScroll = false;
    this.loadingMore = false;
    this.keyboard.openCandidatePanel();
    this.syncFromKeyboard();
  }

  private closeCandidatePanel(): void {
    if (!this.candidatesExpanded) {
      return;
    }
    this.candidatesExpanded = false;
    this.expandComposition = '';
    this.expandContentHeight = 0;
    this.pendingGrowScroll = false;
    this.loadingMore = false;
    this.keyboard.closeCandidatePanel();
    this.syncFromKeyboard();
  }

  // 展开面板：上一屏/下一屏滚动，滚到底还有候选就向引擎续取一批
  private pageCandidates(keycode: number): void {
    if (!this.candidatesExpanded) {
      return;
    }
    const viewport: number = this.expandViewportHeight();
    if (keycode === KEY_CODE_PAGE_UP) {
      this.expandScroller.scrollBy(0, -viewport);
      return;
    }
    // 绝对位置一律直接问 Scroller，避免状态滞后导致按钮失效
    const remaining: number = this.expandLoadedHeight() - viewport - this.expandOffsetY();
    if (remaining > 0.5) {
      this.expandScroller.scrollBy(0, viewport);
      return;
    }
    if (!this.isLastPage) {
      this.loadMoreCandidates();
      // 新一批候选要等布局完成、内容高度更新后再滚，否则滚动范围还是旧的，会停在原位
      this.pendingGrowScroll = true;
      setTimeout(() => {
        this.flushPendingGrowScroll();
      }, 50);
    }
  }

  // 向引擎续取一批候选：下翻键到底或滑到接近底部都走这里
  private loadMoreCandidates(): void {
    if (!this.candidatesExpanded || this.isLastPage || this.loadingMore) {
      return;
    }
    this.loadingMore = true;
    this.keyboard.growCandidatePanel();
    this.syncFromKeyboard();
    // 排版完成后会在内容高度变化时解除，这里只是兜底
    setTimeout(() => {
      this.loadingMore = false;
    }, 300);
  }

  // 滑到离底部不到一行时自动续取，候选才能一路滑下去
  private maybeLoadMoreCandidates(): void {
    if (!this.candidatesExpanded || this.isLastPage || this.loadingMore) {
      return;
    }
    const bottom: number = this.expandOffsetY() + this.expandViewportHeight();
    if (bottom < this.expandLoadedHeight() - this.candidateRowHeight()) {
      return;
    }
    this.loadMoreCandidates();
  }

  // 续取一批候选后滚动一屏：优先等内容高度测量更新，超时兜底且只执行一次
  private flushPendingGrowScroll(): void {
    if (!this.pendingGrowScroll || !this.candidatesExpanded) {
      this.pendingGrowScroll = false;
      return;
    }
    this.pendingGrowScroll = false;
    this.expandScroller.scrollBy(0, this.expandViewportHeight());
  }

  private expandViewportHeight(): number {
    return this.expandGridHeight > 0 ? this.expandGridHeight : CANDIDATE_PANEL_ROWS * 46;
  }

  private expandLoadedHeight(): number {
    if (this.expandContentHeight > 0) {
      return this.expandContentHeight;
    }
    return this.candidateRows().length * this.candidateRowHeight();
  }

  private expandOffsetY(): number {
    const offset = this.expandScroller.currentOffset();
    return offset === undefined ? 0 : offset.yOffset;
  }

  // 刚展开时 Scroll 还没挂载，取不到 offset 说明本来就在顶部
  private scrollExpandToTop(): void {
    if (!this.candidatesExpanded) {
      return;
    }
    const offset = this.expandScroller.currentOffset();
    if (offset !== undefined) {
      this.expandScroller.scrollEdge(Edge.Top);
    }
  }

  // 网格排布：按 4 列基准宽给每格定列跨度，装满 4 列换行
  private candidateRows(): CandidateCell[][] {
    const columnWidth: number = (this.candidateGridWidth() - 1.5) / CANDIDATE_PANEL_COLUMNS;
    const rows: CandidateCell[][] = [];
    let row: CandidateCell[] = [];
    let used: number = 0;
    for (let index = 0; index < this.candidates.length; index++) {
      const cell: CandidateCell = { index: index, span: this.candidateSpan(this.candidates[index], columnWidth) };
      if (used + cell.span > CANDIDATE_PANEL_COLUMNS) {
        rows.push(row);
        row = [];
        used = 0;
      }
      row.push(cell);
      used += cell.span;
    }
    if (row.length > 0) {
      rows.push(row);
    }
    return rows;
  }

  // 不超过 1 列宽占 1 列，不超过 2 列宽占 2 列，更长的独占一行
  private candidateSpan(text: string, columnWidth: number): number {
    const width: number = this.candidateCellWidth(text);
    if (width <= columnWidth) {
      return 1;
    }
    return width <= columnWidth * 2 ? 2 : CANDIDATE_PANEL_COLUMNS;
  }

  // 格宽按文字宽度估算。
  // 这里文字在整格里居中，留 16 就够，两个常用字也能在 360vp 屏上排满 4 列
  private candidateCellWidth(text: string): number {
    let units: number = 0;
    for (let i = 0; i < text.length; i++) {
      units += text.charCodeAt(i) > 0xFF ? 1 : 0.55;
    }
    return Math.round(units * this.candidateFontSize + 16);
  }

  // 首帧还没有 onAreaChange 的测量值，按横向扣掉左右两列估算，避免整页都排成独占一行
  private candidateGridWidth(): number {
    if (this.expandGridWidth > 0) {
      return this.expandGridWidth;
    }
    const panelWidth: number = this.panelWidth > 0 ? this.panelWidth : 360;
    const leftWidth: number = this.pinyinList.length > 0 ? CANDIDATE_PANEL_SIDE_WIDTH : 0;
    return panelWidth - leftWidth - CANDIDATE_PANEL_SIDE_WIDTH;
  }

  // 行高按可见行数均分面板高度
  private candidateRowHeight(): number {
    if (this.expandGridHeight <= 0) {
      return 46;
    }
    return Math.floor(this.expandGridHeight / CANDIDATE_PANEL_ROWS * 100) / 100;
  }

  // ---- 符号 / 表情网格 ----

  private reloadGrids(): void {
    const symbolGroups: GridGroup[] = this.buildSymbolGroups();
    this.symbolGroups = symbolGroups;
    if (this.symbolCategory >= symbolGroups.length) {
      this.symbolCategory = 0;
    }
    const emojiGroups: GridGroup[] = this.buildEmojiGroups();
    this.emojiGroups = emojiGroups;
    if (this.emojiCategory >= emojiGroups.length) {
      this.emojiCategory = 0;
    }
  }

  // 「常用」分类始终存在（无历史时用默认条目兜底），分类下标才不会随使用记录变化
  private buildSymbolGroups(): GridGroup[] {
    const recent: string[] = Recents.list(Recents.KIND_SYMBOL);
    const groups: GridGroup[] = [
      { title: '常用', items: recent.length > 0 ? recent : SYMBOL_COMMON }
    ];
    for (const group of SYMBOL_GROUPS) {
      groups.push(group);
    }
    return groups;
  }

  private buildEmojiGroups(): GridGroup[] {
    const recent: string[] = Recents.list(Recents.KIND_EMOJI);
    const groups: GridGroup[] = [
      { title: '常用', items: recent.length > 0 ? recent : EMOJI_COMMON }
    ];
    for (const group of EMOJI_GROUPS) {
      groups.push(group);
    }
    return groups;
  }

  private categoryTitles(kind: string): string[] {
    const groups: GridGroup[] = kind === Recents.KIND_EMOJI ? this.emojiGroups : this.symbolGroups;
    const titles: string[] = [];
    for (const group of groups) {
      titles.push(group.title);
    }
    return titles;
  }

  private categoryIndex(kind: string): number {
    return kind === Recents.KIND_EMOJI ? this.emojiCategory : this.symbolCategory;
  }

  private symbolItems(): string[] {
    if (this.symbolCategory < 0 || this.symbolCategory >= this.symbolGroups.length) {
      return [];
    }
    return this.symbolGroups[this.symbolCategory].items;
  }

  private emojiItems(): string[] {
    if (this.emojiCategory < 0 || this.emojiCategory >= this.emojiGroups.length) {
      return [];
    }
    return this.emojiGroups[this.emojiCategory].items;
  }

  // 表情网格第 8 格（下标 7）留给右上角悬浮的删除按钮，与 iOS 的做法一致
  private emojiDisplayItems(): string[] {
    const items: string[] = this.emojiItems();
    const display: string[] = [];
    for (let i = 0; i < items.length; i++) {
      if (i === 7) {
        display.push('');
      }
      display.push(items[i]);
    }
    return display;
  }

  // 进入符号/数字/表情面板时压入来源，返回键按栈回退（123 → 符号 → 返回 → 123，与 iOS 一致）
  private openGridPanel(mode: PanelMode): void {
    if (this.panelMode === mode) {
      return;
    }
    this.panelHistory.push(this.panelMode);
    if (this.panelHistory.length > 6) {
      this.panelHistory.shift();
    }
    this.panelMode = mode;
  }

  // 编辑常用语时 123/符号 只是临时键盘，返回只切面板、不退出编辑器
  private backToPreviousPanel(): void {
    const previous: PanelMode | undefined = this.panelHistory.pop();
    this.panelMode = previous === undefined ? PanelMode.LETTERS : previous;
  }

  // 回到字母键盘并清空切换栈：切布局、退出设置等场景不希望返回键再跳回旧面板
  private closeGridPanels(): void {
    this.panelHistory = [];
    this.panelMode = PanelMode.LETTERS;
  }

  // 切分类后网格回到顶部，避免停留在上一个分类的滚动位置
  private pickCategory(kind: string, index: number): void {
    this.symbolPressedIndex = -1;
    this.emojiPressedIndex = -1;
    if (kind === Recents.KIND_EMOJI) {
      this.emojiCategory = index;
      this.emojiScroller.scrollEdge(Edge.Top);
    } else {
      this.symbolCategory = index;
      this.symbolScroller.scrollEdge(Edge.Top);
    }
  }

  // 符号与表情上屏后写入「常用」；写盘失败时保留原顺序，避免界面与文件不一致
  private rememberRecent(kind: string, text: string): void {
    const recent: string[] = Recents.list(kind);
    // 已经是常用首位时位次不会变化，不必重写文件与重排网格
    if (recent.length > 0 && recent[0] === text) {
      return;
    }
    if (!Recents.add(kind, text)) {
      return;
    }
    if (kind === Recents.KIND_EMOJI) {
      this.emojiGroups = this.buildEmojiGroups();
    } else {
      this.symbolGroups = this.buildSymbolGroups();
    }
  }

  // 点符号：未锁定时上屏后回到上一个键盘（与 iOS 符号键盘的锁键行为一致）
  private tapSymbol(item: string): void {
    this.symbolPressedIndex = -1;
    this.dispatch(KeyboardCommand.raw(item));
    this.rememberRecent(Recents.KIND_SYMBOL, item);
    if (!this.symbolLocked) {
      this.backToPreviousPanel();
    }
  }

  private tapEmoji(item: string): void {
    this.emojiPressedIndex = -1;
    this.dispatch(KeyboardCommand.raw(item));
    this.rememberRecent(Recents.KIND_EMOJI, item);
  }

  // 符号格宽按文字宽度自适应（iOS 为文字宽 + 26 的流式布局，字号固定 20），保证长符号不被截断
  private symbolCellWidth(text: string): number {
    let units: number = 0;
    for (let i = 0; i < text.length; i++) {
      units += text.charCodeAt(i) > 0xFF ? 1 : 0.55;
    }
    return Math.max(44, Math.round(units * 20 + 26));
  }

  // 符号网格固定 4 行，行高由网格高度均分
  private symbolCellHeight(): number {
    if (this.symbolGridHeight <= 0) {
      return 42;
    }
    return Math.max(30, (this.symbolGridHeight - 2) / 4);
  }

  // 表情 4 行 x 8 列铺满网格区域，向下取整避免 8 倍宽度溢出导致换行
  private emojiCellWidth(): number {
    // 首帧还没有 onAreaChange 的数据，先用面板宽度估算，避免只排得下 7 列
    const width: number = this.emojiGridWidth > 0 ? this.emojiGridWidth : this.panelWidth - 8;
    return Math.floor(width / 8 * 100) / 100;
  }

  private emojiCellHeight(): number {
    if (this.emojiGridHeight <= 0) {
      return 44;
    }
    return Math.floor(this.emojiGridHeight / 4 * 100) / 100;
  }

  private onEngineReady(): void {
    if (!this.rimeReady) {
      return;
    }
    this.keyboard.attach(this.client, this.controller);
    this.keyboard.loadSettings();
    this.keyboard.layout = this.englishMode ? LayoutMode.QWERTY : this.layoutMode;
    this.keyboard.refresh();
    this.syncFromKeyboard();
    if (this.panelMode === PanelMode.SHORTCUTS && !this.shortcutEditing) {
      this.loadShortcuts();
    }
  }

  // 系统切换输入法条目（语燕全键/语燕九键）时，输入法扩展通过 AppStorage 通知面板
  private onLayoutChanged(): void {
    if (this.activeLayout < 0) {
      return;
    }
    const mode: LayoutMode =
      this.activeLayout === Settings.LAYOUT_T9 ? LayoutMode.T9 : LayoutMode.QWERTY;
    const wasEnglish: boolean = this.englishMode;
    this.englishMode = false;
    if (mode === this.layoutMode && !wasEnglish) {
      return;
    }
    this.layoutMode = mode;
    this.closeGridPanels();
    this.reloadKeyboard();
  }

  private dispatch(command: string): void {
    if (command.startsWith('char:')) {
      const key: string = command.substring(5);
      // 英文按 Shift/Caps 决定大小写；中文拼音始终小写送引擎（键面仍显示大写）
      const ch: string = this.englishMode ? this.keyLabel(key) : key;
      // 编码字段只收字母/数字，绕过引擎直接追加，避免被拼成候选
      if (this.shortcutEditing && this.editorField === EDITOR_FIELD_CODE) {
        this.insertEditorText(ch);
        return;
      }
      this.keyboard.sendKey(ch.charCodeAt(0));
      this.trackEnglishText(ch);
      this.syncFromKeyboard();
      return;
    }
    if (command.startsWith('raw:')) {
      this.keyboard.insertRaw(command.substring(4));
      this.syncFromKeyboard();
      return;
    }
    if (command.startsWith('left:')) {
      this.keyboard.onLeftItem(Number.parseInt(command.substring(5), 10));
      this.syncFromKeyboard();
      return;
    }
    if (command.startsWith('t9:')) {
      this.keyboard.onGrid(Number.parseInt(command.substring(3), 10));
      this.syncFromKeyboard();
      return;
    }
    if (command.startsWith('candidate:')) {
      this.keyboard.selectCandidate(Number.parseInt(command.substring(10), 10));
      this.closeCandidatePanel();
      this.syncFromKeyboard();
      return;
    }
    if (command.startsWith('clipboardRemove:')) {
      this.removeClipboardItem(command.substring(16));
      return;
    }
    if (command.startsWith('layout:')) {
      this.chooseLayout(Number.parseInt(command.substring(7), 10));
      return;
    }
    // 编码只用字母数字：空格与标点在编码字段直接忽略
    if (this.inCodeField() && (command === KeyboardCommand.SPACE || command === KeyboardCommand.APOSTROPHE ||
      command === KeyboardCommand.COMMA || command === KeyboardCommand.PERIOD)) {
      return;
    }
    if (command === KeyboardCommand.BACKSPACE) {
      if (this.shortcutEditing && this.editorField === EDITOR_FIELD_CODE) {
        this.deleteEditorText(1);
      } else if (this.shortcutEditing && this.keyboard.composition.length === 0) {
        this.deleteEditorText(1);
      } else {
        this.keyboard.sendKey(KEY_CODE_BACKSPACE);
      }
    } else if (command === KeyboardCommand.RETURN && this.inCodeField()) {
      this.setEditorField(EDITOR_FIELD_CONTENT);
    } else if (command === KeyboardCommand.RETURN) {
      this.keyboard.sendReturn();
    } else if (command === KeyboardCommand.SPACE) {
      this.keyboard.sendSpace();
      this.trackEnglishText(' ');
    } else if (command === KeyboardCommand.APOSTROPHE) {
      this.keyboard.sendKey(KEY_CODE_APOSTROPHE);
      this.trackEnglishText('\'');
    } else if (command === KeyboardCommand.COMMA) {
      this.keyboard.sendKey(KEY_CODE_COMMA);
      this.trackEnglishText(',');
    } else if (command === KeyboardCommand.PERIOD) {
      this.keyboard.sendKey(KEY_CODE_PERIOD);
      this.trackEnglishText('.');
    } else if (command === KeyboardCommand.PAGE_UP) {
      this.pageCandidates(KEY_CODE_PAGE_UP);
    } else if (command === KeyboardCommand.PAGE_DOWN) {
      this.pageCandidates(KEY_CODE_PAGE_DOWN);
    } else if (command === KeyboardCommand.CANDIDATE_PANEL) {
      this.toggleCandidatePanel();
    } else if (command === KeyboardCommand.RESET) {
      this.keyboard.resetComposition();
    } else if (command === KeyboardCommand.ENGLISH) {
      this.toggleEnglish();
    } else if (command === KeyboardCommand.SYMBOLS) {
      this.openGridPanel(PanelMode.SYMBOLS);
    } else if (command === KeyboardCommand.NUMBER) {
      this.openGridPanel(PanelMode.NUMBER);
    } else if (command === KeyboardCommand.SYMBOL_PAGE_UP) {
      this.symbolScroller.scrollBy(0, -this.symbolCellHeight() * 4);
    } else if (command === KeyboardCommand.SYMBOL_PAGE_DOWN) {
      this.symbolScroller.scrollBy(0, this.symbolCellHeight() * 4);
    } else if (command === KeyboardCommand.SYMBOL_LOCK) {
      this.symbolLocked = !this.symbolLocked;
    } else if (command === KeyboardCommand.LETTERS) {
      this.backToPreviousPanel();
    } else if (command === KeyboardCommand.EMOJI) {
      this.openGridPanel(PanelMode.EMOJI);
    } else if (command === KeyboardCommand.EMOJI_TOGGLE) {
      if (this.panelMode === PanelMode.EMOJI) {
        this.backToPreviousPanel();
      } else {
        this.openGridPanel(PanelMode.EMOJI);
      }
    } else if (command === KeyboardCommand.LAYOUTS) {
      this.closeGridPanels();
      this.panelMode = PanelMode.LAYOUTS;
    } else if (command === KeyboardCommand.SHORTCUTS) {
      if (this.incognito) {
        this.showTip('无痕模式下已禁用常用语');
        return;
      }
      // 引擎未就绪时 PhraseStore 还没对齐目录，先不让进面板
      if (!RimeEngine.isPrepared()) {
        this.showTip('引擎初始化中，请稍候');
        return;
      }
      this.closeGridPanels();
      this.loadShortcuts();
      this.panelMode = PanelMode.SHORTCUTS;
    } else if (command === KeyboardCommand.CLIPBOARD) {
      if (this.incognito) {
        this.showTip('无痕模式下已禁用剪贴板');
        return;
      }
      this.closeGridPanels();
      this.checkPasteboardPermission();
      this.loadClipboard();
      this.syncSystemClipboard();
      this.panelMode = PanelMode.CLIPBOARD;
    } else if (command === KeyboardCommand.CLEAR_CLIPBOARD) {
      this.clearClipboard();
    } else if (command === KeyboardCommand.MORE_SETTINGS) {
      this.openMoreSettings();
    } else if (command === KeyboardCommand.HIDE) {
      this.exitShortcutEditor();
      this.keyboard.hideKeyboard();
    }
    this.syncFromKeyboard();
  }

  // 九键下的英文键切到全键英文；英文键盘下的中键回到上次的中文布局
  private toggleEnglish(): void {
    this.setEnglishMode(!this.englishMode);
  }

  private setEnglishMode(enabled: boolean): void {
    if (this.englishMode === enabled) {
      return;
    }
    this.englishMode = enabled;
    if (enabled) {
      this.layoutMode = LayoutMode.QWERTY;
    } else {
      this.layoutMode = Settings.getLayout() === Settings.LAYOUT_T9 ? LayoutMode.T9 : LayoutMode.QWERTY;
    }
    this.resetShiftState();
    hilog.info(DOMAIN, TAG, 'switch schema english=%{public}s', `${enabled}`);
    this.reloadKeyboard();
  }

  // 英文大小写状态复位：清空句首缓冲，自动大写开启时进入句首（空文本）大写态
  private resetShiftState(): void {
    this.englishTail = '';
    this.shiftLock = false;
    this.shiftOn = this.englishMode && Settings.getAutoShift();
  }

  // 当前是否输出大写：锁定大写或临时 Shift；仅英文生效
  private capsActive(): boolean {
    return this.englishMode && (this.shiftOn || this.shiftLock);
  }

  // 键面字母：中文恒大写；英文按 Shift/Caps 显示大小写
  private keyLabel(key: string): string {
    if (!this.englishMode) {
      return key.toUpperCase();
    }
    return this.capsActive() ? key.toUpperCase() : key;
  }

  private onShiftTap(): void {
    if (this.shiftLock) {
      this.shiftLock = false;
      this.shiftOn = false;
      return;
    }
    this.shiftOn = !this.shiftOn;
  }

  private onShiftDoubleTap(): void {
    this.shiftLock = true;
    this.shiftOn = true;
  }

  // 句首判断与 iOS 正则一致：空文本或以句末标点（可带空格）结尾
  private isSentenceStart(text: string): boolean {
    if (text.length === 0) {
      return true;
    }
    return /[。.?？!！\n][ ]*$/.test(text);
  }

  // 记录英文已上屏文本并刷新大小写：打字母后复位 Shift，自动大写开启时在句首重新大写
  private trackEnglishText(text: string): void {
    if (!this.englishMode) {
      return;
    }
    this.englishTail = (this.englishTail + text).substring(Math.max(0, this.englishTail.length + text.length - 24));
    if (this.shiftLock) {
      this.shiftOn = true;
    } else if (Settings.getAutoShift()) {
      this.shiftOn = this.isSentenceStart(this.englishTail);
    } else {
      this.shiftOn = false;
    }
  }

  private chooseLayout(layout: number): void {
    this.closeGridPanels();
    const mode: LayoutMode = layout === Settings.LAYOUT_T9 ? LayoutMode.T9 : LayoutMode.QWERTY;
    const wasEnglish: boolean = this.englishMode;
    this.englishMode = false;
    if (mode !== this.layoutMode || wasEnglish) {
      this.layoutMode = mode;
      Settings.setLayout(layout);
      AppStorage.setOrCreate('yuyanLayout', layout);
      this.reloadKeyboard();
    }
    this.switchSubtype(layout);
  }

  // 键盘内切换布局同样走系统子类型，保证设置页与键盘看到的是同一份状态
  private switchSubtype(layout: number): void {
    const subtype: InputMethodSubtype = {
      name: 'com.yuyan.pinyin.hm',
      id: Settings.subtypeOfLayout(layout),
      locale: 'zh-CN',
      language: 'chinese',
      mode: 'lower'
    };
    inputMethod.switchCurrentInputMethodSubtype(subtype)
      .then((switched: boolean) => {
        hilog.info(DOMAIN, TAG, 'keyboard subtype %{public}s switched=%{public}s', subtype.id, `${switched}`);
      })
      .catch((error: BusinessError) => {
        hilog.error(DOMAIN, TAG, 'keyboard subtype %{public}s failed: %{public}s', subtype.id, error.message);
      });
  }

  // 语燕按钮：字母/符号/表情面板时进设置，设置类面板时返回字母键盘（与 iOS 的反复切换一致）
  // 设置态及其子页：语燕图标亮色高亮（与 iOS YYIInputViewToolBar 选中态一致）
  private inSettingsTree(): boolean {
    return this.panelMode === PanelMode.SETTINGS || this.panelMode === PanelMode.LAYOUTS ||
      this.panelMode === PanelMode.SHORTCUTS || this.panelMode === PanelMode.CLIPBOARD;
  }

  private toggleSettingsPanel(): void {
    const wasEditing: boolean = this.shortcutEditing;
    this.exitShortcutEditor();
    if (wasEditing) {
      this.panelHistory = [];
      this.panelMode = PanelMode.LETTERS;
      return;
    }
    const inSettings: boolean = this.inSettingsTree();
    this.panelHistory = [];
    this.panelMode = inSettings ? PanelMode.LETTERS : PanelMode.SETTINGS;
  }

  // 键盘内的常用语：列表直接取引擎的 PhraseStore，进面板时重新查一次
  private loadShortcuts(): void {
    const context: common.Context = this.getUIContext().getHostContext() as common.Context;
    Shortcuts.init(context);
    this.shortcutList = Shortcuts.list();
  }

  // 常用语编辑：上屏改投到当前字段，目标应用不收到任何文字
  private enterShortcutEditor(item?: ShortcutItem): void {
    this.keyboard.resetComposition();
    this.englishBeforeEditor = this.englishMode;
    this.editorOrigin = item === undefined ? '' : item.content;
    // 编辑既有条目时编码归用户所有，内容变化不再覆盖
    this.codeEditedByUser = item !== undefined;
    this.editorCodes = item === undefined ? '' : Shortcuts.displayCode(item.codes);
    this.editorContent = item === undefined ? '' : item.content;
    // 新建或编辑都在末尾起光标，长内容进面板后即滚到末尾
    this.editorCursor = this.editorContent.length;
    this.editorField = EDITOR_FIELD_CONTENT;
    this.shortcutEditing = true;
    this.keyboard.setTextSink(this.makeSink());
    // 编辑条挂在原键盘上方，面板加高来容纳它，按键尺寸保持不变
    this.panelHistory = [];
    this.panelMode = PanelMode.LETTERS;
    this.resizePanelForEditor(true);
    this.ensureCaretVisible();
  }

  private exitShortcutEditor(): void {
    if (!this.shortcutEditing) {
      return;
    }
    this.shortcutEditing = false;
    this.setEnglishMode(this.englishBeforeEditor);
    this.keyboard.setTextSink(undefined);
    this.keyboard.resetComposition();
    this.editorOrigin = '';
    this.editorCodes = '';
    this.editorContent = '';
    this.editorCursor = 0;
    this.codeEditedByUser = false;
    this.editorField = EDITOR_FIELD_CONTENT;
    this.resizePanelForEditor(false);
  }

  // 取消编辑回到常用语列表
  private cancelShortcutEditor(): void {
    this.exitShortcutEditor();
    this.panelHistory = [];
    this.panelMode = PanelMode.SHORTCUTS;
  }

  // 常用语列表左上角返回：回到键盘设置面板（对齐 iOS 的返回设置）
  private closeShortcutPanel(): void {
    this.panelHistory = [];
    this.panelMode = PanelMode.SETTINGS;
  }

  // 编辑态面板比平时高一条编辑条，恢复时按基础高度缩回
  private resizePanelForEditor(editing: boolean): void {
    const panel: inputMethodEngine.Panel | undefined = AppStorage.get<inputMethodEngine.Panel>('imePanel');
    if (panel === undefined) {
      return;
    }
    try {
      const screen = display.getDefaultDisplaySync();
      const heightVp: number = PANEL_BASE_HEIGHT_VP + (editing ? EDITOR_STRIP_HEIGHT_VP : 0);
      panel.resize(screen.width, Math.round(heightVp * screen.densityPixels)).catch((error: BusinessError) => {
        hilog.error(DOMAIN, TAG, 'resize editor panel failed: %{public}s', error.message);
      });
    } catch (error) {
      hilog.error(DOMAIN, TAG, 'resize editor panel error: %{public}s', `${error}`);
    }
  }

  private inCodeField(): boolean {
    return this.shortcutEditing && this.editorField === EDITOR_FIELD_CODE;
  }

  private setEditorField(field: number): void {
    if (this.editorField === field) {
      return;
    }
    this.editorField = field;
    this.keyboard.resetComposition();
    // 编码只收字母/数字，切到编码字段时强制英文；回内容字段还原进入前的语言
    this.setEnglishMode(field === EDITOR_FIELD_CODE ? true : this.englishBeforeEditor);
    if (field === EDITOR_FIELD_CONTENT) {
      this.ensureCaretVisible();
    }
  }

  private makeSink(): TextSink {
    return new EditorSink(
      (text: string) => this.insertEditorText(text),
      (count: number) => this.deleteEditorText(count)
    );
  }

  private insertEditorText(text: string): void {
    if (this.editorField === EDITOR_FIELD_CODE) {
      const filtered: string = text.replace(/[^a-zA-Z0-9]/g, '');
      if (filtered.length > 0) {
        this.editorCodes = (this.editorCodes + filtered).substring(0, EDITOR_CODE_MAX_LENGTH);
        this.codeEditedByUser = true;
      }
      return;
    }
    const remain: number = Shortcuts.MAX_LENGTH - this.editorContent.length;
    if (remain <= 0) {
      this.showTip(`最多 ${Shortcuts.MAX_LENGTH} 字`);
      return;
    }
    // 在光标处插入，余量不足时截断，再把光标推进到插入内容之后
    const insert: string = text.substring(0, remain);
    const cursor: number = this.contentCursorClamped();
    this.editorContent = this.editorContent.substring(0, cursor) + insert + this.editorContent.substring(cursor);
    this.editorCursor = cursor + insert.length;
    this.refreshEditorCodeIfNeeded();
    this.ensureCaretVisible();
  }

  private deleteEditorText(count: number): void {
    if (this.editorField === EDITOR_FIELD_CODE) {
      if (this.editorCodes.length === 0) {
        return;
      }
      this.editorCodes = this.editorCodes.substring(0, Math.max(0, this.editorCodes.length - count));
      this.codeEditedByUser = true;
      return;
    }
    if (count <= 0 || this.editorContent.length === 0 || this.editorCursor === 0) {
      return;
    }
    // 按合成字符边界回退，避免把 emoji 等拆成半个
    const cursor: number = this.contentCursorClamped();
    const boundaries: number[] = this.contentBoundaries(this.editorContent);
    const start: number = this.nthBoundaryBefore(boundaries, cursor, count);
    this.editorContent = this.editorContent.substring(0, start) + this.editorContent.substring(cursor);
    this.editorCursor = start;
    this.refreshEditorCodeIfNeeded();
    this.ensureCaretVisible();
  }

  // 用户没手动改过编码时，内容变化后用引擎派生的默认码做预览
  private refreshEditorCodeIfNeeded(): void {
    if (this.codeEditedByUser) {
      return;
    }
    this.editorCodes = Shortcuts.deriveCode(this.editorContent);
  }

  private contentCursorClamped(): number {
    return Math.min(this.editorCursor, this.editorContent.length);
  }

  private showsContentCaret(): boolean {
    return this.editorField === EDITOR_FIELD_CONTENT && this.editorContent.length > 0;
  }

  private contentPrefix(): string {
    return this.editorContent.substring(0, this.contentCursorClamped());
  }

  private contentSuffix(): string {
    return this.editorContent.substring(this.contentCursorClamped());
  }

  // 每个合成字符结尾处的 UTF-16 下标，0 在首位
  private contentBoundaries(text: string): number[] {
    const boundaries: number[] = [0];
    let index: number = 0;
    for (const ch of text) {
      index += ch.length;
      boundaries.push(index);
    }
    return boundaries;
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

  // 前缀文本宽度（vp），用于把点击横坐标吸附到最近的字符边界
  private prefixWidthVp(text: string): number {
    if (text.length === 0) {
      return 0;
    }
    const px: number = this.getUIContext().getMeasureUtils().measureText({ textContent: text, fontSize: 14 });
    return this.getUIContext().px2vp(px);
  }

  private onContentTap(event: ClickEvent): void {
    this.setEditorField(EDITOR_FIELD_CONTENT);
    const text: string = this.editorContent;
    if (text.length === 0) {
      this.editorCursor = 0;
      return;
    }
    const current = this.contentScroller.currentOffset();
    const targetX: number = event.x + (current === undefined ? 0 : current.xOffset);
    const boundaries: number[] = this.contentBoundaries(text);
    let best: number = 0;
    let bestDistance: number = Math.abs(targetX);
    for (const boundary of boundaries) {
      const distance: number = Math.abs(this.prefixWidthVp(text.substring(0, boundary)) - targetX);
      if (distance < bestDistance) {
        bestDistance = distance;
        best = boundary;
      }
    }
    this.editorCursor = best;
    this.ensureCaretVisible();
  }

  // 把光标滚进可视区，两侧各留一点边距
  private ensureCaretVisible(): void {
    if (!this.showsContentCaret()) {
      return;
    }
    const viewW: number = this.contentFieldWidth;
    if (viewW <= 0) {
      return;
    }
    // 延后到布局后再测量前缀宽度，避免在 onAreaChange 回调里重排版
    setTimeout(() => {
      const caretX: number = this.prefixWidthVp(this.contentPrefix());
      const margin: number = 12;
      // 首字上屏时 Scroll 才刚挂载，offset 还取不到；此时没有横向溢出，等下次变化再校正
      const current = this.contentScroller.currentOffset();
      if (current === undefined) {
        return;
      }
      let offset: number = current.xOffset;
      if (caretX + 2 > offset + viewW) {
        offset = caretX + 2 - viewW + margin;
      } else if (caretX < offset) {
        offset = caretX - margin;
      }
      this.contentScroller.scrollTo({ xOffset: Math.max(offset, 0), yOffset: 0, animation: false });
    }, 0);
  }

  private canSaveShortcut(): boolean {
    return this.editorContent.trim().length > 0 && this.editorCodes.trim().length > 0;
  }

  // 编码框窄且只在末尾追加，超长时省略头部、露出最近输入的尾部（对齐 iOS 的截头显示）
  private codePreview(): string {
    const code: string = this.editorCodes;
    return code.length <= 7 ? code : `…${code.substring(code.length - 5)}`;
  }

  private saveShortcut(): void {
    if (!this.canSaveShortcut()) {
      this.showTip('请填写内容和编码');
      return;
    }
    const content: string = this.editorContent.trim();
    const codes: string = this.editorCodes.trim();
    const isEdit: boolean = this.editorOrigin.length > 0;
    const saved: boolean = isEdit
      ? Shortcuts.update(this.editorOrigin, content, codes)
      : Shortcuts.add(content, codes);
    if (!saved) {
      this.showTip('保存失败，编码只能使用字母和数字');
      return;
    }
    this.loadShortcuts();
    this.exitShortcutEditor();
    this.panelHistory = [];
    this.panelMode = PanelMode.SHORTCUTS;
    this.showTip(isEdit ? '已保存' : '已添加');
  }

  private deleteShortcut(item: ShortcutItem): void {
    if (Shortcuts.remove(item.content)) {
      this.loadShortcuts();
      this.showTip('已删除');
    } else {
      this.showTip('删除失败');
    }
  }

  // 键盘内的剪贴板：进入面板前重读历史
  private loadClipboard(): void {
    const context: common.Context = this.getUIContext().getHostContext() as common.Context;
    Clipboard.init(context);
    Clipboard.refresh();
    this.clipboardList = Clipboard.list();
  }

  // 剪贴板是 user_grant 的受限权限，用户在设置里开启「自动收录」时才在宿主侧申请，键盘进程共享同一授权；
  // 每次重新加载设置都复查开关与授权，跟随系统设置或开关变化
  private checkPasteboardPermission(): void {
    if (this.incognito || !Settings.getClipboardCollect()) {
      this.stopPasteboardWatch();
      this.pasteboardGranted = false;
      return;
    }
    try {
      const info = bundleManager.getBundleInfoForSelfSync(bundleManager.BundleFlag.GET_BUNDLE_INFO_WITH_APPLICATION);
      const status: abilityAccessCtrl.GrantStatus = abilityAccessCtrl.createAtManager()
        .checkAccessTokenSync(info.appInfo.accessTokenId, PERMISSION_PASTEBOARD);
      this.pasteboardGranted = status === abilityAccessCtrl.GrantStatus.PERMISSION_GRANTED;
    } catch (error) {
      hilog.error(DOMAIN, TAG, 'check pasteboard permission failed: %{public}s', `${error}`);
      this.pasteboardGranted = false;
    }
    if (this.pasteboardGranted) {
      this.startPasteboardWatch();
    } else {
      this.stopPasteboardWatch();
    }
  }

  // 有权限时静默读取系统剪贴板，内容变化才写入历史
  private syncSystemClipboard(): void {
    if (this.incognito || !this.pasteboardGranted) {
      return;
    }
    // 监听回调可能早于面板打开，先确保历史目录已初始化
    Clipboard.init(this.getUIContext().getHostContext() as common.Context);
    pasteboard.getSystemPasteboard().getData().then((data: pasteboard.PasteData) => {
      let text: string = '';
      try {
        text = data.getPrimaryText();
      } catch (error) {
        hilog.error(DOMAIN, TAG, 'read primary text failed: %{public}s', `${error}`);
      }
      if (text.length === 0) {
        return;
      }
      const items: ClipboardItem[] = Clipboard.list();
      if (items.length > 0 && items[0].content === text) {
        return;
      }
      if (Clipboard.add(text)) {
        this.clipboardList = Clipboard.list();
      }
    }).catch((error: BusinessError) => {
      hilog.error(DOMAIN, TAG, 'sync pasteboard failed: %{public}s', error.message);
    });
  }

  // 键盘进程常驻，监听系统剪贴板变化自动沉淀历史（与 iOS 一致）
  private startPasteboardWatch(): void {
    if (this.incognito || !this.pasteboardGranted || this.pasteboardWatching) {
      return;
    }
    this.pasteboardListener = () => {
      this.syncSystemClipboard();
    };
    try {
      pasteboard.getSystemPasteboard().on('update', this.pasteboardListener);
      this.pasteboardWatching = true;
    } catch (error) {
      hilog.error(DOMAIN, TAG, 'watch pasteboard failed: %{public}s', `${error}`);
    }
  }

  private stopPasteboardWatch(): void {
    if (!this.pasteboardWatching) {
      return;
    }
    try {
      pasteboard.getSystemPasteboard().off('update', this.pasteboardListener);
    } catch (error) {
      hilog.error(DOMAIN, TAG, 'unwatch pasteboard failed: %{public}s', `${error}`);
    }
    this.pasteboardWatching = false;
  }

  // 粘贴控件点击后系统已给临时授权，这里读取系统剪贴板并追加到历史
  private readSystemClipboard(): void {
    if (this.incognito) {
      this.showTip('无痕模式下已禁用剪贴板');
      return;
    }
    pasteboard.getSystemPasteboard().getData().then((data: pasteboard.PasteData) => {
      let text: string = '';
      try {
        text = data.getPrimaryText();
      } catch (error) {
        hilog.error(DOMAIN, TAG, 'read primary text failed: %{public}s', `${error}`);
      }
      if (text.length === 0) {
        this.showTip('剪贴板没有文本内容');
        return;
      }
      if (Clipboard.add(text)) {
        this.clipboardList = Clipboard.list();
        this.showTip('已加入剪贴板');
      } else {
        this.showTip('写入剪贴板历史失败');
      }
    }).catch((error: BusinessError) => {
      hilog.error(DOMAIN, TAG, 'read pasteboard failed: %{public}s', error.message);
      this.showTip('读取系统剪贴板失败');
    });
  }

  private removeClipboardItem(id: string): void {
    if (Clipboard.remove(id)) {
      this.clipboardList = Clipboard.list();
    }
  }

  private clearClipboard(): void {
    if (Clipboard.clear()) {
      this.clipboardList = Clipboard.list();
      this.showTip('已清空剪贴板');
    } else {
      this.showTip('清空剪贴板失败');
    }
  }

  private showTip(message: string): void {
    this.getUIContext().getPromptAction().showToast({ message: message });
  }

  // 长按候选：联想/算式不处理；用户词弹确认
  private onCandidateLongPress(index: number): void {
    if (this.keyboard.candidateSource !== CandidateSource.ENGINE) {
      return;
    }
    const word: string | undefined = this.candidates[index];
    if (word === undefined || word.length === 0) {
      return;
    }
    if (!this.keyboard.isUserDictCandidate(index)) return;
    this.confirmDeleteCandidate(index, word);
  }

  private confirmDeleteCandidate(index: number, word: string): void {
    this.getUIContext().showAlertDialog({
      title: '删除用户词',
      message: `确定删除“${word}”吗？删除后该词将不再被自动学习。`,
      autoCancel: true,
      alignment: DialogAlignment.Center,
      primaryButton: {
        value: '取消',
        action: () => {
        }
      },
      secondaryButton: {
        value: '删除',
        fontColor: '#E64340',
        action: () => {
          if (this.keyboard.deleteUserDictCandidate(index)) {
            this.syncFromKeyboard();
            this.showTip('已删除');
          } else {
            this.showTip('删除失败');
          }
        }
      }
    });
  }

  // 更多设置：键盘扩展通过 startAbility 打开应用，应用首页即设置页
  private openMoreSettings(): void {
    const context = this.getUIContext().getHostContext() as InputMethodExtensionContext;
    const want: Want = {
      bundleName: 'com.yuyan.pinyin.hm',
      abilityName: 'EntryAbility',
      moduleName: 'entry'
    };
    context.startAbility(want).catch((error: BusinessError) => {
      hilog.error(DOMAIN, TAG, 'open more settings failed: %{public}s', error.message);
    });
  }

  // 面板选中的始终是中文布局偏好；英文模式下仍显示上次的中文布局
  private isCurrentLayout(layout: number): boolean {
    return Settings.getLayout() === layout;
  }

  private clamp(value: number, min: number, max: number): number {
    return Math.max(min, Math.min(max, value));
  }

  private onPanelArea(newArea: Area): void {
    const width: number = Number(newArea.width);
    if (width > 0) {
      this.panelWidth = width;
    }
    this.panelTop = Number(newArea.globalPosition.y);
  }

  private keyChoices(key: string): KeyChoices {
    const choices: KeyChoices | undefined = QWERTY_CHOICES.get(key);
    if (choices === undefined) {
      return { chars: [], initial: 0, sub: '' };
    }
    return choices;
  }

  private t9Choices(index: number): string[] {
    return T9_CHOICES[index];
  }

  private handleKeyTouch(keyId: string, label: string, choices: string[], initial: number,
    event: TouchEvent, command: string): void {
    if (event.type === TouchType.Down) {
      this.onKeyDown(keyId, label, choices, initial, event, command);
    } else if (event.type === TouchType.Move) {
      this.onKeyMove(event);
    } else if (event.type === TouchType.Up) {
      this.onKeyUp();
    } else if (event.type === TouchType.Cancel) {
      this.onKeyCancel();
    }
  }

  // 气泡锚定在按键上而不是手指位置，避免遮挡手指（与 iOS 一致）
  private onKeyDown(keyId: string, label: string, choices: string[], initial: number,
    event: TouchEvent, command: string): void {
    if (event.touches.length === 0) {
      return;
    }
    const touch = event.touches[0];
    const area: Area = event.target.area;
    const keyW: number = Number(area.width);
    if (keyW > 0) {
      this.pressKeyX = Number(area.globalPosition.x);
      this.pressKeyY = Number(area.globalPosition.y) - this.panelTop;
      this.pressKeyW = keyW;
    } else {
      this.pressKeyX = touch.windowX - 24;
      this.pressKeyY = touch.windowY - this.panelTop - 40;
      this.pressKeyW = 48;
    }
    this.pressedKey = keyId;
    this.pressCommand = command;
    this.pressChoices = choices;
    this.pressInitial = initial;
    this.pressStartX = touch.windowX;
    this.pressStartY = touch.windowY;
    this.pressMoved = false;
    this.pressLong = false;
    this.choiceVisible = false;
    this.bubbleLabel = label;
    const width: number = Math.max(this.pressKeyW + 16, 44);
    this.bubbleX = this.clamp(this.pressKeyX + (this.pressKeyW - width) / 2, 4, this.panelWidth - width - 4);
    this.bubbleY = Math.max(2, this.pressKeyY - 58);
    this.bubbleVisible = label.length > 0 && this.keyBubbleOn;
    if (this.pressTimer >= 0) {
      clearTimeout(this.pressTimer);
    }
    this.pressTimer = setTimeout(() => this.startChoice(keyId), 350);
  }

  private startChoice(keyId: string): void {
    this.pressTimer = -1;
    if (this.pressedKey !== keyId || this.pressChoices.length === 0) {
      return;
    }
    this.pressLong = true;
    this.bubbleVisible = false;
    this.choiceChars = this.pressChoices;
    this.choiceIndex = this.pressInitial;
    this.choiceVisible = true;
    const width: number = this.pressChoices.length * 34 + 8;
    this.bubbleX = this.clamp(this.pressKeyX + (this.pressKeyW - width) / 2, 4, this.panelWidth - width - 4);
    this.bubbleY = Math.max(2, this.pressKeyY - 58);
  }

  private onKeyMove(event: TouchEvent): void {
    if (event.touches.length === 0) {
      return;
    }
    const touch = event.touches[0];
    if (this.pressLong && this.choiceChars.length > 0) {
      const index: number = Math.floor((touch.windowX - this.bubbleX) / 34);
      this.choiceIndex = this.clamp(index, 0, this.choiceChars.length - 1);
      return;
    }
    if (Math.abs(touch.windowX - this.pressStartX) > 24 ||
      Math.abs(touch.windowY - this.pressStartY) > 24) {
      this.pressMoved = true;
      this.bubbleVisible = false;
    }
  }

  private onKeyUp(): void {
    if (this.pressTimer >= 0) {
      clearTimeout(this.pressTimer);
      this.pressTimer = -1;
    }
    const wasLong: boolean = this.pressLong;
    const choice: string =
      wasLong && this.choiceChars.length > 0 ? this.choiceChars[this.choiceIndex] : '';
    const command: string = this.pressCommand;
    const moved: boolean = this.pressMoved;
    this.resetPress();
    if (wasLong) {
      if (choice.length > 0) {
        this.dispatch(KeyboardCommand.raw(choice));
      }
    } else if (!moved && command.length > 0) {
      this.dispatch(command);
    }
  }

  private onKeyCancel(): void {
    if (this.pressTimer >= 0) {
      clearTimeout(this.pressTimer);
      this.pressTimer = -1;
    }
    this.resetPress();
  }

  // 删除键触摸：短按删一个，按住 400ms 后开始以 50ms 间隔连删，抬起立即停止
  private handleDeleteTouch(event: TouchEvent): void {
    if (event.type === TouchType.Down) {
      this.deleteRepeating = false;
      if (this.deleteHoldTimer >= 0) {
        clearTimeout(this.deleteHoldTimer);
      }
      this.deleteHoldTimer = setTimeout(() => this.startDeleteRepeat(), 400);
    } else if (event.type === TouchType.Up) {
      const repeated: boolean = this.deleteRepeating;
      this.stopDeleteRepeat();
      if (!repeated) {
        this.dispatch(KeyboardCommand.BACKSPACE);
      }
    } else if (event.type === TouchType.Cancel) {
      this.stopDeleteRepeat();
    }
  }

  private startDeleteRepeat(): void {
    this.deleteHoldTimer = -1;
    this.deleteRepeating = true;
    this.dispatch(KeyboardCommand.BACKSPACE);
    if (this.deleteRepeatTimer >= 0) {
      clearInterval(this.deleteRepeatTimer);
    }
    this.deleteRepeatTimer = setInterval(() => this.dispatch(KeyboardCommand.BACKSPACE), 50);
  }

  private stopDeleteRepeat(): void {
    if (this.deleteHoldTimer >= 0) {
      clearTimeout(this.deleteHoldTimer);
      this.deleteHoldTimer = -1;
    }
    if (this.deleteRepeatTimer >= 0) {
      clearInterval(this.deleteRepeatTimer);
      this.deleteRepeatTimer = -1;
    }
    this.deleteRepeating = false;
  }

  // 侧栏按键只做按下高亮：抬起或取消时清除，上屏仍走各自 onClick，避免被触摸态残留卡住
  private trackSidePress(keyId: string, event: TouchEvent): void {
    if (event.type === TouchType.Down) {
      this.sideKeyPressed = keyId;
    } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
      if (this.sideKeyPressed === keyId) {
        this.sideKeyPressed = '';
      }
    }
  }

  // 符号/表情网格格的按下高亮，抬起或取消即复位（stateStyles 在上屏后可能残留）
  private trackGridPress(kind: string, index: number, event: TouchEvent): void {
    if (event.type === TouchType.Down) {
      if (kind === Recents.KIND_EMOJI) {
        this.emojiPressedIndex = index;
      } else {
        this.symbolPressedIndex = index;
      }
    } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
      if (kind === Recents.KIND_EMOJI) {
        if (this.emojiPressedIndex === index) {
          this.emojiPressedIndex = -1;
        }
      } else if (this.symbolPressedIndex === index) {
        this.symbolPressedIndex = -1;
      }
    }
  }

  // 展开候选网格里格子的按下高亮：抬起或取消复位，选中项由点击/长按各自处理
  private trackExpandPress(index: number, event: TouchEvent): void {
    if (event.type === TouchType.Down) {
      this.expandPressedIndex = index;
    } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
      if (this.expandPressedIndex === index) {
        this.expandPressedIndex = -1;
      }
    }
  }

  private resetPress(): void {
    this.pressedKey = '';
    this.bubbleVisible = false;
    this.choiceVisible = false;
    this.choiceChars = [];
    this.pressLong = false;
    this.pressMoved = false;
    this.pressChoices = [];
    this.pressCommand = '';
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      Column() {
        // 常用语编辑条固定在键盘上方，面板已加高，原键盘按键不会被压缩
        if (this.shortcutEditing) {
          this.shortcutEditorStrip()
        }
        // 拼音预览常显，菜单栏位置不随面板切换跳动
        this.previewBar()
        if (this.candidatesExpanded) {
          // 展开候选面板盖住候选栏与键盘，只留上面的编码预览
          this.candidateExpandPanel()
        } else {
          if (!this.shortcutEditing && this.panelMode === PanelMode.SHORTCUTS) {
            // 常用语列表页：拼音栏保持在上，同一个菜单栏槽位换成专属工具栏（返回+标题、加号）
            this.shortcutToolbar()
          } else if (this.candidates.length === 0) {
            this.menuBar()
          } else {
            this.candidateBar()
          }

          if (this.panelMode === PanelMode.LETTERS) {
            if (this.layoutMode === LayoutMode.QWERTY) {
              this.qwertyPanel()
            } else {
              this.t9Panel()
            }
          } else if (this.panelMode === PanelMode.NUMBER) {
            this.numberPanel()
          } else if (this.panelMode === PanelMode.SYMBOLS) {
            this.symbolPanel()
          } else if (this.panelMode === PanelMode.EMOJI) {
            this.emojiPanel()
          } else if (this.panelMode === PanelMode.LAYOUTS) {
            this.layoutPanel()
          } else if (this.panelMode === PanelMode.SHORTCUTS) {
            this.shortcutPanel()
          } else if (this.panelMode === PanelMode.CLIPBOARD) {
            this.clipboardPanel()
          } else {
            this.settingsPanel()
          }
        }
      }
      .width('100%')
      .height('100%')
      // 整块面板再垫一层底色，避免个别子节点透明时透出输入法窗口的黑底
      .backgroundColor(PANEL_BG)

      if (this.bubbleVisible) {
        this.charBubble()
      }
      if (this.choiceVisible) {
        this.choiceBubble()
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(PANEL_BG)
    .onAreaChange((oldArea: Area, newArea: Area) => this.onPanelArea(newArea))
  }

  // 单击气泡：与按键同宽并浮在按键上方，避免遮挡手指
  @Builder
  charBubble() {
    Text(this.bubbleLabel)
      .fontSize(this.bubbleLabel.length > 1 ? 16 : 25)
      .fontColor(KEY_COLOR)
      .width(Math.max(this.pressKeyW + 16, 44))
      .height(58)
      .textAlign(TextAlign.Center)
      .borderRadius(10)
      .backgroundColor('#FFFFFF')
      .shadow({ radius: 2, color: '#4D000000', offsetX: 0, offsetY: 0 })
      .position({ x: this.bubbleX, y: this.bubbleY })
  }

  // 长按气泡：白底黑字，选中项为蓝色圆角块白字（对齐 iOS）
  @Builder
  choiceBubble() {
    Row() {
      ForEach(this.choiceChars, (item: string, index: number) => {
        Text(item)
          .fontSize(25)
          .fontWeight(this.choiceIndex === index ? FontWeight.Medium : FontWeight.Normal)
          .fontColor(this.choiceIndex === index ? '#FFFFFF' : KEY_COLOR)
          .width(34)
          .height(42)
          .textAlign(TextAlign.Center)
          .borderRadius(3)
          .backgroundColor(this.choiceIndex === index ? '#2891FF' : '#00000000')
      }, (item: string, index: number) => `choice-${index}-${item}`)
    }
    .height(52)
    .padding({ left: 4, right: 4 })
    .borderRadius(4)
    .backgroundColor('#FFFFFF')
    .shadow({ radius: 2, color: '#4D000000', offsetX: 0, offsetY: 0 })
    .position({ x: this.bubbleX, y: this.bubbleY })
  }

  // 没有候选词时，候选栏位置显示工具栏（语燕设置、表情、收起键盘），与 iOS 一致
  @Builder
  menuBar() {
    Row() {
      Row() {
        Image(this.inSettingsTree() ?
          $r('app.media.logo') : $r('app.media.kb_logo_inactive'))
          .width(28)
          .height(28)
      }
      .width(44)
      .height('100%')
      .justifyContent(FlexAlign.Center)
      .onClick(() => this.toggleSettingsPanel())

      Blank()

      Row() {
        Image(this.panelMode === PanelMode.EMOJI ?
          $r('app.media.kb_emoji_active') : $r('app.media.kb_emoji'))
          .width(24)
          .height(24)
      }
      .width(40)
      .height('100%')
      .justifyContent(FlexAlign.Center)
      .onClick(() => this.dispatch(KeyboardCommand.EMOJI_TOGGLE))

      Divider()
        .vertical(true)
        .height(24)
        .strokeWidth(1)
        .color('#D4D9E0')

      Row() {
        Image($r('app.media.kb_hide'))
          .width(24)
          .height(24)
      }
      .width(47)
      .height('100%')
      .justifyContent(FlexAlign.Center)
      .onClick(() => this.dispatch(KeyboardCommand.HIDE))
    }
    .width('100%')
    .height(42)
    .padding({ right: 2 })
    .backgroundColor('#F7F7F7')
  }

  @Builder
  previewBar() {
    Row() {
      Text(this.preview)
        .fontSize(14)
        .fontColor('#6B7078')
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .width('100%')
    .height(26)
    .padding({ left: 14, right: 14 })
    .backgroundColor('#F5F5F5')
  }

  // 常用语列表工具栏：左侧返回+标题，右侧加号，替换键盘菜单栏（对齐 iOS）
  @Builder
  shortcutToolbar() {
    Row() {
      Row() {
        Image($r('app.media.kb_shortcut_back'))
          .width(15)
          .height(15)
        Text('常用语')
          .fontSize(16)
          .fontColor(KEY_COLOR)
          .margin({ left: 6 })
      }
      .height('100%')
      .padding({ left: 14, right: 12 })
      .alignItems(VerticalAlign.Center)
      .onClick(() => this.closeShortcutPanel())

      Blank()

      Row() {
        Image($r('app.media.kb_shortcut_add'))
          .width(24)
          .height(24)
      }
      .width(44)
      .height('100%')
      .justifyContent(FlexAlign.Center)
      .margin({ right: 6 })
      .onClick(() => this.enterShortcutEditor())
    }
    .width('100%')
    .height(42)
    .backgroundColor(Color.White)
    .border({ width: { bottom: 0.5 }, color: '#DBE2EC' })
  }

  @Builder
  candidateBar() {
    Row() {
      List() {
        ForEach(this.candidates, (candidate: string, index: number) => {
          ListItem() {
            Text(candidate)
              .fontSize(this.candidateFontSize)
              .fontColor(KEY_COLOR)
              .height('100%')
              .padding({ left: 10, right: 10 })
              .gesture(
                GestureGroup(GestureMode.Exclusive,
                  LongPressGesture({ repeat: false, duration: 400 })
                    .onAction(() => this.onCandidateLongPress(index)),
                  TapGesture()
                    .onAction(() => this.dispatch(KeyboardCommand.candidate(index)))
                )
              )
          }
        }, (candidate: string, index: number) => `${this.pageNo}-${index}-${candidate}`)
      }
      .listDirection(Axis.Horizontal)
      .scrollBar(BarState.Off)
      .alignListItem(ListItemAlign.Start)
      .layoutWeight(1)
      if (this.candidatesFromEngine) {
        Row() {
          Image($r('app.media.kb_arr_right'))
            .width(20)
            .height(20)
            .objectFit(ImageFit.Contain)
        }
        .width(48)
        .height('100%')
        .justifyContent(FlexAlign.Center)
        .backgroundColor(Color.White)
        .shadow({ radius: 3, color: '#91A9B1C1', offsetX: 0, offsetY: 1 })
        .onClick(() => this.dispatch(KeyboardCommand.CANDIDATE_PANEL))
      }
    }
    .width('100%')
    .height(42)
    .padding({ left: 12, right: 0 })
    .backgroundColor('#F5F5F5')
  }

  // 展开候选面板
  // 左列候选拼音（九键）+ 中间整屏候选网格 + 右列 删除/重输/上翻/下翻/返回
  @Builder
  candidateExpandPanel() {
    Row() {
      if (this.pinyinList.length > 0) {
        Column() {
          List() {
            ForEach(this.pinyinList, (item: string, index: number) => {
              ListItem() {
                this.leftCell(item, index)
              }
            }, (item: string, index: number) => `expand-pinyin-${index}-${item}`)
          }
          .layoutWeight(1)
          .width('100%')
          .scrollBar(BarState.Off)
          .divider({ strokeWidth: 0.5, color: '#AEB3BA' })
        }
        .width(CANDIDATE_PANEL_SIDE_WIDTH)
        .height('100%')
        .backgroundColor(FUNCTION_BG)
      }

      Scroll(this.expandScroller) {
        Column() {
          ForEach(this.candidateRows(), (row: CandidateCell[], rowIndex: number) => {
            Row() {
              ForEach(row, (cell: CandidateCell, colIndex: number) => {
                Text(this.candidates[cell.index])
                  .fontSize(this.candidateFontSize)
                  .fontColor(KEY_COLOR)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  // iOS 一行内的格子等宽平分（span 只决定一行能放几个），长词也能完整展示
                  .layoutWeight(1)
                  .height(this.candidateRowHeight())
                  .textAlign(TextAlign.Center)
                  .backgroundColor(this.expandPressedIndex === cell.index ? KEY_PRESSED : KEY_BG)
                  .border({
                    width: { right: colIndex === row.length - 1 ? 0 : 0.5, bottom: 0.5 },
                    color: '#DBE2EC'
                  })
                  .onTouch((event: TouchEvent) => this.trackExpandPress(cell.index, event))
                  .gesture(
                    GestureGroup(GestureMode.Exclusive,
                      LongPressGesture({ repeat: false, duration: 400 })
                        .onAction(() => {
                          this.expandPressedIndex = -1;
                          this.onCandidateLongPress(cell.index);
                        }),
                      TapGesture()
                        .onAction(() => {
                          this.expandPressedIndex = -1;
                          this.dispatch(KeyboardCommand.candidate(cell.index));
                        })
                    )
                  )
              }, (cell: CandidateCell) => `expand-cell-${cell.index}-${this.candidates[cell.index]}`)
            }
            .width('100%')
            .height(this.candidateRowHeight())
          }, (row: CandidateCell[], rowIndex: number) => `expand-row-${rowIndex}-${row.length}-${row[0].index}`)
        }
        .width('100%')
        .onAreaChange((oldArea: Area, newArea: Area) => {
          const height: number = Number(newArea.height);
          const grown: boolean = height > Number(oldArea.height) + 0.5;
          if (height > 0 && height !== this.expandContentHeight) {
            this.expandContentHeight = height;
          }
          // 续取的一批已经排好版，这时滚动范围才是新的
          if (grown) {
            this.loadingMore = false;
            if (this.pendingGrowScroll) {
              setTimeout(() => {
                this.flushPendingGrowScroll();
              }, 0);
            }
          }
        })
      }
      .layoutWeight(1)
      .height('100%')
      .scrollBar(BarState.Off)
      .align(Alignment.TopStart)
      .backgroundColor(KEY_BG)
      .onDidScroll((xOffset: number, yOffset: number) => {
        // 回调参数是每帧滚动增量，绝对位置要以 Scroller 为准；滑到接近底部自动续取
        this.maybeLoadMoreCandidates();
      })
      .onScrollStop(() => {
        this.maybeLoadMoreCandidates();
      })
      .onAreaChange((oldArea: Area, newArea: Area) => {
        const width: number = Number(newArea.width);
        const height: number = Number(newArea.height);
        if (width > 0 && width !== this.expandGridWidth) {
          this.expandGridWidth = width;
        }
        if (height > 0 && height !== this.expandGridHeight) {
          this.expandGridHeight = height;
        }
      })

      Column({ space: 4 }) {
        this.sideIconKey($r('app.media.kb_del'), KeyboardCommand.BACKSPACE, SIDE_KEY_BG, true)
        this.sideTextKey('重输', KeyboardCommand.RESET, SIDE_KEY_BG, KEY_COLOR)
        this.sideIconKey($r('app.media.kb_arr_up'), KeyboardCommand.PAGE_UP, SIDE_KEY_BG, true)
        this.sideIconKey($r('app.media.kb_arr_down'), KeyboardCommand.PAGE_DOWN, SIDE_KEY_BG, true)
        this.sideTextKey('返回', KeyboardCommand.CANDIDATE_PANEL, SIDE_KEY_BG, ACCENT_COLOR)
      }
      .width(CANDIDATE_PANEL_SIDE_WIDTH)
      .height('100%')
    }
    .layoutWeight(1)
    .width('100%')
    .padding({ top: 4, bottom: 4 })
    .backgroundColor(PANEL_BG)
  }

  @Builder
  qwertyPanel() {
    Column({ space: 5 }) {
      Row() {
        ForEach(QWERTY_ROW_TOP, (key: string) => {
          this.keyCap(key)
        }, (key: string) => key)
      }
      .layoutWeight(1)
      .width('100%')

      Row() {
        ForEach(QWERTY_ROW_MIDDLE, (key: string) => {
          this.keyCap(key)
        }, (key: string) => key)
      }
      .layoutWeight(1)
      .width('96%')

      Row() {
        if (this.englishMode) {
          this.shiftKey(1.3)
        } else {
          this.weightKey('分词', 1.3, FUNCTION_BG, KeyboardCommand.APOSTROPHE)
        }
        ForEach(QWERTY_ROW_BOTTOM, (key: string) => {
          this.keyCap(key)
        }, (key: string) => key)
        this.deleteKey(1.3)
      }
      .layoutWeight(1)
      .width('100%')

      Row() {
        this.weightKey('123', 1.3, FUNCTION_BG, KeyboardCommand.NUMBER)
        this.weightKey('符', 1.3, FUNCTION_BG, KeyboardCommand.SYMBOLS)
        this.weightKey('，', 1.0, KEY_BG, KeyboardCommand.COMMA)
        this.spaceKey(2.3)
        this.weightKey('。', 1.0, KEY_BG, KeyboardCommand.PERIOD)
        this.langToggleKey(1.3, 2)
        this.enterKey(1.8)
      }
      .layoutWeight(1)
      .width('100%')
    }
    .layoutWeight(1)
    .width('100%')
    .padding({ left: 4, right: 4, top: 5, bottom: 5 })
  }

  @Builder
  t9Panel() {
    Row({ space: 6 }) {
      Column() {
        List() {
          if (this.pinyinCode.length > 0) {
            ForEach(this.pinyinList, (item: string, index: number) => {
              ListItem() {
                this.leftCell(item, index)
              }
            }, (item: string, index: number) => `pinyin-${index}-${item}`)
          } else {
            ForEach(T9_PUNCTUATIONS, (item: string, index: number) => {
              ListItem() {
                this.leftCell(item, index)
              }
            }, (item: string, index: number) => `punct-${index}-${item}`)
          }
        }
        .layoutWeight(1)
        .width('100%')
        .scrollBar(BarState.Off)
        .divider({ strokeWidth: 0.5, color: '#AEB3BA' })
      }
      .width('16%')
      .height('100%')
      .backgroundColor(FUNCTION_BG)
      .borderRadius(6)

      Column({ space: 5 }) {
        Row({ space: 6 }) {
          Column({ space: 5 }) {
            ForEach(T9_ROWS, (row: number[]) => {
              Row({ space: 6 }) {
                ForEach(row, (index: number) => {
                  this.t9Key(index)
                }, (index: number) => `t9-${index}`)
              }
              .layoutWeight(1)
              .width('100%')
            }, (row: number[], rowIndex: number) => `t9-row-${rowIndex}`)
          }
          .layoutWeight(1)
          .height('100%')

          Column({ space: 5 }) {
            this.t9SideIconKey($r('app.media.kb_del'))
            this.t9SideKey('重输', KeyboardCommand.RESET)
            this.t9SideKey('123', KeyboardCommand.NUMBER)
          }
          .width('19%')
          .height('100%')
        }
        .layoutWeight(3)
        .width('100%')

        Row({ space: 6 }) {
          this.t9BottomKey('符号', 16, FUNCTION_BG, KeyboardCommand.SYMBOLS)
          this.spaceKey(45)
          this.langToggleKey(16, 0)
          this.enterKey(23)
        }
        .layoutWeight(1)
        .width('100%')
      }
      .layoutWeight(1)
      .height('100%')
    }
    .layoutWeight(1)
    .width('100%')
    .padding({ left: 4, right: 4, top: 6, bottom: 6 })
  }

  // 底部分类标签条：iOS 为满高分段控件，选中段略深、段间竖分隔线（YYIHorizontalScrollView）
  @Builder
  categoryBar(kind: string) {
    Scroll() {
      Row() {
        ForEach(this.categoryTitles(kind), (title: string, index: number) => {
          // iOS 把第一个「常用」分类画成图标（yyi_common_icon）
          if (title === '常用') {
            Row() {
              Image($r('app.media.kb_common_icon'))
                .width(20)
                .height(20)
                .objectFit(ImageFit.Contain)
            }
            .height('100%')
            .padding({ left: 16, right: 16 })
            .justifyContent(FlexAlign.Center)
            .backgroundColor(this.categoryIndex(kind) === index ? CATEGORY_ACTIVE : CATEGORY_BG)
            .onClick(() => this.pickCategory(kind, index))
          } else {
            Text(title)
              .fontSize(14)
              .fontColor(CATEGORY_TEXT)
              .height('100%')
              .padding({ left: 16, right: 16 })
              .textAlign(TextAlign.Center)
              .backgroundColor(this.categoryIndex(kind) === index ? CATEGORY_ACTIVE : CATEGORY_BG)
              .border({
                width: { right: index === this.categoryTitles(kind).length - 1 ||
                  this.categoryIndex(kind) === index ? 0 : 0.5 },
                color: '#D5D9E0'
              })
              .onClick(() => this.pickCategory(kind, index))
          }
        }, (title: string, index: number) => `cat-${kind}-${index}-${title}`)
      }
      .height('100%')
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .height('100%')
    .padding(2)
    .backgroundColor(CATEGORY_BG)
    .borderRadius(6)
    .scrollable(ScrollDirection.Horizontal)
    .scrollBar(BarState.Off)
  }

  // 符号面板（对齐 iOS YYISymbolKeyboardView）：
  // 中间 4 行流式网格纵向滚动（白底无缝格子）+ 右侧竖排 5 键（删除/上翻/下翻/锁定/返回）+ 底部分类栏
  @Builder
  symbolPanel() {
    Row({ space: 4 }) {
      Column({ space: 4 }) {
        Scroll(this.symbolScroller) {
          Flex({ wrap: FlexWrap.Wrap }) {
            ForEach(this.symbolItems(), (item: string, index: number) => {
              Text(item)
                .fontSize(20)
                .fontColor(KEY_COLOR)
                .maxLines(1)
                .width(this.symbolCellWidth(item))
                .height(this.symbolCellHeight())
                .textAlign(TextAlign.Center)
                .backgroundColor(this.symbolPressedIndex === index ? KEY_PRESSED : KEY_BG)
                .onTouch((event: TouchEvent) => this.trackGridPress(Recents.KIND_SYMBOL, index, event))
                .onClick(() => this.tapSymbol(item))
            }, (item: string, index: number) => `sym-${this.symbolCategory}-${index}-${item}`)
          }
          .width('100%')
        }
        .layoutWeight(1)
        .width('100%')
        .scrollBar(BarState.Off)
        .align(Alignment.TopStart)
        .backgroundColor(KEY_BG)
        .borderRadius(6)
        .onAreaChange((oldArea: Area, newArea: Area) => {
          const height: number = Number(newArea.height);
          if (height > 0 && height !== this.symbolGridHeight) {
            this.symbolGridHeight = height;
          }
        })

        Row() {
          this.categoryBar(Recents.KIND_SYMBOL)
        }
        .width('100%')
        .height(42)
        .alignItems(VerticalAlign.Center)
      }
      .layoutWeight(1)
      .height('100%')

      Column({ space: 4 }) {
        this.sideIconKey($r('app.media.kb_del'), KeyboardCommand.BACKSPACE, SIDE_KEY_BG, true)
        this.sideIconKey($r('app.media.kb_arr_up'), KeyboardCommand.SYMBOL_PAGE_UP, SIDE_KEY_BG, true)
        this.sideIconKey($r('app.media.kb_arr_down'), KeyboardCommand.SYMBOL_PAGE_DOWN, SIDE_KEY_BG, true)
        this.lockKey()
        this.sideTextKey('返回', KeyboardCommand.LETTERS, SIDE_KEY_BG, ACCENT_COLOR)
      }
      .width('19%')
      .height('100%')
    }
    .layoutWeight(1)
    .width('100%')
    .padding({ left: 4, right: 4, top: 4, bottom: 4 })
    .backgroundColor(SYMBOL_PANEL_BG)
  }

  // 表情面板（对齐 iOS YYIEmojiViewController）：
  // 4 行 x 8 列纵向滚动网格，删除键悬浮在网格右上角，底部左侧分类标签 + 右侧返回
  @Builder
  emojiPanel() {
    Column({ space: 4 }) {
      Stack({ alignContent: Alignment.TopEnd }) {
        Scroll(this.emojiScroller) {
          Flex({ wrap: FlexWrap.Wrap }) {
            ForEach(this.emojiDisplayItems(), (item: string, index: number) => {
              if (item.length === 0) {
                Text('')
                  .width(this.emojiCellWidth())
                  .height(this.emojiCellHeight())
              } else {
                Text(item)
                  .fontSize(26)
                  .maxLines(1)
                  .width(this.emojiCellWidth())
                  .height(this.emojiCellHeight())
                  .textAlign(TextAlign.Center)
                  .backgroundColor(this.emojiPressedIndex === index ? KEY_PRESSED : '#00000000')
                  .onTouch((event: TouchEvent) => this.trackGridPress(Recents.KIND_EMOJI, index, event))
                  .onClick(() => this.tapEmoji(item))
              }
            }, (item: string, index: number) => `emoji-${this.emojiCategory}-${index}-${item}`)
          }
          .width('100%')
        }
        .width('100%')
        .height('100%')
        .scrollBar(BarState.Off)
        .align(Alignment.TopStart)
        .backgroundColor(KEY_BG)
        .borderRadius(6)
        .onAreaChange((oldArea: Area, newArea: Area) => {
          const width: number = Number(newArea.width);
          const height: number = Number(newArea.height);
          if (width > 0 && width !== this.emojiGridWidth) {
            this.emojiGridWidth = width;
          }
          if (height > 0 && height !== this.emojiGridHeight) {
            this.emojiGridHeight = height;
          }
        })

        // 删除键悬浮在网格第一行最右格上方，iOS 用白底 + #A9B1C1 20% 遮罩，左侧大圆角
        Row() {
          Image($r('app.media.kb_del'))
            .width(26)
            .height(19)
            .objectFit(ImageFit.Contain)
        }
        .width(this.emojiCellWidth())
        .height(this.emojiCellHeight())
        .justifyContent(FlexAlign.Center)
        .alignItems(VerticalAlign.Center)
        .backgroundColor('#F2F4F7')
        .borderRadius({ topLeft: 16, bottomLeft: 16 })
        .stateStyles({ pressed: { .backgroundColor('#DDE2E9') } })
        .onTouch((event: TouchEvent) => this.handleDeleteTouch(event))
      }
      .layoutWeight(1)
      .width('100%')

      Row() {
        Row() {
          this.categoryBar(Recents.KIND_EMOJI)
        }
        .layoutWeight(1)
        .height('100%')

        Text('返回')
          .fontSize(14)
          .fontColor(ACCENT_COLOR)
          .width(60)
          .height('100%')
          .textAlign(TextAlign.Center)
          .borderRadius(6)
          .backgroundColor(CATEGORY_BG)
          .stateStyles({ pressed: { .backgroundColor(CATEGORY_ACTIVE) } })
          .onClick(() => this.dispatch(KeyboardCommand.LETTERS))
      }
      .width('100%')
      .height(42)
      .alignItems(VerticalAlign.Center)
    }
    .layoutWeight(1)
    .width('100%')
    .padding({ left: 4, right: 4, top: 4, bottom: 4 })
    .backgroundColor(EMOJI_PANEL_BG)
  }

  // 数字键盘（对齐 iOS YYINumKeyboardView）：
  // 左列可滚动标点 + 中间九宫格 + 右列功能键 + 底部「符号 / 0 / 空格」，与符号键盘完全分离
  @Builder
  numberPanel() {
    Row({ space: 6 }) {
      Column() {
        List() {
          ForEach(NUM_PUNCTUATIONS, (item: string) => {
            ListItem() {
              Text(item)
                .fontSize(18)
                .fontColor(KEY_COLOR)
                .width('100%')
                .height(36)
                .textAlign(TextAlign.Center)
                .backgroundColor(this.sideKeyPressed === `num-punct-${item}` ? '#FFFFFF' : '#00000000')
                .onTouch((event: TouchEvent) => this.trackSidePress(`num-punct-${item}`, event))
                .onClick(() => this.dispatch(KeyboardCommand.raw(item)))
            }
          }, (item: string) => `num-punct-${item}`)
        }
        .layoutWeight(1)
        .width('100%')
        .scrollBar(BarState.Off)
        .divider({ strokeWidth: 0.5, color: '#A9AEB5' })
      }
      .width('16%')
      .height('100%')
      .backgroundColor(FUNCTION_BG)
      .borderRadius(6)

      Column({ space: 5 }) {
        // 与九宫格一致：外层 Row 固定 3 份高度，内层列显式 100% 高度，
        // 数字键据此按行均分，避免百分比高度回落到整列导致按键放大重叠
        Row({ space: 6 }) {
          Column({ space: 5 }) {
            ForEach(NUM_ROWS, (row: string[], rowIndex: number) => {
              Row({ space: 6 }) {
                ForEach(row, (digit: string) => {
                  Column() {
                    Text(digit)
                      .fontSize(22)
                      .fontColor(KEY_COLOR)
                  }
                  .layoutWeight(1)
                  .height('100%')
                  .justifyContent(FlexAlign.Center)
                  .borderRadius(6)
                  .backgroundColor(KEY_BG)
                  .stateStyles({ pressed: { .backgroundColor(KEY_PRESSED) } })
                  .onClick(() => this.dispatch(KeyboardCommand.raw(digit)))
                }, (digit: string) => `num-${rowIndex}-${digit}`)
              }
              .layoutWeight(1)
              .width('100%')
            }, (row: string[], rowIndex: number) => `num-row-${rowIndex}`)
          }
          .layoutWeight(1)
          .height('100%')
        }
        .layoutWeight(3)
        .width('100%')

        Row({ space: 6 }) {
          this.numberBottomKey('符号', FUNCTION_BG, KeyboardCommand.SYMBOLS)
          this.numberBottomKey('0', KEY_BG, KeyboardCommand.raw('0'))
          this.numberSpaceKey()
        }
        .layoutWeight(1)
        .width('100%')
      }
      .layoutWeight(1)
      .height('100%')

      Column({ space: 5 }) {
        this.sideIconKey($r('app.media.kb_del'), KeyboardCommand.BACKSPACE, KEY_BG, true)
        this.sideTextKey('@', KeyboardCommand.raw('@'), KEY_BG, KEY_COLOR)
        this.sideTextKey('返回', KeyboardCommand.LETTERS, KEY_BG, KEY_COLOR)
        this.sideEnterKey()
      }
      .width('16%')
      .height('100%')
    }
    .layoutWeight(1)
    .width('100%')
    .padding({ left: 4, right: 4, top: 6, bottom: 6 })
    .backgroundColor(PANEL_BG)
  }

  // 键盘内设置入口，与 iOS 一致为图标网格；顶部对齐、无标题行，返回靠菜单栏的语燕按钮
  @Builder
  settingsPanel() {
    Row() {
      this.settingEntry($r('app.media.kb_setting_emoji'), '表情', KeyboardCommand.EMOJI, true)
      this.settingEntry($r('app.media.kb_setting_layout'), '键盘选择', KeyboardCommand.LAYOUTS, true)
      this.settingEntry($r('app.media.kb_setting_clipboard'), '剪贴板', KeyboardCommand.CLIPBOARD, !this.incognito)
      this.settingEntry($r('app.media.kb_setting_shortcut'), '常用语', KeyboardCommand.SHORTCUTS, !this.incognito)
      this.settingEntry($r('app.media.kb_setting_more'), '更多设置', KeyboardCommand.MORE_SETTINGS, true)
    }
    .layoutWeight(1)
    .width('100%')
    .alignItems(VerticalAlign.Top)
    .padding({ top: 20 })
    .backgroundColor('#F5F5F5')
  }

  @Builder
  settingEntry(icon: Resource, label: string, command: string, enabled: boolean) {
    Column() {
      Image(icon)
        .width(32)
        .height(32)
        .objectFit(ImageFit.Contain)
      Text(label)
        .fontSize(12)
        .fontColor(KEY_COLOR)
        .margin({ top: 8 })
    }
    .layoutWeight(1)
    .justifyContent(FlexAlign.Center)
    .opacity(enabled ? 1 : 0.4)
    .onClick(() => {
      if (!enabled) {
        this.showTip('无痕模式下已禁用该功能');
        return;
      }
      this.dispatch(command);
    })
  }

  // 键盘选择：不带标题行，返回靠菜单栏的语燕按钮
  @Builder
  layoutPanel() {
    Row({ space: 20 }) {
      this.layoutOption(Settings.LAYOUT_T9, '拼音九键')
      this.layoutOption(Settings.LAYOUT_QWERTY, '拼音全键')
    }
    .layoutWeight(1)
    .width('100%')
    .padding({ left: 20, top: 20 })
    .alignItems(VerticalAlign.Top)
    .backgroundColor('#F5F5F5')
  }

  // 常用语：点击上屏，左滑编辑/删除；新增与编辑都在面板内用自托管输入完成
  @Builder
  shortcutPanel() {
    Column() {
      if (this.shortcutList.length === 0) {
        Column({ space: 6 }) {
          Text('暂无常用语')
            .fontSize(15)
            .fontColor(KEY_COLOR)
          Text('点右上角 + 号创建，左滑条目可编辑或删除')
            .fontSize(12)
            .fontColor(SUB_COLOR)
        }
        .layoutWeight(1)
        .width('100%')
        .justifyContent(FlexAlign.Center)
      } else {
        List() {
          ForEach(this.shortcutList, (item: ShortcutItem) => {
            ListItem() {
              Row() {
                Text(item.content)
                  .fontSize(15)
                  .fontColor(KEY_COLOR)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .layoutWeight(1)
                Text(Shortcuts.displayCode(item.codes))
                  .fontSize(12)
                  .fontColor(SUB_COLOR)
                  .margin({ left: 8 })
              }
              .width('100%')
              .height(44)
              .padding({ left: 12, right: 12 })
              .onClick(() => this.dispatch(KeyboardCommand.raw(item.content)))
            }
            .swipeAction({
              end: {
                builder: () => {
                  this.shortcutSwipe(item)
                }
              }
            })
          }, (item: ShortcutItem) => item.content)
        }
        .layoutWeight(1)
        .width('100%')
        .scrollBar(BarState.Off)
        .divider({ strokeWidth: 1, color: '#DBE2EC', startMargin: 12, endMargin: 12 })
      }
    }
    .layoutWeight(1)
    .width('100%')
    .backgroundColor('#F7F7F7')
  }

  @Builder
  shortcutSwipe(item: ShortcutItem) {
    Row() {
      Row() {
        Text('编辑')
          .fontSize(14)
          .fontColor(Color.White)
      }
      .width(60)
      .height('100%')
      .backgroundColor(ACCENT_COLOR)
      .justifyContent(FlexAlign.Center)
      .onClick(() => this.enterShortcutEditor(item))

      Row() {
        Text('删除')
          .fontSize(14)
          .fontColor(Color.White)
      }
      .width(60)
      .height('100%')
      .backgroundColor('#FF3B30')
      .justifyContent(FlexAlign.Center)
      .onClick(() => this.deleteShortcut(item))
    }
    .height('100%')
  }

  // 常用语编辑条：标题/取消/保存 + 编码与内容两个并排输入框（对齐 iOS）
  @Builder
  shortcutEditorStrip() {
    Column() {
      Row() {
        Text(this.editorOrigin.length > 0 ? '编辑常用语' : '添加常用语')
          .fontSize(13)
          .fontColor(SUB_COLOR)
        Blank()
        Text('取消')
          .fontSize(13)
          .fontColor(SUB_COLOR)
          .padding({ left: 10, right: 10 })
          .onClick(() => this.cancelShortcutEditor())
        Text('保存')
          .fontSize(13)
          .fontWeight(this.canSaveShortcut() ? FontWeight.Medium : FontWeight.Normal)
          .fontColor(this.canSaveShortcut() ? ACCENT_COLOR : SUB_COLOR)
          .padding({ left: 10, right: 10 })
          .onClick(() => this.saveShortcut())
      }
      .width('100%')
      .height(30)
      .padding({ left: 16, right: 16 })

      Row() {
        // 编码框：固定宽度，只收字母数字，超长露尾部
        Row() {
          Text(this.editorCodes.length === 0 ? '快捷码' : this.codePreview())
            .fontSize(14)
            .fontColor(this.editorCodes.length === 0 ? SUB_COLOR : KEY_COLOR)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .width(60)
        .height(40)
        .padding({ left: 8, right: 8 })
        .alignItems(VerticalAlign.Center)
        .justifyContent(this.editorCodes.length === 0 ? FlexAlign.Start : FlexAlign.End)
        .borderRadius(6)
        .borderWidth(1)
        .borderColor(this.editorField === EDITOR_FIELD_CODE ? ACCENT_COLOR : '#DDDDDD')
        .backgroundColor(Color.White)
        .onClick(() => this.setEditorField(EDITOR_FIELD_CODE))

        // 内容框：单行横向滚动，光标随点击定位并保持在可视区内
        Stack({ alignContent: Alignment.TopStart }) {
          if (this.editorContent.length === 0) {
            Row() {
              Text('常用语内容')
                .fontSize(14)
                .fontColor(SUB_COLOR)
            }
            .width('100%')
            .height('100%')
            .alignItems(VerticalAlign.Center)
            .onClick((event: ClickEvent) => this.onContentTap(event))
          } else {
            Scroll(this.contentScroller) {
              Row() {
                Text(this.contentPrefix())
                  .fontSize(14)
                  .fontColor(KEY_COLOR)
                  .maxLines(1)
                if (this.showsContentCaret()) {
                  Column()
                    .width(2)
                    .height(18)
                    .borderRadius(1)
                    .backgroundColor(ACCENT_COLOR)
                }
                Text(this.contentSuffix())
                  .fontSize(14)
                  .fontColor(KEY_COLOR)
                  .maxLines(1)
              }
              .height('100%')
              .alignItems(VerticalAlign.Center)
            }
            .scrollable(ScrollDirection.Horizontal)
            .scrollBar(BarState.Off)
            // 滚动由光标驱动，触摸用于定位光标
            .enableScrollInteraction(false)
            .width('100%')
            .height('100%')
            .onAreaChange((oldArea: Area, newArea: Area) => {
              this.contentFieldWidth = Number(newArea.width);
              this.ensureCaretVisible();
            })
            .onClick((event: ClickEvent) => this.onContentTap(event))
          }
        }
        .layoutWeight(1)
        .height(40)
        .margin({ left: 8 })
        .padding({ left: 8, right: 8 })
        .borderRadius(6)
        .borderWidth(1)
        .borderColor(this.editorField === EDITOR_FIELD_CONTENT ? ACCENT_COLOR : '#DDDDDD')
        .backgroundColor(Color.White)
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 8 })
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .height(EDITOR_STRIP_HEIGHT_VP)
    .alignItems(HorizontalAlign.Start)
    .backgroundColor('#FFFFFF')
  }

  // 剪贴板：顶部粘贴控件由系统授权读取，历史点条目上屏、右侧删除
  @Builder
  clipboardPanel() {
    Column() {
      Row() {
        if (this.pasteboardGranted) {
          Text('复制文字后会自动收录')
            .fontSize(12)
            .fontColor(SUB_COLOR)
        } else {
          PasteButton({ icon: PasteIconStyle.LINES, text: PasteDescription.PASTE, buttonType: ButtonType.Capsule })
            .onClick(() => this.readSystemClipboard())
        }
        Blank()
        if (this.clipboardList.length > 0) {
          Text('清空')
            .fontSize(13)
            .fontColor('#3478F6')
            .padding({ left: 10, right: 10 })
            .onClick(() => this.dispatch(KeyboardCommand.CLEAR_CLIPBOARD))
        }
      }
      .width('100%')
      .height(48)
      .padding({ left: 16, right: 16 })

      if (this.clipboardList.length === 0) {
        Column({ space: 6 }) {
          Text('暂无剪贴板记录')
            .fontSize(15)
            .fontColor(KEY_COLOR)
          Text(this.pasteboardGranted ? '复制文字后会自动出现在这里' : '点击上方「粘贴」读取系统剪贴板')
            .fontSize(12)
            .fontColor(SUB_COLOR)
        }
        .layoutWeight(1)
        .width('100%')
        .justifyContent(FlexAlign.Center)
      } else {
        List() {
          ForEach(this.clipboardList, (item: ClipboardItem) => {
            ListItem() {
              Row() {
                Row() {
                  Text(item.content)
                    .fontSize(14)
                    .fontColor(KEY_COLOR)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                    .layoutWeight(1)
                }
                .layoutWeight(1)
                .height('100%')
                .onClick(() => this.dispatch(KeyboardCommand.raw(item.content)))

                Text('×')
                  .fontSize(18)
                  .fontColor(SUB_COLOR)
                  .width(40)
                  .height('100%')
                  .textAlign(TextAlign.Center)
                  .onClick(() => this.dispatch(KeyboardCommand.clipboardRemove(item.id)))
              }
              .width('100%')
              .height(44)
              .padding({ left: 16 })
            }
          }, (item: ClipboardItem) => `${item.id}_${item.content}`)
        }
        .layoutWeight(1)
        .width('100%')
        .scrollBar(BarState.Off)
        .divider({ strokeWidth: 0.5, color: '#E5E5E5', startMargin: 16 })
      }
    }
    .layoutWeight(1)
    .width('100%')
    .backgroundColor('#FFFFFF')
  }

  @Builder
  layoutOption(layout: number, label: string) {
    Column() {
      Column() {
        this.layoutPreview(layout)
      }
      .width(84)
      .height(56)
      .borderRadius(6)
      .backgroundColor('#C6CAD1')
      .justifyContent(FlexAlign.Center)

      Text(label)
        .fontSize(12)
        .fontColor(KEY_COLOR)
        .margin({ top: 6 })
    }
    .width(104)
    .padding({ top: 8, bottom: 8 })
    .borderRadius(10)
    .backgroundColor(this.isCurrentLayout(layout) ? '#E5EFFF' : KEY_BG)
    .border({ width: 1.5, color: this.isCurrentLayout(layout) ? '#3478F6' : '#00000000' })
    .onClick(() => this.dispatch(KeyboardCommand.layout(layout)))
  }

  @Builder
  layoutPreview(layout: number) {
    if (layout === Settings.LAYOUT_T9) {
      Row({ space: 3 }) {
        Column()
          .width(12)
          .height(48)
          .borderRadius(3)
          .backgroundColor('#B9BEC6')
        Column({ space: 3 }) {
          Row({ space: 3 }) {
            this.miniKey()
            this.miniKey()
            this.miniKey()
          }
          Row({ space: 3 }) {
            this.miniKey()
            this.miniKey()
            this.miniKey()
          }
          Row({ space: 3 }) {
            this.miniKey()
            this.miniKey()
            this.miniKey()
          }
        }
      }
      .height(48)
      .justifyContent(FlexAlign.Center)
    } else {
      Column({ space: 4 }) {
        Row().width('100%').height(8).borderRadius(2).backgroundColor('#FFFFFF')
        Row().width('88%').height(8).borderRadius(2).backgroundColor('#FFFFFF')
        Row().width('76%').height(8).borderRadius(2).backgroundColor('#FFFFFF')
        Row().width('100%').height(8).borderRadius(2).backgroundColor('#FFFFFF')
      }
      .width(72)
      .height(48)
      .justifyContent(FlexAlign.Center)
    }
  }

  @Builder
  miniKey() {
    Column()
      .width(14)
      .height(14)
      .borderRadius(2)
      .backgroundColor('#FFFFFF')
  }

  // 与 iOS 一致：副符号（数字/符号）在上、字母在下，整体居中
  @Builder
  keyCap(key: string) {
    Column() {
      Text(this.keyChoices(key).sub)
        .fontSize(9)
        .fontColor(SUB_COLOR)
        .height(12)
      Text(this.keyLabel(key))
        .fontSize(19)
        .fontColor(KEY_COLOR)
    }
    .layoutWeight(1)
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .borderRadius(6)
    .backgroundColor(this.pressedKey === `q-${key}` ? KEY_PRESSED : KEY_BG)
    .margin({ left: 2, right: 2 })
    .onTouch((event: TouchEvent) => this.handleKeyTouch(`q-${key}`, this.keyLabel(key),
      this.keyChoices(key).chars, this.keyChoices(key).initial, event,
      KeyboardCommand.char(key)))
  }

  @Builder
  weightKey(label: string, weight: number, background: string, command: string) {
    Text(label)
      .fontSize(label.length > 1 ? 14 : 18)
      .fontColor(KEY_COLOR)
      .layoutWeight(weight)
      .height('100%')
      .textAlign(TextAlign.Center)
      .borderRadius(6)
      .backgroundColor(background)
      .margin({ left: 2, right: 2 })
      .stateStyles({ pressed: { .backgroundColor('#FFFFFF') } })
      .onClick(() => this.dispatch(command))
  }

  // 中英切换键：仿 iOS YYIKeyButton 的「中/英」富文本，当前语言字符大号深色、另一语言小号灰色，
  // 一眼看出当前处于中文还是英文（不再只是纯文字）
  @Builder
  langToggleKey(weight: number, margin: number) {
    Text() {
      Span(this.englishMode ? '中/' : '中')
        .fontSize(this.englishMode ? 12 : 18)
        .fontColor(this.englishMode ? LANG_DIM_COLOR : KEY_COLOR)
      Span(this.englishMode ? '英' : '/英')
        .fontSize(this.englishMode ? 18 : 12)
        .fontColor(this.englishMode ? KEY_COLOR : LANG_DIM_COLOR)
    }
    .layoutWeight(weight)
    .height('100%')
    .textAlign(TextAlign.Center)
    .borderRadius(6)
    .backgroundColor(FUNCTION_BG)
    .margin({ left: margin, right: margin })
    .stateStyles({ pressed: { .backgroundColor('#FFFFFF') } })
    .onClick(() => this.dispatch(KeyboardCommand.ENGLISH))
  }

  // 空格键：iOS 用空格图标 + 顶部数字 0；长按可输入 0
  @Builder
  spaceKey(weight: number) {
    Column() {
      Text('0')
        .fontSize(9)
        .fontColor(SUB_COLOR)
        .height(12)
      Image($r('app.media.kb_space'))
        .width(26)
        .height(16)
        .objectFit(ImageFit.Contain)
    }
    .layoutWeight(weight)
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .borderRadius(6)
    .backgroundColor(this.pressedKey === 'space' ? KEY_PRESSED : KEY_BG)
    .margin({ left: 2, right: 2 })
    .onTouch((event: TouchEvent) => this.handleKeyTouch('space', '', ['0'], 0, event,
      KeyboardCommand.SPACE))
  }

  // 回车键：iOS 的发送键为蓝色渐变 + 白色回车图标
  @Builder
  enterKey(weight: number) {
    Stack({ alignContent: Alignment.Center }) {
      Image($r('app.media.kb_enter'))
        .width(26)
        .height(19)
        .objectFit(ImageFit.Contain)
    }
    .layoutWeight(weight)
    .height('100%')
    .borderRadius(6)
    .linearGradient({ angle: 180, colors: [['#2891FF', 0.0], ['#2869FF', 1.0]] })
    .margin({ left: 2, right: 2 })
    .stateStyles({ pressed: { .opacity(0.85) } })
    .onClick(() => this.dispatch(KeyboardCommand.RETURN))
  }

  @Builder
  deleteKey(weight: number) {
    Row() {
      Image($r('app.media.kb_del'))
        .width(26)
        .height(19)
        .objectFit(ImageFit.Contain)
    }
    .layoutWeight(weight)
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .alignItems(VerticalAlign.Center)
    .borderRadius(6)
    .backgroundColor(FUNCTION_BG)
    .margin({ left: 2, right: 2 })
    .stateStyles({ pressed: { .backgroundColor('#FFFFFF') } })
    .onTouch((event: TouchEvent) => this.handleDeleteTouch(event))
  }

  // 英文 Shift：单击切换临时大写，双击锁定大写。图标与 iOS 一致：
  // 空心箭头(关)/实心箭头(开)/实心下划线(锁定)；键帽底色恒为功能键灰，按下短暂变白、抬起恢复
  @Builder
  shiftKey(weight: number) {
    Stack({ alignContent: Alignment.Center }) {
      Image(this.shiftLock
        ? $r('app.media.kb_shift_lock')
        : (this.shiftOn ? $r('app.media.kb_shift_active') : $r('app.media.kb_shift')))
        .width(17)
        .height(20)
        .objectFit(ImageFit.Contain)
    }
    .layoutWeight(weight)
    .height('100%')
    .borderRadius(6)
    .backgroundColor(this.pressedKey === 'shift' ? '#FFFFFF' : FUNCTION_BG)
    .margin({ left: 2, right: 2 })
    .gesture(
      GestureGroup(GestureMode.Exclusive,
        TapGesture({ count: 2 }).onAction(() => this.onShiftDoubleTap()),
        TapGesture({ count: 1 }).onAction(() => this.onShiftTap())
      )
    )
    .onTouch((event: TouchEvent) => {
      if (event.type === TouchType.Down) {
        this.pressedKey = 'shift';
      } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
        this.pressedKey = '';
      }
    })
  }

  @Builder
  leftCell(item: string, index: number) {
    Text(item)
      .fontSize(15)
      .fontColor(KEY_COLOR)
      .width('100%')
      .height(36)
      .textAlign(TextAlign.Center)
      .onClick(() => this.dispatch(KeyboardCommand.left(index)))
  }

  @Builder
  t9Key(index: number) {
    Column() {
      if (index === 0) {
        Text('1').fontSize(9).fontColor(SUB_COLOR).height(12)
        Text('分词').fontSize(14).fontColor(KEY_COLOR)
      } else {
        Text(T9_DIGITS[index - 1]).fontSize(9).fontColor(SUB_COLOR).height(12)
        Text(T9_LETTERS[index - 1])
          .fontSize(index >= 6 ? 14 : 16)
          .fontColor(KEY_COLOR)
      }
    }
    .layoutWeight(1)
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .borderRadius(6)
    .backgroundColor(this.pressedKey === `t9-${index}` ? KEY_PRESSED : KEY_BG)
    .onTouch((event: TouchEvent) => this.handleKeyTouch(`t9-${index}`,
      index === 0 ? '' : T9_DIGITS[index - 1], this.t9Choices(index), T9_INITIAL[index],
      event, KeyboardCommand.grid(index)))
  }

  @Builder
  t9SideKey(label: string, command: string) {
    Text(label)
      .fontSize(14)
      .fontColor(KEY_COLOR)
      .layoutWeight(1)
      .width('100%')
      .textAlign(TextAlign.Center)
      .borderRadius(6)
      .backgroundColor(FUNCTION_BG)
      .stateStyles({ pressed: { .backgroundColor('#FFFFFF') } })
      .onClick(() => this.dispatch(command))
  }

  @Builder
  t9SideIconKey(icon: Resource) {
    Row() {
      Image(icon)
        .width(26)
        .height(19)
        .objectFit(ImageFit.Contain)
    }
    .layoutWeight(1)
    .width('100%')
    .justifyContent(FlexAlign.Center)
    .alignItems(VerticalAlign.Center)
    .borderRadius(6)
    .backgroundColor(FUNCTION_BG)
    .stateStyles({ pressed: { .backgroundColor('#FFFFFF') } })
    .onTouch((event: TouchEvent) => this.handleDeleteTouch(event))
  }

  @Builder
  t9BottomKey(label: string, weight: number, background: string, command: string) {
    Text(label)
      .fontSize(label.length > 1 ? 14 : 18)
      .fontColor(KEY_COLOR)
      .layoutWeight(weight)
      .height('100%')
      .textAlign(TextAlign.Center)
      .borderRadius(6)
      .backgroundColor(background)
      .stateStyles({ pressed: { .backgroundColor('#FFFFFF') } })
      .onClick(() => this.dispatch(command))
  }

  // 符号面板的锁定键：锁住后点符号不回到字母键盘（与 iOS 的 yyi_lock / yyi_unlock 一致）
  @Builder
  lockKey() {
    Row() {
      Image(this.symbolLocked ? $r('app.media.kb_lock') : $r('app.media.kb_unlock'))
        .width(20)
        .height(20)
        .objectFit(ImageFit.Contain)
    }
    .layoutWeight(1)
    .width('100%')
    .justifyContent(FlexAlign.Center)
    .alignItems(VerticalAlign.Center)
    .borderRadius(6)
    .backgroundColor(SIDE_KEY_BG)
    .stateStyles({ pressed: { .backgroundColor('#DFE4EA') } })
    .onClick(() => this.dispatch(KeyboardCommand.SYMBOL_LOCK))
  }

  // 侧栏图标键：高度由父列均分（符号/数字面板的右侧竖列）；enabled 为假时只置灰不响应
  @Builder
  sideIconKey(icon: Resource, command: string, background: string, enabled: boolean) {
    Row() {
      Image(icon)
        .width(26)
        .height(19)
        .objectFit(ImageFit.Contain)
    }
    .layoutWeight(1)
    .width('100%')
    .justifyContent(FlexAlign.Center)
    .alignItems(VerticalAlign.Center)
    .borderRadius(6)
    .backgroundColor(background)
    .stateStyles({ pressed: { .backgroundColor('#DFE4EA') } })
    .opacity(enabled ? 1 : 0.4)
    .enabled(enabled)
    .onClick(() => {
      // 删除键的单击与长按连删统一走触摸逻辑，避免抬起时再删一次
      if (command !== KeyboardCommand.BACKSPACE) {
        this.dispatch(command);
      }
    })
    .onTouch((event: TouchEvent) => {
      if (command === KeyboardCommand.BACKSPACE) {
        this.handleDeleteTouch(event);
      }
    })
  }

  // 侧栏文字键
  @Builder
  sideTextKey(label: string, command: string, background: string, color: string) {
    Text(label)
      .fontSize(label.length > 1 ? 14 : 20)
      .fontColor(color)
      .layoutWeight(1)
      .width('100%')
      .textAlign(TextAlign.Center)
      .borderRadius(6)
      .backgroundColor(this.sideKeyPressed === command ? '#DFE4EA' : background)
      .onTouch((event: TouchEvent) => this.trackSidePress(command, event))
      .onClick(() => this.dispatch(command))
  }

  // 数字键盘底部行键：符号 / 0
  @Builder
  numberBottomKey(label: string, background: string, command: string) {
    Text(label)
      .fontSize(label.length > 1 ? 15 : 20)
      .fontColor(KEY_COLOR)
      .layoutWeight(1)
      .height('100%')
      .textAlign(TextAlign.Center)
      .borderRadius(6)
      .backgroundColor(background)
      .stateStyles({ pressed: { .backgroundColor('#FFFFFF') } })
      .onClick(() => this.dispatch(command))
  }

  @Builder
  numberSpaceKey() {
    Row() {
      Image($r('app.media.kb_space'))
        .width(26)
        .height(16)
        .objectFit(ImageFit.Contain)
    }
    .layoutWeight(1)
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .alignItems(VerticalAlign.Center)
    .borderRadius(6)
    .backgroundColor(KEY_BG)
    .stateStyles({ pressed: { .backgroundColor(KEY_PRESSED) } })
    .onClick(() => this.dispatch(KeyboardCommand.SPACE))
  }

  // 数字键盘右下角的发送键，高度由右列均分
  @Builder
  sideEnterKey() {
    Stack({ alignContent: Alignment.Center }) {
      Image($r('app.media.kb_enter'))
        .width(26)
        .height(19)
        .objectFit(ImageFit.Contain)
    }
    .layoutWeight(1)
    .width('100%')
    .borderRadius(6)
    .linearGradient({ angle: 180, colors: [['#2891FF', 0.0], ['#2869FF', 1.0]] })
    .stateStyles({ pressed: { .opacity(0.85) } })
    .onClick(() => this.dispatch(KeyboardCommand.RETURN))
  }
}
