import { InputMethodExtensionContext, inputMethodEngine } from '@kit.IMEKit';
import { common } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { RimeEngine } from '../core/RimeEngine';
import { Settings } from '../core/Settings';
import { PrivacyManager } from '../core/PrivacyMode';
import { ShortcutItem, Shortcuts } from '../core/Shortcuts';
import { ClipboardItem } from '../core/Clipboard';
import { Recents } from '../core/Recents';
import { ImeGuide } from '../core/ImeGuide';
import { BaseKeyboard } from '../keyboard/BaseKeyboard';
import { ClipboardController } from '../keyboard/ClipboardController';
import { DeleteKeyController, DeleteKeyHost } from '../keyboard/DeleteKeyController';
import { EnglishShift } from '../keyboard/EnglishShift';
import { GridCatalog, RECENT_BLANK_SLOT } from '../keyboard/GridCatalog';
import { KeyTouchController, KeyTouchHost } from '../keyboard/KeyTouchController';
import { KeyboardAdjustController } from '../keyboard/KeyboardAdjustController';
import { KeyboardGeometry } from '../keyboard/KeyboardGeometry';
import { KeyHaptic } from '../keyboard/KeyHaptic';
import { KeySound, KeySoundEffect } from '../keyboard/KeySound';
import { MenuConfig } from '../keyboard/MenuConfig';
import { PlatformBridge } from '../keyboard/PlatformBridge';
import {
  DraftSink, EditorEditResult, EditorSaveResult, EDITOR_FIELD_CODE, EDITOR_FIELD_CONTENT, ShortcutEditor
} from '../keyboard/ShortcutEditor';
import {
  CandidateSource, KeyboardCommand, KEY_CODE_APOSTROPHE, KEY_CODE_BACKSPACE, KEY_CODE_COMMA, KEY_CODE_PERIOD,
  LayoutMode, PanelMode
} from '../keyboard/KeyboardTypes';
import { GridGroup, LX17_KEYS, STROKE_KEYS, STROKE_SIDE_KEYS } from '../keyboard/KeyMaps';
import { DANGER_COLOR, PANEL_BG } from '../keyboard/KeyboardTheme';
import { DoubleKeyboard } from '../keyboard/DoubleKeyboard';
import { Lx17Keyboard } from '../keyboard/Lx17Keyboard';
import { QwertyKeyboard } from '../keyboard/QwertyKeyboard';
import { StrokeKeyboard } from '../keyboard/StrokeKeyboard';
import { T9Keyboard } from '../keyboard/T9Keyboard';
import { CandidateBar, CandidateExpandPanel } from '../keyboard/ui/CandidateViews';
import { PanelToolbar, PreviewBar } from '../keyboard/ui/ChromeBars';
import { CharBubble, ChoiceBubble } from '../keyboard/ui/KeyBubbles';
import { MenuBar } from '../keyboard/ui/MenuBar';
import { QwertyPanel } from '../keyboard/ui/QwertyPanel';
import { T9Panel } from '../keyboard/ui/T9Panel';
import { KeyGridPanel } from '../keyboard/ui/KeyGridPanel';
import { NumberPanel } from '../keyboard/ui/NumberPanel';
import { EmojiPanel, SymbolPanel } from '../keyboard/ui/GridPanels';
import { ClipboardPanel, LayoutsPanel, SettingsPanel, ShortcutsPanel } from '../keyboard/ui/ToolPanels';
import { ShortcutEditorBar } from '../keyboard/ui/ShortcutEditorBar';
import { KeyboardAdjustOverlay } from '../keyboard/ui/KeyboardAdjustOverlay';
import { OneHandedControls } from '../keyboard/ui/OneHandedControls';

const DOMAIN: number = 0x3200;
const TAG: string = 'YYIRime';

// 键盘面板只负责渲染与手势/气泡，输入逻辑按布局委托给 BaseKeyboard 子类，
// 按键通过 KeyboardCommand 命令字符串回传，新增布局无需改页面：
// 键面触摸在 KeyTouchController，删除连删在 DeleteKeyController，工具栏拖拽在 ui/MenuBar，
// 页面留着的是设置镜像、命令派发与面板导航
@Entry
@Component
struct Keyboard {
  @State candidates: string[] = [];
  // 候选是否来自引擎：联想词没有可翻页的引擎候选，右侧操作键改为关闭联想
  @State candidatesFromEngine: boolean = true;
  // 展开候选面板：候选铺满候选栏与键盘区域
  @State candidatesExpanded: boolean = false;
  @State composition: string = '';
  // 预览栏文本由 @State 驱动：直接调方法读非响应式的 keyboard 对象不会触发刷新
  @State preview: string = '';
  @State englishMode: boolean = false;
  // 英文大小写：shiftOn 为临时大写态（打一个字母后自动复位），shiftLock 为双击锁定的大写
  @State shiftOn: boolean = false;
  @State shiftLock: boolean = false;
  // 英文拼写模式（true 组词补全 / false 直输），长按 Shift 或设置页切换
  @State spellMode: boolean = Settings.DEFAULT_SPELL_MODE;
  @State longPressTimeout: number = Settings.DEFAULT_LONG_PRESS_TIMEOUT;
  @State isLastPage: boolean = true;
  @State pageNo: number = 0;
  @State layoutMode: LayoutMode = LayoutMode.QWERTY;
  // 双拼键面的韵母提示，按 QWERTY_KEYS 顺序；非双拼布局为空数组
  @State mnemonics: string[] = [];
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
  @State editorField: number = EDITOR_FIELD_CONTENT;
  // 光标把内容切成前后两段，编辑条只渲染这两段
  @State editorPrefix: string = '';
  @State editorSuffix: string = '';
  @State editorShowsCaret: boolean = false;
  @State clipboardList: ClipboardItem[] = [];
  @State pasteboardGranted: boolean = false;
  @State incognito: boolean = false;
  // 符号/表情面板：底部横向分类 + 分类内纵向滚动网格（与 iOS 一致）
  @State symbolGroups: GridGroup[] = [];
  @State symbolCategory: number = 0;
  @State symbolLocked: boolean = false;
  @State emojiGroups: GridGroup[] = [];
  @State emojiCategory: number = 0;
  // 当前被按住的键（多指可同时有多个），面板据此渲染按下态
  @State pressedKeys: string[] = [];
  // 展开期间的编码快照：编码变化说明候选换了一批，同时递增 resetToken 让网格回到顶部
  private expandComposition: string = '';
  @State expandResetToken: number = 0;
  // 按键气泡与长按候选气泡：几何在 KeyTouchController 里算，这里只镜像给渲染层
  @State bubbleVisible: boolean = false;
  @State bubbleLabel: string = '';
  @State bubbleX: number = 0;
  @State bubbleY: number = 0;
  @State bubbleWidth: number = 44;
  @State choiceVisible: boolean = false;
  @State choiceChars: string[] = [];
  @State choiceIndex: number = 0;
  @State panelWidth: number = 360;
  @State panelHeight: number = 300;
  // 窗口固定屏宽，键盘内容区按宽度比例与水平偏移在页面内缩进
  @State contentWidth: number = 360;
  @State contentLeft: number = 0;
  @State candidateFontSize: number = Settings.DEFAULT_CANDIDATE_FONT_SIZE;
  // 键盘调节：页面只保留开关与窗口刷新，几何与拖动状态在 controller
  @State adjustMode: boolean = false;
  // 单手模式：开关与几何分桶都在 Settings，页面只保存悬浮控件的展开/方向状态
  @State oneHanded: boolean = false;
  @State oneHandedExpanded: boolean = false;
  @State oneHandedRightHanded: boolean = true;
  @State lx17WithLeftPrefix: boolean = true;
  @State candidateArrowAtStart: boolean = false;
  // 菜单定制：设置面板顺序、工具栏项目与编辑态
  @State menuOrder: string[] = [];
  @State menuBarItems: string[] = [];
  @State menuEditMode: boolean = false;
  // 工具栏拖拽状态收在 ui/MenuBar 内部，页面只递增令牌要求它复位
  @State menuBarResetToken: number = 0;
  private adjust: KeyboardAdjustController = new KeyboardAdjustController();
  private appliedAdjustHeight: number = -1;
  private panelTop: number = 0;
  @StorageProp('rimeReady') @Watch('onEngineReady') rimeReady: boolean = false;
  @StorageProp('yuyanLayout') @Watch('onLayoutChanged') activeLayout: number = -1;
  // 完整体验模式：由扩展进程按 getSecurityMode() 写入，非完整时常用语 / 剪贴板入口置灰并拒绝读写
  @StorageProp('fullExperience') @Watch('onFullExperienceChanged') fullExperience: boolean = false;
  private keyboard: BaseKeyboard = new QwertyKeyboard();
  // 当前 keyboard 实例对应的布局，切换时按它决定要不要重建实例
  private keyboardKind: LayoutMode = LayoutMode.QWERTY;
  // 常用语编辑器的文本模型，页面把其字段镜像到上面的 @State 参与渲染
  private editor: ShortcutEditor = new ShortcutEditor();
  // 符号/表情分类目录，groups 镜像到 @State 供网格渲染
  private catalog: GridCatalog = new GridCatalog();
  // 英文大小写状态机，shiftOn/shiftLock 镜像到 @State
  private shift: EnglishShift = new EnglishShift();
  // 子类型切换、打开设置页、面板高度调整等系统调用
  private bridge: PlatformBridge = new PlatformBridge(
    () => this.getUIContext().getHostContext() as InputMethodExtensionContext
  );
  // 进入编辑前的中/英状态，退出或切回内容字段时还原
  private englishBeforeEditor: boolean = false;
  // 键面触摸与删除连删：手指状态在控制器，动作靠 aboutToAppear 里接好的闭包回到页面
  private keyTouch: KeyTouchController = new KeyTouchController(new KeyTouchHost());
  private deletes: DeleteKeyController = new DeleteKeyController(new DeleteKeyHost());
  // 符号/数字/表情之间的切换栈，对应 iOS 的 _keyboardRecoderArray：返回键回到上一个键盘
  private panelHistory: PanelMode[] = [];
  private settingsListener: () => void = () => {};
  // 按键音效与振动：设置项由 KeySound / KeyHaptic 在每次按键时读取
  private keySound: KeySound = new KeySound();
  private keyHaptic: KeyHaptic = new KeyHaptic();
  private clipboard: ClipboardController = new ClipboardController(
    () => this.getUIContext().getHostContext() as common.Context,
    (items: ClipboardItem[]) => {
      this.clipboardList = items;
    },
    (granted: boolean) => {
      this.pasteboardGranted = granted;
    },
    (message: string) => this.showTip(message)
  );
  private controller: inputMethodEngine.KeyboardController | undefined = undefined;
  private client: inputMethodEngine.InputClient | undefined = undefined;
  private ability: inputMethodEngine.InputMethodAbility = inputMethodEngine.getInputMethodAbility();
  private inputStartHandler: (controller: inputMethodEngine.KeyboardController,
    client: inputMethodEngine.InputClient) => void = () => {};

  aboutToAppear(): void {
    // 控制器要回调 struct 自身状态，字段初始化里拿不到 this，只能在这里接
    this.keyTouch.host.onCommand = (command: string) => this.dispatch(command);
    this.keyTouch.host.onFeedback = (command: string) => this.playKeyFeedback(this.soundEffectForCommand(command));
    this.keyTouch.host.onMoveCursor = (dir: number) => this.keyboard.moveCursor(dir);
    this.keyTouch.host.onCollapseControls = () => this.collapseOneHandedControls();
    this.keyTouch.host.onPreviewChanged = () => this.syncPressedUi();
    this.deletes.host.onBackspace = () => this.dispatch(KeyboardCommand.BACKSPACE);
    this.deletes.host.onPress = () => {
      this.collapseOneHandedControls();
      this.playKeyFeedback(KeySoundEffect.Delete);
    };
    Recents.init(this.getUIContext().getHostContext() as common.Context);
    this.reloadGrids();
    this.loadSettings();
    this.inputStartHandler = (controller: inputMethodEngine.KeyboardController,
      client: inputMethodEngine.InputClient) => {
      // 新输入会话不继承上一次的草稿重定向，避免把文字吞进面板
      this.resetKeyboardAdjust();
      this.oneHandedExpanded = false;
      this.exitShortcutEditor();
      this.requestMenuBarReset();
      this.menuEditMode = false;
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
    this.resetTouches();
    this.clipboard.stopWatch();
  }

  private loadSettings(): void {
    const context: common.Context = this.getUIContext().getHostContext() as common.Context;
    Settings.init(context);
    this.keySound.prepare(context);
    PrivacyManager.init(context);
    this.incognito = PrivacyManager.isIncognito();
    this.clipboard.refreshPermission();
    this.candidateFontSize = Settings.getCandidateFontSize();
    this.keyTouch.setKeyBubble(Settings.getKeyBubble());
    this.spellMode = Settings.getSpellMode();
    this.longPressTimeout = Settings.getLongPressTimeout();
    this.oneHanded = Settings.isOneHandedEnabled();
    this.lx17WithLeftPrefix = Settings.getLx17WithLeftPrefix();
    this.menuOrder = MenuConfig.getOrder();
    this.menuBarItems = MenuConfig.getBar();
    // 英文是临时态，面板始终按全键渲染，避免与英文 schema 不一致
    this.layoutMode = this.englishMode ? LayoutMode.QWERTY : BaseKeyboard.modeOf(Settings.getLayout());
    this.syncContentInsets();
    hilog.info(DOMAIN, TAG, 'keyboard layout=%{public}d pageSize=%{public}d',
      this.layoutMode, Settings.getPageSize());
    this.ensureKeyboard();
  }

  // 宽度比例与水平偏移：窗口全宽，页面内容区按比例缩进；单手模式读写独立手配置
  private syncContentInsets(): void {
    const availableWidth: number = Math.max(this.panelWidth, 1);
    const widthRatio: number = this.adjustMode ? this.adjust.getWidthRatio()
      : (this.oneHanded ? Settings.getOneHandedWidthRatio() : Settings.getKeyboardWidthRatio());
    const offsetRatio: number = this.adjustMode ? this.adjust.getOffsetRatio()
      : (this.oneHanded ? Settings.getOneHandedOffsetRatio() : Settings.getKeyboardOffsetRatio());
    this.contentWidth = KeyboardGeometry.contentWidthVp(availableWidth, widthRatio, this.oneHanded);
    this.contentLeft = KeyboardGeometry.contentLeftVp(availableWidth, widthRatio, offsetRatio, this.oneHanded);
    this.oneHandedRightHanded = offsetRatio > 0;
    this.candidateArrowAtStart = this.oneHanded && offsetRatio < 0;
    this.clampOneHandedExpanded();
    // 触点坐标要换算成内容区内的按键位置，几何一变就推给触摸控制器
    this.keyTouch.updateGeometry(this.contentLeft, this.panelTop, this.contentWidth);
  }

  // 布局/语言变化时清空组合再切换实例，避免九键拼音残留在全键上
  private reloadKeyboard(): void {
    this.resetTouches();
    if (RimeEngine.isPrepared()) {
      RimeEngine.clearComposition();
    }
    this.ensureKeyboard();
  }

  private ensureKeyboard(): void {
    const want: LayoutMode = this.englishMode ? LayoutMode.QWERTY : this.layoutMode;
    if (want !== this.keyboardKind) {
      this.keyboard = this.newKeyboard(want);
      this.keyboardKind = want;
    }
    this.keyboard.englishMode = this.englishMode;
    this.keyboard.setEnglishShift(this.shift);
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

  // 英文与双拼都用全键键面，区别只在双拼挂韵母提示，所以按布局取实例而不是按键面
  private newKeyboard(layout: LayoutMode): BaseKeyboard {
    if (layout === LayoutMode.T9) {
      return new T9Keyboard();
    }
    if (layout === LayoutMode.DOUBLE) {
      return new DoubleKeyboard();
    }
    if (layout === LayoutMode.LX17) {
      return new Lx17Keyboard();
    }
    if (layout === LayoutMode.STROKE) {
      return new StrokeKeyboard();
    }
    return new QwertyKeyboard();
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
    this.mnemonics = keyboard instanceof DoubleKeyboard ? keyboard.mnemonics() : [];
    if (this.candidatesExpanded && this.candidates.length === 0) {
      this.closeCandidatePanel();
    }
    // 编码变了说明候选换了一批，递增 token 让展开网格回到顶部
    if (this.candidatesExpanded && this.composition !== this.expandComposition) {
      this.expandComposition = this.composition;
      this.expandResetToken++;
    }
    // 上屏 / 清空编码会复位临时 Shift，页面镜像需要同步回键面与 Shift 图标
    this.syncShift();
  }

  // ---- 展开候选面板 ----
  // 展开时先向引擎取一批候选，滚到底再续取，翻页与续取由面板组件内部处理
  private toggleCandidatePanel(): void {
    if (this.candidatesExpanded) {
      this.closeCandidatePanel();
      return;
    }
    this.resetTouches();
    this.candidatesExpanded = true;
    this.expandComposition = '';
    this.keyboard.openCandidatePanel();
    this.syncFromKeyboard();
  }

  private closeCandidatePanel(): void {
    if (!this.candidatesExpanded) {
      return;
    }
    this.resetTouches();
    this.candidatesExpanded = false;
    this.expandComposition = '';
    this.keyboard.closeCandidatePanel();
    this.syncFromKeyboard();
  }

  // ---- 符号 / 表情网格 ----

  private reloadGrids(): void {
    this.catalog.reload();
    this.symbolGroups = this.catalog.symbolGroups;
    this.emojiGroups = this.catalog.emojiGroups;
    this.symbolCategory = GridCatalog.clampIndex(this.symbolCategory, this.symbolGroups);
    this.emojiCategory = GridCatalog.clampIndex(this.emojiCategory, this.emojiGroups);
  }

  private symbolItems(): string[] {
    return GridCatalog.items(this.symbolGroups, this.symbolCategory);
  }

  // 表情网格第 8 格（下标 7）留给右上角悬浮的删除按钮
  private emojiItems(): string[] {
    return GridCatalog.withBlankSlot(GridCatalog.items(this.emojiGroups, this.emojiCategory), RECENT_BLANK_SLOT);
  }

  // 切分类后网格回到顶部由面板组件自己处理，这里只记录当前分类
  private pickCategory(kind: string, index: number): void {
    if (kind === Recents.KIND_EMOJI) {
      this.emojiCategory = index;
    } else {
      this.symbolCategory = index;
    }
  }

  // 符号与表情上屏后写入「常用」；写盘失败时保留原顺序，避免界面与文件不一致
  private rememberRecent(kind: string, text: string): void {
    if (!this.catalog.remember(kind, text)) {
      return;
    }
    this.symbolGroups = this.catalog.symbolGroups;
    this.emojiGroups = this.catalog.emojiGroups;
  }

  // 点符号：未锁定时上屏后回到上一个键盘
  private tapSymbol(item: string): void {
    this.playKeyFeedback();
    this.dispatch(KeyboardCommand.raw(item));
    this.rememberRecent(Recents.KIND_SYMBOL, item);
    if (!this.symbolLocked) {
      this.backToPreviousPanel();
    }
  }

  private tapEmoji(item: string): void {
    this.playKeyFeedback();
    this.dispatch(KeyboardCommand.raw(item));
    this.rememberRecent(Recents.KIND_EMOJI, item);
  }

  // ---- 面板导航 ----
  // 进入符号/数字/表情面板时压入来源，返回键按栈回退（123 → 符号 → 返回 → 123）
  private openGridPanel(mode: PanelMode): void {
    if (this.panelMode === mode) {
      return;
    }
    this.resetTouches();
    this.panelHistory.push(this.panelMode);
    if (this.panelHistory.length > 6) {
      this.panelHistory.shift();
    }
    this.panelMode = mode;
  }

  // 编辑常用语时 123/符号 只是临时键盘，返回只切面板、不退出编辑器
  private backToPreviousPanel(): void {
    this.resetTouches();
    const previous: PanelMode | undefined = this.panelHistory.pop();
    this.panelMode = previous === undefined ? PanelMode.LETTERS : previous;
  }

  // 回到字母键盘并清空切换栈：切布局、退出设置等场景不希望返回键再跳回旧面板
  private closeGridPanels(): void {
    this.resetTouches();
    this.requestMenuBarReset();
    this.panelHistory = [];
    this.panelMode = PanelMode.LETTERS;
    this.menuEditMode = false;
  }

  // 子面板的头部换成「返回 + 标题」；键盘调节也占用这一行
  private showsPanelToolbar(): boolean {
    if (this.adjustMode) {
      return true;
    }
    return !this.shortcutEditing && (this.panelMode === PanelMode.SHORTCUTS ||
      this.panelMode === PanelMode.LAYOUTS || this.panelMode === PanelMode.CLIPBOARD);
  }

  private panelTitle(): string {
    if (this.adjustMode) {
      return '键盘调节';
    }
    if (this.panelMode === PanelMode.LAYOUTS) {
      return '键盘选择';
    }
    if (this.panelMode === PanelMode.CLIPBOARD) {
      return '剪贴板';
    }
    return '常用语';
  }

  // 笔画与乱序17 共用同一个键面组件，只差键表、列数、字号与是否带右侧功能列
  private isStroke(): boolean {
    return this.layoutMode === LayoutMode.STROKE;
  }

  // ---- 菜单定制 ----
  private requestMenuBarReset(): void {
    this.menuBarResetToken++;
  }

  // 菜单定制编辑态：设置面板与工具栏同时进入编辑，返回/完成都回到输入键盘
  private enterMenuEditMode(): void {
    this.exitShortcutEditor();
    this.resetTouches();
    this.requestMenuBarReset();
    this.panelHistory = [];
    this.panelMode = PanelMode.SETTINGS;
    this.menuOrder = MenuConfig.getOrder();
    this.menuBarItems = MenuConfig.getBar();
    this.menuEditMode = true;
  }

  private exitMenuEditMode(): void {
    this.menuEditMode = false;
    this.closeGridPanels();
  }

  // 回到键盘或切面板时清掉拖拽残留（列表可能在长按计时器触发前就被卸载）
  private toggleSettingsPanel(): void {
    const wasEditing: boolean = this.shortcutEditing;
    this.exitShortcutEditor();
    this.resetTouches();
    this.requestMenuBarReset();
    this.panelHistory = [];
    this.menuEditMode = false;
    this.panelMode = wasEditing ? PanelMode.LETTERS : PanelMode.SETTINGS;
  }

  private moveMenuOrder(from: number, to: number): void {
    if (!this.menuEditMode) {
      return;
    }
    this.menuOrder = MenuConfig.move(this.menuOrder, from, to);
    MenuConfig.setOrder(this.menuOrder);
  }

  private moveMenuBar(from: number, to: number): void {
    if (!this.menuEditMode) {
      return;
    }
    this.menuBarItems = MenuConfig.move(this.menuBarItems, from, to);
    MenuConfig.setBar(this.menuBarItems);
  }

  private toggleMenuItemBar(id: string): void {
    this.menuBarItems = MenuConfig.toggleBar(this.menuBarItems, id);
    MenuConfig.setBar(this.menuBarItems);
  }

  private removeMenuItemFromBar(id: string): void {
    const result: string[] = [];
    for (const item of this.menuBarItems) {
      if (item !== id) {
        result.push(item);
      }
    }
    this.menuBarItems = result;
    MenuConfig.setBar(this.menuBarItems);
  }

  // 工具栏图标的高亮由页面按当前面板判断，组件只按 id 集合染色
  private highlightedMenuIds(): string[] {
    const ids: string[] = [];
    for (const id of this.menuBarItems) {
      if (this.isMenuBarHighlighted(id)) {
        ids.push(id);
      }
    }
    return ids;
  }

  // 工具栏受限项：基础模式下常用语与剪贴板入口灰显，点击由 dispatch 弹说明
  private blockedMenuIds(): string[] {
    if (this.fullExperience) {
      return [];
    }
    return [MenuConfig.PHRASES, MenuConfig.CLIPBOARD];
  }

  private isMenuBarHighlighted(id: string): boolean {
    if (id === MenuConfig.EMOJICON) {
      return this.panelMode === PanelMode.EMOJI;
    }
    if (id === MenuConfig.SWITCH_KEYBOARD) {
      return this.panelMode === PanelMode.LAYOUTS;
    }
    if (id === MenuConfig.CLIPBOARD) {
      return this.panelMode === PanelMode.CLIPBOARD;
    }
    if (id === MenuConfig.PHRASES) {
      return this.panelMode === PanelMode.SHORTCUTS;
    }
    if (id === MenuConfig.KEYBOARD_HEIGHT) {
      return this.adjustMode;
    }
    if (id === MenuConfig.ONE_HANDED) {
      return this.oneHanded;
    }
    return false;
  }

  // ---- 命令派发 ----
  private dispatch(command: string): void {
    // 任意输入 / 候选 / 面板操作都先收起单手悬浮按钮；单手开关本身由 toggleOneHanded 控制展开态
    if (command !== KeyboardCommand.ONE_HANDED) {
      this.collapseOneHandedControls();
    }
    if (command.startsWith('char:')) {
      const key: string = command.substring(5);
      // 英文按 Shift/Caps 决定大小写；中文拼音始终小写送引擎（键面仍显示大写）
      const ch: string = this.englishMode ? this.keyLabel(key) : key;
      // 编码字段只收字母/数字，绕过引擎直接追加，避免被拼成候选
      if (this.shortcutEditing && this.editor.field === EDITOR_FIELD_CODE) {
        this.insertEditorText(ch);
        return;
      }
      // 拼写模式关闭时为直输模式：字母直接上屏，不进引擎组词
      if (this.englishMode && !Settings.getSpellMode()) {
        this.keyboard.insertRaw(ch);
        this.trackEnglishText();
        this.syncFromKeyboard();
        return;
      }
      this.keyboard.sendKey(ch.charCodeAt(0));
      this.trackEnglishText();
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
      this.clipboard.remove(command.substring(16));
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
      if (this.shortcutEditing && this.editor.field === EDITOR_FIELD_CODE) {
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
      this.trackEnglishText();
    } else if (command === KeyboardCommand.APOSTROPHE) {
      this.keyboard.sendKey(KEY_CODE_APOSTROPHE);
      this.trackEnglishText();
    } else if (command === KeyboardCommand.COMMA) {
      this.keyboard.sendKey(KEY_CODE_COMMA);
      this.trackEnglishText();
    } else if (command === KeyboardCommand.PERIOD) {
      this.keyboard.sendKey(KEY_CODE_PERIOD);
      this.trackEnglishText();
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
      if (!this.fullExperience) {
        this.showFullExperienceDialog();
        return;
      }
      if (this.incognito) {
        this.showTip('无痕模式下已禁用常用语');
        return;
      }
      if (!RimeEngine.isPrepared()) {
        this.showTip('引擎初始化中，请稍候');
        return;
      }
      this.closeGridPanels();
      this.loadShortcuts();
      this.panelMode = PanelMode.SHORTCUTS;
    } else if (command === KeyboardCommand.CLIPBOARD) {
      if (!this.fullExperience) {
        this.showFullExperienceDialog();
        return;
      }
      if (!Settings.isPrivacyAgreed()) {
        this.showTip('请先在应用内阅读并同意隐私政策');
        return;
      }
      if (this.incognito) {
        this.showTip('无痕模式下已禁用剪贴板');
        return;
      }
      this.closeGridPanels();
      this.clipboard.load();
      this.clipboard.syncSystem();
      this.panelMode = PanelMode.CLIPBOARD;
    } else if (command === KeyboardCommand.CLEAR_CLIPBOARD) {
      this.clipboard.clear();
    } else if (command === KeyboardCommand.MORE_SETTINGS) {
      this.bridge.openSettings();
    } else if (command === KeyboardCommand.ADJUST) {
      this.enterKeyboardAdjust();
    } else if (command === KeyboardCommand.ONE_HANDED) {
      this.toggleOneHanded();
    } else if (command === KeyboardCommand.CUSTOM_MENU) {
      this.enterMenuEditMode();
    } else if (command === KeyboardCommand.HIDE) {
      this.resetKeyboardAdjust();
      this.exitShortcutEditor();
      this.keyboard.hideKeyboard();
    }
    this.syncFromKeyboard();
  }

  private dispatchWithFeedback(command: string): void {
    this.playKeyFeedback(this.soundEffectForCommand(command));
    this.dispatch(command);
  }

  private onEngineReady(): void {
    if (!this.rimeReady) {
      return;
    }
    // 走 ensureKeyboard 而不是就地改实例：布局换了要换键盘类，否则键面与实例会脱节
    this.ensureKeyboard();
    if (this.panelMode === PanelMode.SHORTCUTS && !this.shortcutEditing) {
      this.loadShortcuts();
    }
  }

  // 完整体验模式变化：退出受限面板与常用语编辑，清空镜像数据；开启后按需重载
  private onFullExperienceChanged(): void {
    if (this.fullExperience) {
      this.loadSettings();
      if (this.panelMode === PanelMode.SHORTCUTS && !this.shortcutEditing) {
        this.loadShortcuts();
      }
      return;
    }
    this.exitShortcutEditor();
    this.shortcutList = [];
    this.clipboardList = [];
    if (this.panelMode === PanelMode.SHORTCUTS || this.panelMode === PanelMode.CLIPBOARD) {
      this.closeGridPanels();
    }
    this.loadSettings();
  }

  private showFullExperienceDialog(): void {
    this.getUIContext().showAlertDialog({
      title: '需开启完整体验模式',
      message: '语燕输入法当前为「基础模式」，系统限制下无法保存常用语、自造词与剪贴板历史。请在系统设置中开启「完整体验模式」后再使用。',
      autoCancel: true,
      alignment: DialogAlignment.Center,
      primaryButton: {
        value: '取消',
        action: () => {
        }
      },
      secondaryButton: {
        value: '去设置',
        action: () => {
          ImeGuide.openSettings(this.getUIContext().getHostContext() as common.Context);
        }
      }
    });
  }

  private onMenuBlocked(id: string): void {
    if (!this.fullExperience) {
      this.showFullExperienceDialog();
      return;
    }
    this.showTip('无痕模式下已禁用该功能');
  }

  // 系统切换输入法条目（语燕全键/语燕九键）时，输入法扩展通过 AppStorage 通知面板
  private onLayoutChanged(): void {
    if (this.activeLayout < 0) {
      return;
    }
    const mode: LayoutMode = BaseKeyboard.modeOf(this.activeLayout);
    const wasEnglish: boolean = this.englishMode;
    this.englishMode = false;
    if (mode === this.layoutMode && !wasEnglish) {
      return;
    }
    this.layoutMode = mode;
    this.closeGridPanels();
    this.reloadKeyboard();
  }

  // ---- 英文与大小写 ----
  // 九键下的英文键切到全键英文；英文键盘下的中键回到上次的中文布局
  private toggleEnglish(): void {
    this.setEnglishMode(!this.englishMode);
  }

  private setEnglishMode(enabled: boolean): void {
    if (this.englishMode === enabled) {
      return;
    }
    this.englishMode = enabled;
    this.layoutMode = enabled ? LayoutMode.QWERTY : BaseKeyboard.modeOf(Settings.getLayout());
    this.resetShiftState();
    hilog.info(DOMAIN, TAG, 'switch schema english=%{public}s', `${enabled}`);
    this.reloadKeyboard();
  }

  // 英文大小写状态复位
  private resetShiftState(): void {
    this.shift.reset();
    this.syncShift();
  }

  // 把大小写状态镜像到 @State，Shift 键与键面靠这些字段刷新
  private syncShift(): void {
    this.shiftOn = this.shift.shiftOn;
    this.shiftLock = this.shift.shiftLock;
  }

  private keyLabel(key: string): string {
    return this.shift.label(key, this.englishMode);
  }

  private onShiftTap(): void {
    this.collapseOneHandedControls();
    this.playKeyFeedback();
    this.shift.tap();
    this.refreshAfterShift();
  }

  private onShiftDoubleTap(): void {
    this.collapseOneHandedControls();
    this.playKeyFeedback();
    this.shift.doubleTap();
    this.refreshAfterShift();
  }

  // Shift 状态变化后立即按新状态重算候选与预览大小写，不等下一次按键
  private refreshAfterShift(): void {
    this.syncShift();
    this.keyboard.refresh();
    this.syncFromKeyboard();
  }

  // 长按 Shift：先提交当前组词/候选，再翻转拼写/直输模式并落盘
  private onShiftLongPress(): void {
    this.collapseOneHandedControls();
    this.playKeyFeedback();
    if (this.keyboard.composition.length > 0 && this.keyboard.candidates.length > 0) {
      this.keyboard.selectCandidate(0);
    } else if (this.keyboard.composition.length > 0) {
      this.keyboard.resetComposition();
    }
    Settings.setSpellMode(!Settings.getSpellMode());
    this.spellMode = Settings.getSpellMode();
    this.keyboard.resetComposition();
    this.syncFromKeyboard();
  }

  private trackEnglishText(): void {
    this.shift.track(this.englishMode);
    this.syncShift();
  }

  private chooseLayout(layout: number): void {
    this.closeGridPanels();
    const mode: LayoutMode = BaseKeyboard.modeOf(layout);
    const wasEnglish: boolean = this.englishMode;
    this.englishMode = false;
    if (mode !== this.layoutMode || wasEnglish) {
      this.layoutMode = mode;
      Settings.setLayout(layout);
      AppStorage.setOrCreate('yuyanLayout', layout);
      this.reloadKeyboard();
    }
    this.bridge.switchSubtype(layout);
  }

  // ---- 常用语 ----
  // 键盘内的常用语：列表直接取引擎的 PhraseStore，进面板时重新查一次
  private loadShortcuts(): void {
    const context: common.Context = this.getUIContext().getHostContext() as common.Context;
    Shortcuts.init(context);
    this.shortcutList = Shortcuts.list();
  }

  // 常用语编辑：上屏改投到当前字段，目标应用不收到任何文字
  private enterShortcutEditor(item?: ShortcutItem): void {
    if (!this.fullExperience) {
      this.showFullExperienceDialog();
      return;
    }
    this.resetTouches();
    this.keyboard.resetComposition();
    this.englishBeforeEditor = this.englishMode;
    this.editor.begin(item);
    this.shortcutEditing = true;
    this.syncEditor();
    this.keyboard.setTextSink(this.makeSink());
    // 编辑条挂在原键盘上方，面板加高来容纳它，按键尺寸保持不变
    this.panelHistory = [];
    this.panelMode = PanelMode.LETTERS;
    this.bridge.resizePanel(true);
  }

  private exitShortcutEditor(): void {
    if (!this.shortcutEditing) {
      return;
    }
    this.resetTouches();
    this.shortcutEditing = false;
    this.setEnglishMode(this.englishBeforeEditor);
    this.keyboard.setTextSink(undefined);
    this.keyboard.resetComposition();
    this.editor.reset();
    this.syncEditor();
    this.bridge.resizePanel(false);
  }

  // 取消编辑回到常用语列表
  private cancelShortcutEditor(): void {
    this.exitShortcutEditor();
    this.panelHistory = [];
    this.panelMode = PanelMode.SHORTCUTS;
  }

  private inCodeField(): boolean {
    return this.shortcutEditing && this.editor.field === EDITOR_FIELD_CODE;
  }

  private setEditorField(field: number): void {
    if (!this.editor.setField(field)) {
      return;
    }
    this.syncEditor();
    this.keyboard.resetComposition();
    // 编码只收字母/数字，切到编码字段时强制英文；回内容字段还原进入前的语言
    this.setEnglishMode(field === EDITOR_FIELD_CODE ? true : this.englishBeforeEditor);
  }

  // 把编辑器状态镜像到 @State，界面靠这些字段刷新
  private syncEditor(): void {
    this.editorOrigin = this.editor.origin;
    this.editorCodes = this.editor.codes;
    this.editorContent = this.editor.content;
    this.editorField = this.editor.field;
    this.editorPrefix = this.editor.prefix();
    this.editorSuffix = this.editor.suffix();
    this.editorShowsCaret = this.editor.showsCaret();
  }

  private makeSink(): DraftSink {
    return new DraftSink(
      (text: string) => this.insertEditorText(text),
      (count: number) => this.deleteEditorText(count)
    );
  }

  private insertEditorText(text: string): void {
    const result: EditorEditResult = this.editor.insert(text);
    if (result === EditorEditResult.FULL) {
      this.showTip(`最多 ${Shortcuts.MAX_LENGTH} 字`);
      return;
    }
    if (result === EditorEditResult.NONE) {
      return;
    }
    this.syncEditor();
  }

  private deleteEditorText(count: number): void {
    if (!this.editor.delete(count)) {
      return;
    }
    this.syncEditor();
  }

  // 点内容框落点吸附成的字符下标：编辑器改光标，编辑条靠 prefix 变化自己滚动
  private pickCursor(index: number): void {
    this.editor.cursor = index;
    this.syncEditor();
  }

  private canSaveShortcut(): boolean {
    return this.editor.canSave();
  }

  private codePreview(): string {
    return this.editor.codePreview();
  }

  private saveShortcut(): void {
    if (!this.fullExperience) {
      this.showFullExperienceDialog();
      return;
    }
    const result: EditorSaveResult = this.editor.save();
    if (result === EditorSaveResult.EMPTY) {
      this.showTip('请填写内容和编码');
      return;
    }
    if (result === EditorSaveResult.INVALID) {
      this.showTip('保存失败，编码只能使用字母和数字');
      return;
    }
    this.loadShortcuts();
    this.exitShortcutEditor();
    this.panelHistory = [];
    this.panelMode = PanelMode.SHORTCUTS;
    this.showTip(result === EditorSaveResult.UPDATED ? '已保存' : '已添加');
  }

  private deleteShortcut(item: ShortcutItem): void {
    if (!this.fullExperience) {
      this.showFullExperienceDialog();
      return;
    }
    if (Shortcuts.remove(item.content)) {
      this.loadShortcuts();
      this.showTip('已删除');
    } else {
      this.showTip('删除失败');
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
        fontColor: DANGER_COLOR,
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

  // ---- 键盘调节 ----
  private enterKeyboardAdjust(): void {
    if (this.adjustMode) return;
    this.resetTouches();
    this.exitShortcutEditor();
    this.closeCandidatePanel();
    this.oneHandedExpanded = false;
    this.adjust.load();
    this.adjustMode = true;
    this.appliedAdjustHeight = -1;
    this.panelHistory = [];
    this.panelMode = PanelMode.LETTERS;
    this.applyAdjustGeometry();
  }

  private exitKeyboardAdjust(): void {
    if (!this.adjustMode) return;
    this.adjust.persist();
    this.adjustMode = false;
    this.resetTouches();
    this.syncContentInsets();
    this.panelMode = PanelMode.LETTERS;
  }

  // 新输入会话或隐藏键盘时退出调节，保留已应用并落盘的几何
  private resetKeyboardAdjust(): void {
    if (!this.adjustMode) return;
    this.adjust.persist();
    this.adjustMode = false;
    this.resetTouches();
    this.syncContentInsets();
  }

  private applyAdjustGeometry(): void {
    this.syncContentInsets();
    const height: number = this.adjust.getHeight();
    if (height === this.appliedAdjustHeight) return;
    this.appliedAdjustHeight = height;
    this.bridge.applyHeight(height, this.shortcutEditing);
  }

  private resetKeyboardGeometry(): void {
    this.adjust.reset();
    this.applyAdjustGeometry();
  }

  // ---- 单手模式 ----
  // 空白宽度不足 48vp（按钮 40vp + 两侧各 4vp 边距）或调节遮罩打开时收起并隐藏
  private clampOneHandedExpanded(): void {
    if (!this.oneHanded || this.adjustMode) {
      this.oneHandedExpanded = false;
      return;
    }
    const blank: number = KeyboardGeometry.oneHandedBlankWidthVp(this.panelWidth, this.contentLeft,
      this.contentWidth, this.oneHandedRightHanded);
    if (!KeyboardGeometry.hasOneHandedControlSpace(blank)) {
      this.oneHandedExpanded = false;
    }
  }

  private collapseOneHandedControls(): void {
    if (!this.oneHandedExpanded) {
      return;
    }
    this.oneHandedExpanded = false;
  }

  private toggleOneHanded(): void {
    this.resetTouches();
    this.closeGridPanels();
    const enabled: boolean = !Settings.isOneHandedEnabled();
    this.oneHanded = enabled;
    this.oneHandedExpanded = enabled;
    Settings.setOneHandedEnabled(enabled);
    this.bridge.resizePanel(this.shortcutEditing);
    this.syncContentInsets();
  }

  private switchOneHandedSide(): void {
    this.oneHandedExpanded = false;
    const targetOffset: number = Settings.getOneHandedOffsetRatio() > 0 ? -1 : 1;
    Settings.setKeyboardGeometry(Settings.getOneHandedKeyboardHeight(),
      Settings.getOneHandedWidthRatio(), targetOffset, true);
    this.syncContentInsets();
  }

  private openOneHandedAdjust(): void {
    this.oneHandedExpanded = false;
    this.enterKeyboardAdjust();
  }

  private exitOneHanded(): void {
    this.oneHandedExpanded = false;
    Settings.setOneHandedEnabled(false);
    this.bridge.resizePanel(this.shortcutEditing);
    this.syncContentInsets();
  }

  // ---- 触摸与反馈 ----
  private resetTouches(): void {
    this.keyTouch.reset();
    this.deletes.clear();
  }

  // 把控制器算好的按下态与气泡几何镜像到 @State，键面与气泡靠这些字段刷新
  private syncPressedUi(): void {
    const touch: KeyTouchController = this.keyTouch;
    this.pressedKeys = touch.pressedKeys;
    this.bubbleVisible = touch.bubbleVisible;
    this.bubbleLabel = touch.bubbleLabel;
    this.bubbleX = touch.bubbleX;
    this.bubbleY = touch.bubbleY;
    this.bubbleWidth = touch.bubbleWidth;
    this.choiceVisible = touch.choiceVisible;
    this.choiceChars = touch.choiceChars;
    this.choiceIndex = touch.choiceIndex;
  }

  private onPanelArea(newArea: Area): void {
    const width: number = Number(newArea.width);
    if (width > 0) {
      this.panelWidth = width;
    }
    const height: number = Number(newArea.height);
    if (height > 0) {
      this.panelHeight = height;
    }
    this.panelTop = Number(newArea.globalPosition.y);
    this.syncContentInsets();
  }

  private soundEffectForCommand(command: string): KeySoundEffect {
    if (command === KeyboardCommand.SPACE) {
      return KeySoundEffect.Space;
    }
    if (command === KeyboardCommand.BACKSPACE) {
      return KeySoundEffect.Delete;
    }
    if (command === KeyboardCommand.RETURN) {
      return KeySoundEffect.Return;
    }
    return KeySoundEffect.Standard;
  }

  private playKeyFeedback(effect: KeySoundEffect = KeySoundEffect.Standard): void {
    this.keySound.play(effect);
    this.keyHaptic.play();
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      Stack({ alignContent: Alignment.TopStart }) {
        Column() {
        if (this.shortcutEditing) {
          ShortcutEditorBar({
            origin: this.editorOrigin, codes: this.editorCodes,
            content: this.editorContent, field: this.editorField,
            canSave: this.canSaveShortcut(), codePreview: this.codePreview(),
            prefix: this.editorPrefix, suffix: this.editorSuffix,
            showCaret: this.editorShowsCaret,
            boundaries: this.editor.boundaries(this.editorContent),
            onCancel: () => this.cancelShortcutEditor(),
            onSave: () => this.saveShortcut(),
            onPickField: (field: number) => this.setEditorField(field),
            onPickCursor: (index: number) => this.pickCursor(index)
          })
        }
        // 拼音预览常显，菜单栏位置不随面板切换跳动
        PreviewBar({ text: this.preview })
        if (this.candidatesExpanded) {
          CandidateExpandPanel({
            candidates: this.candidates, pinyinList: this.pinyinList,
            showPinyin: this.layoutMode === LayoutMode.LX17 ? this.lx17WithLeftPrefix : true,
            candidateFontSize: this.candidateFontSize,
            isLastPage: this.isLastPage,
            resetToken: this.expandResetToken,
            onCandidate: (index: number) => this.dispatch(KeyboardCommand.candidate(index)),
            onCandidateLongPress: (index: number) => this.onCandidateLongPress(index),
            onPinyin: (index: number) => this.dispatch(KeyboardCommand.left(index)),
            onLoadMore: () => {
              this.keyboard.growCandidatePanel();
              this.syncFromKeyboard();
            },
            onDeleteTouch: (event: TouchEvent) => this.deletes.handleTouch(event),
            onReset: () => this.dispatch(KeyboardCommand.RESET),
            onCollapse: () => this.closeCandidatePanel()
          })
        } else {
          if (this.showsPanelToolbar()) {
            PanelToolbar({
              title: this.panelTitle(),
              showAdd: !this.adjustMode && this.panelMode === PanelMode.SHORTCUTS && this.fullExperience,
              onBack: () => {
                if (this.adjustMode) this.exitKeyboardAdjust();
                else this.closeGridPanels();
              },
              onAdd: () => this.enterShortcutEditor()
            })
          } else if (this.menuEditMode || this.candidates.length === 0) {
            MenuBar({
              editMode: this.menuEditMode, items: this.menuBarItems,
              highlighted: this.highlightedMenuIds(),
              blocked: this.blockedMenuIds(),
              settingsActive: this.panelMode === PanelMode.SETTINGS,
              contentWidth: this.contentWidth,
              resetToken: this.menuBarResetToken,
              onCommand: (command: string) => this.dispatch(command),
              onReorder: (from: number, to: number) => this.moveMenuBar(from, to),
              onRemove: (id: string) => this.removeMenuItemFromBar(id),
              onHeader: () => {
                if (this.menuEditMode) {
                  this.exitMenuEditMode();
                } else if (this.panelMode === PanelMode.SETTINGS) {
                  this.closeGridPanels();
                } else {
                  this.toggleSettingsPanel();
                }
              },
              onTrailing: () => {
                if (this.menuEditMode) this.exitMenuEditMode();
                else this.dispatch(KeyboardCommand.HIDE);
              }
            })
          } else {
            CandidateBar({
              candidates: this.candidates, pageNo: this.pageNo,
              candidateFontSize: this.candidateFontSize,
              candidatesFromEngine: this.candidatesFromEngine,
              arrowAtStart: this.candidateArrowAtStart,
              onCandidate: (index: number) => this.dispatch(KeyboardCommand.candidate(index)),
              onLongPress: (index: number) => this.onCandidateLongPress(index),
              onExpand: () => this.toggleCandidatePanel(),
              onClearAssociates: () => this.dispatch(KeyboardCommand.RESET)
            })
          }

          if (this.panelMode === PanelMode.LETTERS) {
            if (this.layoutMode === LayoutMode.QWERTY || this.layoutMode === LayoutMode.DOUBLE) {
              QwertyPanel({
                englishMode: this.englishMode,
                shiftOn: this.shiftOn, shiftLock: this.shiftLock,
                spellMode: this.spellMode, longPressTimeout: this.longPressTimeout,
                pressedKeys: this.pressedKeys, mnemonics: this.mnemonics,
                onKeyTouch: (keyId: string, label: string, choices: string[], initial: number,
                  event: TouchEvent, command: string) =>
                  this.keyTouch.handleKeyTouch(keyId, label, choices, initial, event, command),
                onDeleteTouch: (event: TouchEvent) => this.deletes.handleTouch(event),
                onShiftTap: () => this.onShiftTap(),
                onShiftDoubleTap: () => this.onShiftDoubleTap(),
                onShiftLongPress: () => this.onShiftLongPress(),
                onDispatch: (command: string) => this.dispatchWithFeedback(command)
              })
            } else if (this.layoutMode === LayoutMode.T9) {
              T9Panel({
                pinyinList: this.pinyinList, pinyinCode: this.pinyinCode,
                englishMode: this.englishMode, pressedKeys: this.pressedKeys,
                onKeyTouch: (keyId: string, label: string, choices: string[], initial: number,
                  event: TouchEvent, command: string) =>
                  this.keyTouch.handleKeyTouch(keyId, label, choices, initial, event, command),
                onDeleteTouch: (event: TouchEvent) => this.deletes.handleTouch(event),
                onDispatch: (command: string) => this.dispatchWithFeedback(command)
              })
            } else {
              KeyGridPanel({
                keys: this.isStroke() ? STROKE_KEYS : LX17_KEYS,
                sideKeys: this.isStroke() ? STROKE_SIDE_KEYS : [],
                columns: this.isStroke() ? 3 : 6,
                labelSize: this.isStroke() ? 22 : 15,
                showNumberKey: !this.isStroke(),
                showLeftPrefix: this.isStroke() ? true : this.lx17WithLeftPrefix,
                pinyinList: this.pinyinList, pinyinCode: this.pinyinCode,
                englishMode: this.englishMode, pressedKeys: this.pressedKeys,
                onKeyTouch: (keyId: string, label: string, choices: string[], initial: number,
                  event: TouchEvent, command: string) =>
                  this.keyTouch.handleKeyTouch(keyId, label, choices, initial, event, command),
                onDeleteTouch: (event: TouchEvent) => this.deletes.handleTouch(event),
                onDispatch: (command: string) => this.dispatchWithFeedback(command)
              })
            }
          } else if (this.panelMode === PanelMode.NUMBER) {
            NumberPanel({
              onDeleteTouch: (event: TouchEvent) => this.deletes.handleTouch(event),
              onDispatch: (command: string) => this.dispatchWithFeedback(command)
            })
          } else if (this.panelMode === PanelMode.SYMBOLS) {
            SymbolPanel({
              items: this.symbolItems(),
              titles: GridCatalog.titles(this.symbolGroups),
              category: this.symbolCategory, locked: this.symbolLocked,
              onPickCategory: (index: number) => this.pickCategory(Recents.KIND_SYMBOL, index),
              onTap: (item: string) => this.tapSymbol(item),
              onToggleLock: () => {
                this.symbolLocked = !this.symbolLocked;
              },
              onDeleteTouch: (event: TouchEvent) => this.deletes.handleTouch(event),
              onDispatch: (command: string) => this.dispatchWithFeedback(command)
            })
          } else if (this.panelMode === PanelMode.EMOJI) {
            EmojiPanel({
              items: this.emojiItems(),
              titles: GridCatalog.titles(this.emojiGroups),
              category: this.emojiCategory,
              onPickCategory: (index: number) => this.pickCategory(Recents.KIND_EMOJI, index),
              onTap: (item: string) => this.tapEmoji(item),
              onDeleteTouch: (event: TouchEvent) => this.deletes.handleTouch(event),
              onDispatch: (command: string) => this.dispatchWithFeedback(command)
            })
          } else if (this.panelMode === PanelMode.LAYOUTS) {
            LayoutsPanel({
              currentLayout: Settings.getLayout(),
              onChooseLayout: (layout: number) => this.chooseLayout(layout)
            })
          } else if (this.panelMode === PanelMode.SHORTCUTS) {
            ShortcutsPanel({
              items: this.shortcutList,
              onDispatch: (command: string) => this.dispatchWithFeedback(command),
              onEdit: (item: ShortcutItem) => this.enterShortcutEditor(item),
              onDelete: (item: ShortcutItem) => this.deleteShortcut(item)
            })
          } else if (this.panelMode === PanelMode.CLIPBOARD) {
            ClipboardPanel({
              items: this.clipboardList, granted: this.pasteboardGranted,
              onDispatch: (command: string) => this.dispatchWithFeedback(command),
              onPaste: () => this.clipboard.readFromSystem()
            })
          } else {
            SettingsPanel({
              incognito: this.incognito, fullExperience: this.fullExperience, oneHanded: this.oneHanded,
              order: this.menuOrder, barItems: this.menuBarItems,
              editMode: this.menuEditMode, panelWidth: this.contentWidth,
              onDispatch: (command: string) => this.dispatchWithFeedback(command),
              onBlocked: (id: string) => this.onMenuBlocked(id),
              onToggleBar: (id: string) => this.toggleMenuItemBar(id),
              onMoveOrder: (from: number, to: number) => this.moveMenuOrder(from, to)
            })
          }
        }
      }
      .width('100%')
      .height('100%')
      .backgroundColor(PANEL_BG)

      // 键盘调节遮罩盖住内容区，不随内容缩进裁切
      if (this.adjustMode) {
        KeyboardAdjustOverlay({
          panelWidth: this.contentWidth, panelHeight: this.panelHeight,
          controller: this.adjust,
          onChange: () => this.applyAdjustGeometry(),
          onCommit: () => this.adjust.persist(),
          onReset: () => this.resetKeyboardGeometry(),
          onDone: () => this.exitKeyboardAdjust()
        })
      }

      // 气泡挂在内容区栈顶，位置按内容区坐标算
      if (this.bubbleVisible) {
        CharBubble({
          label: this.bubbleLabel,
          x: this.bubbleX, y: this.bubbleY,
          bubbleWidth: this.bubbleWidth
        })
      }
      if (this.choiceVisible) {
        ChoiceBubble({
          chars: this.choiceChars,
          index: this.choiceIndex,
          x: this.bubbleX, y: this.bubbleY
        })
      }
      }
      .width(this.contentWidth)
      .height('100%')
      .position({ x: this.contentLeft, y: 0 })
      .backgroundColor(PANEL_BG)
      .clip(true)

      // 单手悬浮控件挂在全宽外层，不随内容区裁切；按空白侧居中
      if (this.oneHanded) {
        OneHandedControls({
          panelWidth: this.panelWidth, panelHeight: this.panelHeight,
          contentLeft: this.contentLeft, contentWidth: this.contentWidth,
          oneHandedEnabled: this.oneHanded, rightHanded: this.oneHandedRightHanded,
          expanded: this.oneHandedExpanded, adjustMode: this.adjustMode,
          editing: this.shortcutEditing,
          onExpand: () => {
            this.oneHandedExpanded = true;
          },
          onSwitchSide: () => this.switchOneHandedSide(),
          onAdjust: () => this.openOneHandedAdjust(),
          onExit: () => this.exitOneHanded()
        })
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(PANEL_BG)
    .onAreaChange((oldArea: Area, newArea: Area) => this.onPanelArea(newArea))
  }
}
