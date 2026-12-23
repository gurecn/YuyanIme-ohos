import { InputMethodExtensionContext, inputMethodEngine } from '@kit.IMEKit';
import { common } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { RimeEngine } from '../core/RimeEngine';
import { Settings } from '../core/Settings';
import { PrivacyManager } from '../core/PrivacyMode';
import { ShortcutItem, Shortcuts } from '../core/Shortcuts';
import { ClipboardItem } from '../core/Clipboard';
import { Recents } from '../core/Recents';
import { BaseKeyboard, TextSink } from '../keyboard/BaseKeyboard';
import { ClipboardController } from '../keyboard/ClipboardController';
import { EnglishShift } from '../keyboard/EnglishShift';
import { GridCatalog } from '../keyboard/GridCatalog';
import { KeyboardAdjustController } from '../keyboard/KeyboardAdjustController';
import { KeyboardGeometry } from '../keyboard/KeyboardGeometry';
import { KeyHaptic } from '../keyboard/KeyHaptic';
import { KeySound, KeySoundEffect } from '../keyboard/KeySound';
import { MenuConfig } from '../keyboard/MenuConfig';
import { PlatformBridge } from '../keyboard/PlatformBridge';
import { SpaceCursorGesture } from '../keyboard/SpaceCursorGesture';
import {
  EditorEditResult,EditorSaveResult,EDITOR_FIELD_CODE,EDITOR_FIELD_CONTENT,ShortcutEditor
} from '../keyboard/ShortcutEditor';
import {
  CandidateSource,KeyboardCommand,KEY_CODE_APOSTROPHE,KEY_CODE_BACKSPACE,KEY_CODE_COMMA,KEY_CODE_PERIOD,LayoutMode,PanelMode
} from '../keyboard/KeyboardTypes';
import {
  GridGroup, LX17_KEYS, STROKE_KEYS, STROKE_SIDE_KEYS
} from '../keyboard/KeyMaps';
import {
  ACCENT_COLOR, BUBBLE_BG, CATEGORY_DIVIDER, DANGER_COLOR, DIVIDING_LINE, ICON_DIM, KEY_BG, KEY_COLOR,
  PANEL_BG, PANEL_TOOLBAR_BG, PREVIEW_BG, PREVIEW_TEXT, SUB_COLOR, TOOLBAR_BG
} from '../keyboard/KeyboardTheme';
import { DoubleKeyboard } from '../keyboard/DoubleKeyboard';
import { Lx17Keyboard } from '../keyboard/Lx17Keyboard';
import { QwertyKeyboard } from '../keyboard/QwertyKeyboard';
import { StrokeKeyboard } from '../keyboard/StrokeKeyboard';
import { T9Keyboard } from '../keyboard/T9Keyboard';
import { CandidateBar, CandidateExpandPanel } from '../keyboard/ui/CandidateViews';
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

// 工具栏尺寸：编辑态左侧为返回+标题，右侧为分隔线与固定按钮，菜单项每格 40
const MENU_EDIT_HEADER_WIDTH: number = 114;
const MENU_BAR_RIGHT_WIDTH: number = 50;
const MENU_BAR_ITEM_WIDTH: number = 40;
const MENU_DRAG_LONG_PRESS_MS: number = 300;
const MENU_DRAG_SLOP: number = 8;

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
// 单根手指的一次按键会话：多指同时按下时各自记录状态，互不覆盖
class PressSession {
  fingerId: number = -1;
  keyId: string = '';
  label: string = '';
  command: string = '';
  choices: string[] = [];
  initial: number = 0;
  startX: number = 0;
  startY: number = 0;
  keyX: number = 0;
  keyY: number = 0;
  keyW: number = 48;
  bubbleVisible: boolean = false;
  moved: boolean = false;
  long: boolean = false;
  choiceChars: string[] = [];
  choiceIndex: number = 0;
  timer: number = -1;
  cursor: SpaceCursorGesture | null = null;
}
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
  private keyBubbleOn: boolean = false;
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
  // 工具栏拖拽：长按后跟手移动，松手才真正换位（不在拖拽中改数组，避免触摸目标被重建）
  @State barDragId: string = '';
  @State barDragGhostX: number = 0;
  @State barScrollX: number = 0;
  private barDragFingerId: number = -1;
  private barDragFromIndex: number = -1;
  private barDragStartX: number = 0;
  private barDragStartGhostX: number = 0;
  private barDragDeltaX: number = 0;
  private barDragScrolling: boolean = false;
  private barScrollStartX: number = 0;
  private barDragTimer: number = -1;
  private suppressBarTap: boolean = false;
  private suppressBarTapTimer: number = -1;
  private adjust: KeyboardAdjustController = new KeyboardAdjustController();
  private appliedAdjustHeight: number = -1;
  private panelTop: number = 0;
  @StorageProp('rimeReady') @Watch('onEngineReady') rimeReady: boolean = false;
  @StorageProp('yuyanLayout') @Watch('onLayoutChanged') activeLayout: number = -1;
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
  // 内容框横向滚动器与可视宽度（vp），用于让光标始终可见
  private contentScroller: Scroller = new Scroller();
  private contentFieldWidth: number = 0;
  // 每根手指的按键会话（触控 id 为键），多指重叠按下互不覆盖
  private pressFingers: Map<number, PressSession> = new Map<number, PressSession>();
  // 当前按在删除键上的手指
  private deleteFingers: Set<number> = new Set<number>();
  // 删除键长按连删：按住 400ms 后每 50ms 删一次
  private deleteHoldTimer: number = -1;
  private deleteRepeatTimer: number = -1;
  private deleteRepeating: boolean = false;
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
    Recents.init(this.getUIContext().getHostContext() as common.Context);
    this.reloadGrids();
    this.loadSettings();
    this.inputStartHandler = (controller: inputMethodEngine.KeyboardController,
      client: inputMethodEngine.InputClient) => {
      // 新输入会话不继承上一次的草稿重定向，避免把文字吞进面板
      this.resetKeyboardAdjust();
      this.oneHandedExpanded = false;
      this.exitShortcutEditor();
      this.resetMenuBarDrag();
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
    this.resetMenuBarDrag();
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
    this.keyBubbleOn = Settings.getKeyBubble();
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
    if (this.symbolCategory >= this.symbolGroups.length) {
      this.symbolCategory = 0;
    }
    if (this.emojiCategory >= this.emojiGroups.length) {
      this.emojiCategory = 0;
    }
  }

  private categoryTitles(kind: string): string[] {
    const groups: GridGroup[] = kind === Recents.KIND_EMOJI ? this.emojiGroups : this.symbolGroups;
    const titles: string[] = [];
    for (const group of groups) {
      titles.push(group.title);
    }
    return titles;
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

  // 表情网格第 8 格（下标 7）留给右上角悬浮的删除按钮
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
    this.resetMenuBarDrag();
    this.panelHistory = [];
    this.panelMode = PanelMode.LETTERS;
    this.menuEditMode = false;
  }

  // 菜单定制编辑态：设置面板与工具栏同时进入编辑，返回/完成都回到输入键盘
  private enterMenuEditMode(): void {
    this.exitShortcutEditor();
    this.resetTouches();
    this.resetMenuBarDrag();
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

  private clearBarDragTimer(): void {
    if (this.barDragTimer >= 0) {
      clearTimeout(this.barDragTimer);
      this.barDragTimer = -1;
    }
  }

  private resetMenuBarDrag(): void {
    this.clearBarDragTimer();
    this.barDragId = '';
    this.barDragFingerId = -1;
    this.barDragFromIndex = -1;
    this.barDragDeltaX = 0;
    this.barDragScrolling = false;
    this.barScrollX = 0;
  }

  private maxBarScrollX(): number {
    return Math.max(0, this.menuBarItems.length * MENU_BAR_ITEM_WIDTH - this.menuBarListWidth());
  }

  private handleBarTouch(id: string, index: number, event: TouchEvent): void {
    if (!this.menuEditMode) {
      return;
    }
    if (event.type === TouchType.Down) {
      if (this.barDragFingerId >= 0) {
        return;
      }
      const touch: TouchObject | undefined = event.changedTouches.length > 0
        ? event.changedTouches[0] : (event.touches.length > 0 ? event.touches[0] : undefined);
      if (touch === undefined) {
        return;
      }
      this.barDragFingerId = touch.id;
      this.barDragFromIndex = index;
      this.barDragStartX = touch.windowX;
      this.barDragDeltaX = 0;
      this.barDragScrolling = false;
      this.barScrollStartX = this.barScrollX;
      const maxX: number = Math.max(0, this.menuBarListWidth() - MENU_BAR_ITEM_WIDTH);
      this.barDragGhostX = this.clamp(index * MENU_BAR_ITEM_WIDTH - this.barScrollX, 0, maxX);
      this.barDragStartGhostX = this.barDragGhostX;
      this.clearBarDragTimer();
      this.barDragTimer = setTimeout(() => {
        this.barDragTimer = -1;
        if (this.barDragFingerId >= 0 && !this.barDragScrolling) {
          this.barDragId = id;
        }
      }, MENU_DRAG_LONG_PRESS_MS);
      return;
    }
    if (this.barDragFingerId < 0) {
      return;
    }
    if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
      this.finishBarDrag(event.type === TouchType.Up);
      return;
    }
    if (event.type !== TouchType.Move) {
      return;
    }
    let touch: TouchObject | undefined = undefined;
    for (const item of event.changedTouches) {
      if (item.id === this.barDragFingerId) {
        touch = item;
        break;
      }
    }
    if (touch === undefined) {
      for (const item of event.touches) {
        if (item.id === this.barDragFingerId) {
          touch = item;
          break;
        }
      }
    }
    if (touch === undefined) {
      return;
    }
    const dx: number = touch.windowX - this.barDragStartX;
    if (this.barDragId.length === 0) {
      if (Math.abs(dx) > MENU_DRAG_SLOP) {
        this.clearBarDragTimer();
        if (this.maxBarScrollX() > 0) {
          // 未满长按就滑动：当作横向滚动；长按后才是拖拽排序
          this.barDragScrolling = true;
          this.barScrollX = this.clamp(this.barScrollStartX - dx, 0, this.maxBarScrollX());
          return;
        }
        // 工具栏装得下时滑动不产生滚动，直接进入拖拽，避免短列表拖不动
        this.barDragId = id;
      } else {
        return;
      }
    }
    this.barDragDeltaX = dx;
    const maxX: number = Math.max(0, this.menuBarListWidth() - MENU_BAR_ITEM_WIDTH);
    this.barDragGhostX = this.clamp(this.barDragStartGhostX + dx, 0, maxX);
  }

  private finishBarDrag(commit: boolean): void {
    const wasDragging: boolean = this.barDragId.length > 0;
    const wasScrolling: boolean = this.barDragScrolling;
    const from: number = this.barDragFromIndex;
    const count: number = this.menuBarItems.length;
    const delta: number = this.barDragDeltaX;
    this.clearBarDragTimer();
    this.barDragId = '';
    this.barDragFingerId = -1;
    this.barDragFromIndex = -1;
    this.barDragDeltaX = 0;
    this.barDragScrolling = false;
    if (wasDragging && commit && from >= 0 && count > 0) {
      const target: number = this.clamp(from + Math.round(delta / MENU_BAR_ITEM_WIDTH), 0, count - 1);
      if (target !== from) {
        this.moveMenuBar(from, target);
      }
    }
    if (wasDragging || wasScrolling) {
      this.suppressBarTap = true;
      if (this.suppressBarTapTimer >= 0) {
        clearTimeout(this.suppressBarTapTimer);
      }
      this.suppressBarTapTimer = setTimeout(() => {
        this.suppressBarTap = false;
        this.suppressBarTapTimer = -1;
      }, 150);
    }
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
    this.barScrollX = Math.min(this.barScrollX, this.maxBarScrollX());
  }

  private onBarItemTap(id: string): void {
    if (this.suppressBarTap) {
      return;
    }
    if (this.menuEditMode) {
      this.removeMenuItemFromBar(id);
      return;
    }
    this.dispatch(MenuConfig.commandOf(id));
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

  // 工具栏右侧固定占位：分隔线 1 + 收起键 47 + 右侧内边距 2；编辑态左侧为返回+标题
  private menuBarLeftWidth(): number {
    return this.menuEditMode ? MENU_EDIT_HEADER_WIDTH : 44;
  }

  private menuBarListWidth(): number {
    const available: number = Math.max(this.contentWidth - this.menuBarLeftWidth() - MENU_BAR_RIGHT_WIDTH, 0);
    const items: number = this.menuBarItems.length * MENU_BAR_ITEM_WIDTH;
    return Math.min(items, available);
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

  // 英文大小写状态复位：清空句首缓冲，自动大写开启时进入句首（空文本）大写态
  private resetShiftState(): void {
    this.shift.reset(this.englishMode);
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
    this.syncShift();
  }

  private onShiftDoubleTap(): void {
    this.collapseOneHandedControls();
    this.playKeyFeedback();
    this.shift.doubleTap();
    this.syncShift();
  }

  private trackEnglishText(text: string): void {
    this.shift.track(text, this.englishMode);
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

  // 笔画与乱序17 共用同一个键面组件，只差键表、列数、字号与是否带右侧功能列
  private isStroke(): boolean {
    return this.layoutMode === LayoutMode.STROKE;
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

  // 回到键盘或切面板时清掉拖拽残留（列表可能在长按计时器触发前就被卸载）
  private toggleSettingsPanel(): void {
    const wasEditing: boolean = this.shortcutEditing;
    this.exitShortcutEditor();
    this.resetTouches();
    this.resetMenuBarDrag();
    this.panelHistory = [];
    this.menuEditMode = false;
    this.panelMode = wasEditing ? PanelMode.LETTERS : PanelMode.SETTINGS;
  }

  // 键盘内的常用语：列表直接取引擎的 PhraseStore，进面板时重新查一次
  private loadShortcuts(): void {
    const context: common.Context = this.getUIContext().getHostContext() as common.Context;
    Shortcuts.init(context);
    this.shortcutList = Shortcuts.list();
  }

  // 常用语编辑：上屏改投到当前字段，目标应用不收到任何文字
  private enterShortcutEditor(item?: ShortcutItem): void {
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
    this.ensureCaretVisible();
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
    if (field === EDITOR_FIELD_CONTENT) {
      this.ensureCaretVisible();
    }
  }

  // 把编辑器状态镜像到 @State，界面靠这些字段刷新
  private syncEditor(): void {
    this.editorOrigin = this.editor.origin;
    this.editorCodes = this.editor.codes;
    this.editorContent = this.editor.content;
    this.editorField = this.editor.field;
  }

  private makeSink(): TextSink {
    return new EditorSink(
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
    this.ensureCaretVisible();
  }

  private deleteEditorText(count: number): void {
    if (!this.editor.delete(count)) {
      return;
    }
    this.syncEditor();
    this.ensureCaretVisible();
  }

  private showsContentCaret(): boolean {
    return this.editor.showsCaret();
  }

  private contentPrefix(): string {
    return this.editor.prefix();
  }

  private contentSuffix(): string {
    return this.editor.suffix();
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
      this.editor.cursor = 0;
      this.syncEditor();
      return;
    }
    const current = this.contentScroller.currentOffset();
    const targetX: number = event.x + (current === undefined ? 0 : current.xOffset);
    const boundaries: number[] = this.editor.boundaries(text);
    let best: number = 0;
    let bestDistance: number = Math.abs(targetX);
    for (const boundary of boundaries) {
      const distance: number = Math.abs(this.prefixWidthVp(text.substring(0, boundary)) - targetX);
      if (distance < bestDistance) {
        bestDistance = distance;
        best = boundary;
      }
    }
    this.editor.cursor = best;
    this.syncEditor();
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
    return this.editor.canSave();
  }

  private codePreview(): string {
    return this.editor.codePreview();
  }

  private saveShortcut(): void {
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

  private clamp(value: number, min: number, max: number): number {
    return Math.max(min, Math.min(max, value));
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
  private activeKeyboardHeight(): number {
    return Settings.isOneHandedEnabled()
      ? Settings.getOneHandedKeyboardHeight() : Settings.getKeyboardHeight();
  }

  private oneHandedBlankWidth(): number {
    if (!this.oneHanded) {
      return 0;
    }
    if (this.oneHandedRightHanded) {
      return Math.max(0, Math.min(this.panelWidth, this.contentLeft));
    }
    const keyboardRight: number = Math.min(this.panelWidth, this.contentLeft + this.contentWidth);
    return Math.max(0, this.panelWidth - keyboardRight);
  }

  // 空白宽度不足 48vp（按钮 40vp + 两侧各 4vp 边距）或调节遮罩打开时收起并隐藏
  private clampOneHandedExpanded(): void {
    if (!this.oneHanded || this.adjustMode || this.oneHandedBlankWidth() < 48) {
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

  private touchList(event: TouchEvent): TouchObject[] {
    if (event.changedTouches.length > 0) {
      return event.changedTouches;
    }
    return event.touches.length > 0 ? event.touches : [];
  }

  private handleKeyTouch(keyId: string, label: string, choices: string[], initial: number,
    event: TouchEvent, command: string): void {
    if (event.type === TouchType.Down) {
      this.onKeyDown(keyId, label, choices, initial, event, command);
    } else if (event.type === TouchType.Move) {
      this.onKeyMove(event);
    } else if (event.type === TouchType.Up) {
      this.onKeyUp(keyId, event);
    } else if (event.type === TouchType.Cancel) {
      this.onKeyCancel(keyId, event);
    }
  }

  private onKeyDown(keyId: string, label: string, choices: string[], initial: number,
    event: TouchEvent, command: string): void {
    const touches: TouchObject[] = this.touchList(event);
    if (touches.length === 0) {
      return;
    }
    const fresh: TouchObject[] = [];
    for (const touch of touches) {
      if (event.changedTouches.length > 0 || !this.pressFingers.has(touch.id)) {
        fresh.push(touch);
      }
    }
    if (fresh.length === 0) {
      return;
    }
    this.collapseOneHandedControls();
    this.playKeyFeedback(this.soundEffectForCommand(command));
    const area: Area = event.target.area;
    for (const touch of fresh) {
      this.startPress(touch, area, keyId, label, choices, initial, command);
    }
    this.syncPressedUi();
  }

  private startPress(touch: TouchObject, area: Area, keyId: string, label: string, choices: string[],
    initial: number, command: string): void {
    const existing: PressSession | undefined = this.pressFingers.get(touch.id);
    if (existing !== undefined) {
      this.endPressTimer(existing);
      if (existing.cursor !== null) {
        existing.cursor.cancel();
      }
      this.pressFingers.delete(touch.id);
    }
    const press: PressSession = new PressSession();
    press.fingerId = touch.id;
    press.keyId = keyId;
    press.label = label;
    press.command = command;
    press.choices = choices.slice();
    press.initial = initial;
    press.startX = touch.windowX;
    press.startY = touch.windowY;
    const keyW: number = Number(area.width);
    if (keyW > 0) {
      press.keyX = Number(area.globalPosition.x) - this.contentLeft;
      press.keyY = Number(area.globalPosition.y) - this.panelTop;
      press.keyW = keyW;
    } else {
      press.keyX = touch.windowX - this.contentLeft - 24;
      press.keyY = touch.windowY - this.panelTop - 40;
      press.keyW = 48;
    }
    press.bubbleVisible = label.length > 0 && this.keyBubbleOn;
    if (press.choices.length > 0) {
      press.timer = setTimeout(() => this.startChoice(touch.id), Settings.getLongPressTimeout());
    }
    if (keyId === 'space') {
      press.cursor = this.openSpaceCursor();
      press.cursor.begin(touch.windowX - this.contentLeft, touch.windowY - this.panelTop);
    }
    this.pressFingers.set(touch.id, press);
  }

  private openSpaceCursor(): SpaceCursorGesture {
    const cursor: SpaceCursorGesture = new SpaceCursorGesture((dir: number) => {
      this.keyboard.moveCursor(dir);
    });
    cursor.configure(Settings.getSpaceSwipeMoveCursor(), Settings.getSwipeMoveCursorSpeed());
    return cursor;
  }

  private endPressTimer(press: PressSession): void {
    if (press.timer >= 0) {
      clearTimeout(press.timer);
      press.timer = -1;
    }
  }

  private onSpaceSwipeEngage(press: PressSession): void {
    this.endPressTimer(press);
    press.long = false;
    press.moved = true;
    press.bubbleVisible = false;
    press.choiceChars = [];
    this.syncPressedUi();
  }

  private startChoice(fingerId: number): void {
    const press: PressSession | undefined = this.pressFingers.get(fingerId);
    if (press === undefined) {
      return;
    }
    press.timer = -1;
    if (press.moved || press.choices.length === 0) {
      return;
    }
    press.long = true;
    press.choiceChars = press.choices;
    press.choiceIndex = press.initial;
    this.syncPressedUi();
  }

  private onKeyMove(event: TouchEvent): void {
    const touches: TouchObject[] = this.touchList(event);
    for (const touch of touches) {
      const press: PressSession | undefined = this.pressFingers.get(touch.id);
      if (press === undefined) {
        continue;
      }
      if (press.cursor !== null && press.cursor.isEnabled()) {
        const handled: boolean = press.cursor.move(touch.windowX - this.contentLeft,
          touch.windowY - this.panelTop, this.contentWidth, () => this.onSpaceSwipeEngage(press));
        if (handled) {
          continue;
        }
      }
      if (press.long && press.choiceChars.length > 0) {
        const width: number = press.choiceChars.length * 34 + 8;
        const choiceX: number = this.clamp(press.keyX + (press.keyW - width) / 2, 4,
          this.contentWidth - width - 4);
        const index: number = Math.floor((touch.windowX - this.contentLeft - choiceX) / 34);
        const next: number = this.clamp(index, 0, press.choiceChars.length - 1);
        if (next !== press.choiceIndex) {
          press.choiceIndex = next;
          this.syncPressedUi();
        }
        continue;
      }
      if (!press.moved && (Math.abs(touch.windowX - press.startX) > 24 ||
        Math.abs(touch.windowY - press.startY) > 24)) {
        press.moved = true;
        press.bubbleVisible = false;
        this.syncPressedUi();
      }
    }
  }

  private releaseIds(event: TouchEvent, keyId: string): number[] {
    const ids: number[] = [];
    if (event.changedTouches.length > 0) {
      for (const touch of event.changedTouches) {
        ids.push(touch.id);
      }
      return ids;
    }
    // 缺少 changedTouches 时按键 id 兜底取出该键上的所有手指，避免残留会话
    this.pressFingers.forEach((press: PressSession, id: number) => {
      if (press.keyId === keyId) {
        ids.push(id);
      }
    });
    return ids;
  }

  private onKeyUp(keyId: string, event: TouchEvent): void {
    const ids: number[] = this.releaseIds(event, keyId);
    for (const id of ids) {
      const press: PressSession | undefined = this.pressFingers.get(id);
      if (press === undefined) {
        continue;
      }
      this.pressFingers.delete(id);
      this.finishPress(press, true);
    }
    this.syncPressedUi();
  }

  private finishPress(press: PressSession, commit: boolean): void {
    this.endPressTimer(press);
    const swiped: boolean = press.cursor !== null ? press.cursor.end() : false;
    const wasLong: boolean = press.long;
    const choice: string = wasLong && press.choiceChars.length > 0 ?
      press.choiceChars[press.choiceIndex] : '';
    if (!commit || swiped) {
      return;
    }
    if (wasLong) {
      if (choice.length > 0) {
        this.dispatch(KeyboardCommand.raw(choice));
      }
    } else if (!press.moved && press.command.length > 0) {
      this.dispatch(press.command);
    }
  }

  private onKeyCancel(keyId: string, event: TouchEvent): void {
    const ids: number[] = this.releaseIds(event, keyId);
    for (const id of ids) {
      const press: PressSession | undefined = this.pressFingers.get(id);
      if (press === undefined) {
        continue;
      }
      this.pressFingers.delete(id);
      this.finishPress(press, false);
    }
    this.syncPressedUi();
  }

  private syncPressedUi(): void {
    const keys: string[] = [];
    let choiceOwner: PressSession | null = null;
    let tapOwner: PressSession | null = null;
    this.pressFingers.forEach((press: PressSession) => {
      if (keys.indexOf(press.keyId) < 0) {
        keys.push(press.keyId);
      }
      if (press.long && press.choiceChars.length > 0) {
        choiceOwner = press;
      } else if (press.bubbleVisible && press.label.length > 0) {
        tapOwner = press;
      }
    });
    this.pressedKeys = keys;
    if (choiceOwner !== null) {
      const owner: PressSession = choiceOwner;
      const width: number = owner.choiceChars.length * 34 + 8;
      this.bubbleVisible = false;
      this.choiceChars = owner.choiceChars.slice();
      this.choiceIndex = owner.choiceIndex;
      this.choiceVisible = true;
      this.bubbleX = this.clamp(owner.keyX + (owner.keyW - width) / 2, 4, this.contentWidth - width - 4);
      this.bubbleY = Math.max(2, owner.keyY - 58);
      return;
    }
    if (tapOwner !== null) {
      const owner: PressSession = tapOwner;
      const width: number = Math.max(owner.keyW + 16, 44);
      this.choiceVisible = false;
      this.choiceChars = [];
      this.choiceIndex = 0;
      this.bubbleLabel = owner.label;
      this.bubbleWidth = width;
      this.bubbleX = this.clamp(owner.keyX + (owner.keyW - width) / 2, 4, this.contentWidth - width - 4);
      this.bubbleY = Math.max(2, owner.keyY - 58);
      this.bubbleVisible = true;
      return;
    }
    this.bubbleVisible = false;
    this.choiceVisible = false;
    this.choiceChars = [];
    this.choiceIndex = 0;
  }

  private cancelAllPresses(): void {
    this.pressFingers.forEach((press: PressSession) => {
      this.endPressTimer(press);
      if (press.cursor !== null) {
        press.cursor.cancel();
      }
    });
    this.pressFingers.clear();
    this.syncPressedUi();
  }

  private clearDeleteTouches(): void {
    this.deleteFingers.clear();
    this.stopDeleteRepeat();
  }

  private resetTouches(): void {
    this.cancelAllPresses();
    this.clearDeleteTouches();
  }

  // 删除键触摸：短按删一个，按住 400ms 后开始以 50ms 间隔连删，抬起立即停止；
  // 多指同时按住删除键时只在第一根落下时计时、最后一根抬起时结束
  private handleDeleteTouch(event: TouchEvent): void {
    if (event.type === TouchType.Down) {
      this.onDeleteDown(event);
    } else if (event.type === TouchType.Up) {
      this.onDeleteUp(event);
    } else if (event.type === TouchType.Cancel) {
      this.onDeleteCancel(event);
    }
  }

  private onDeleteDown(event: TouchEvent): void {
    const touches: TouchObject[] = this.touchList(event);
    if (touches.length === 0) {
      return;
    }
    const wasEmpty: boolean = this.deleteFingers.size === 0;
    let added: boolean = false;
    for (const touch of touches) {
      if (this.deleteFingers.has(touch.id)) {
        continue;
      }
      this.deleteFingers.add(touch.id);
      added = true;
    }
    if (!added) {
      return;
    }
    this.collapseOneHandedControls();
    this.playKeyFeedback(KeySoundEffect.Delete);
    if (wasEmpty) {
      this.deleteRepeating = false;
      if (this.deleteHoldTimer >= 0) {
        clearTimeout(this.deleteHoldTimer);
      }
      this.deleteHoldTimer = setTimeout(() => this.startDeleteRepeat(), 400);
    }
  }

  private deleteIds(event: TouchEvent): number[] {
    const ids: number[] = [];
    if (event.changedTouches.length > 0) {
      for (const touch of event.changedTouches) {
        ids.push(touch.id);
      }
      return ids;
    }
    this.deleteFingers.forEach((id: number) => {
      ids.push(id);
    });
    return ids;
  }

  private onDeleteUp(event: TouchEvent): void {
    const ids: number[] = this.deleteIds(event);
    let released: boolean = false;
    for (const id of ids) {
      if (this.deleteFingers.delete(id)) {
        released = true;
      }
    }
    if (!released || this.deleteFingers.size > 0) {
      return;
    }
    const repeated: boolean = this.deleteRepeating;
    this.stopDeleteRepeat();
    if (!repeated) {
      this.dispatch(KeyboardCommand.BACKSPACE);
    }
  }

  private onDeleteCancel(event: TouchEvent): void {
    const ids: number[] = this.deleteIds(event);
    for (const id of ids) {
      this.deleteFingers.delete(id);
    }
    if (this.deleteFingers.size === 0) {
      this.stopDeleteRepeat();
    }
  }

  private startDeleteRepeat(): void {
    this.deleteHoldTimer = -1;
    if (this.deleteFingers.size === 0) {
      return;
    }
    this.deleteRepeating = true;
    this.dispatch(KeyboardCommand.BACKSPACE);
    if (this.deleteRepeatTimer >= 0) {
      clearInterval(this.deleteRepeatTimer);
    }
    this.deleteRepeatTimer = setInterval(() => {
      if (this.deleteFingers.size > 0) {
        this.dispatch(KeyboardCommand.BACKSPACE);
      }
    }, 50);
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

  private dispatchWithFeedback(command: string): void {
    this.playKeyFeedback(this.soundEffectForCommand(command));
    this.dispatch(command);
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      Stack({ alignContent: Alignment.TopStart }) {
        Column() {
        if (this.shortcutEditing) {
          ShortcutEditorBar({
            origin: this.editorOrigin,
            codes: this.editorCodes,
            content: this.editorContent,
            field: this.editorField,
            canSave: this.canSaveShortcut(),
            codePreview: this.codePreview(),
            prefix: this.contentPrefix(),
            suffix: this.contentSuffix(),
            showCaret: this.showsContentCaret(),
            scroller: this.contentScroller,
            onCancel: () => this.cancelShortcutEditor(),
            onSave: () => this.saveShortcut(),
            onPickField: (field: number) => this.setEditorField(field),
            onContentTap: (event: ClickEvent) => this.onContentTap(event),
            onFieldResize: (width: number) => {
              this.contentFieldWidth = width;
              this.ensureCaretVisible();
            }
          })
        }
        // 拼音预览常显，菜单栏位置不随面板切换跳动
        this.previewBar()
        if (this.candidatesExpanded) {
          CandidateExpandPanel({
            candidates: this.candidates,
            pinyinList: this.pinyinList,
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
            onDeleteTouch: (event: TouchEvent) => this.handleDeleteTouch(event),
            onReset: () => this.dispatch(KeyboardCommand.RESET),
            onCollapse: () => this.closeCandidatePanel()
          })
        } else {
          if (this.showsPanelToolbar()) {
            this.panelToolbar(this.panelTitle(), !this.adjustMode && this.panelMode === PanelMode.SHORTCUTS)
          } else if (this.menuEditMode || this.candidates.length === 0) {
            this.menuBar()
          } else {
            CandidateBar({
              candidates: this.candidates,
              pageNo: this.pageNo,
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
                shiftOn: this.shiftOn,
                shiftLock: this.shiftLock,
                pressedKeys: this.pressedKeys,
                mnemonics: this.mnemonics,
                onKeyTouch: (keyId: string, label: string, choices: string[], initial: number,
                  event: TouchEvent, command: string) =>
                  this.handleKeyTouch(keyId, label, choices, initial, event, command),
                onDeleteTouch: (event: TouchEvent) => this.handleDeleteTouch(event),
                onShiftTap: () => this.onShiftTap(),
                onShiftDoubleTap: () => this.onShiftDoubleTap(),
                onDispatch: (command: string) => this.dispatchWithFeedback(command)
              })
            } else if (this.layoutMode === LayoutMode.T9) {
              T9Panel({
                pinyinList: this.pinyinList,
                pinyinCode: this.pinyinCode,
                englishMode: this.englishMode,
                pressedKeys: this.pressedKeys,
                onKeyTouch: (keyId: string, label: string, choices: string[], initial: number,
                  event: TouchEvent, command: string) =>
                  this.handleKeyTouch(keyId, label, choices, initial, event, command),
                onDeleteTouch: (event: TouchEvent) => this.handleDeleteTouch(event),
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
                pinyinList: this.pinyinList,
                pinyinCode: this.pinyinCode,
                englishMode: this.englishMode,
                pressedKeys: this.pressedKeys,
                onKeyTouch: (keyId: string, label: string, choices: string[], initial: number,
                  event: TouchEvent, command: string) =>
                  this.handleKeyTouch(keyId, label, choices, initial, event, command),
                onDeleteTouch: (event: TouchEvent) => this.handleDeleteTouch(event),
                onDispatch: (command: string) => this.dispatchWithFeedback(command)
              })
            }
          } else if (this.panelMode === PanelMode.NUMBER) {
            NumberPanel({
              onDeleteTouch: (event: TouchEvent) => this.handleDeleteTouch(event),
              onDispatch: (command: string) => this.dispatchWithFeedback(command)
            })
          } else if (this.panelMode === PanelMode.SYMBOLS) {
            SymbolPanel({
              items: this.symbolItems(),
              titles: this.categoryTitles(Recents.KIND_SYMBOL),
              category: this.symbolCategory,
              locked: this.symbolLocked,
              onPickCategory: (index: number) => this.pickCategory(Recents.KIND_SYMBOL, index),
              onTap: (item: string) => this.tapSymbol(item),
              onToggleLock: () => {
                this.symbolLocked = !this.symbolLocked;
              },
              onDeleteTouch: (event: TouchEvent) => this.handleDeleteTouch(event),
              onDispatch: (command: string) => this.dispatchWithFeedback(command)
            })
          } else if (this.panelMode === PanelMode.EMOJI) {
            EmojiPanel({
              items: this.emojiDisplayItems(),
              titles: this.categoryTitles(Recents.KIND_EMOJI),
              category: this.emojiCategory,
              onPickCategory: (index: number) => this.pickCategory(Recents.KIND_EMOJI, index),
              onTap: (item: string) => this.tapEmoji(item),
              onDeleteTouch: (event: TouchEvent) => this.handleDeleteTouch(event),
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
              items: this.clipboardList,
              granted: this.pasteboardGranted,
              onDispatch: (command: string) => this.dispatchWithFeedback(command),
              onPaste: () => this.clipboard.readFromSystem()
            })
          } else {
            SettingsPanel({
              incognito: this.incognito,
              oneHanded: this.oneHanded,
              order: this.menuOrder,
              barItems: this.menuBarItems,
              editMode: this.menuEditMode,
              panelWidth: this.contentWidth,
              onDispatch: (command: string) => this.dispatchWithFeedback(command),
              onBlocked: () => this.showTip('无痕模式下已禁用该功能'),
              onToggleBar: (id: string) => this.toggleMenuItemBar(id),
              onMoveOrder: (from: number, to: number) => this.moveMenuOrder(from, to)
            })
          }
        }
      }
      .width('100%')
      .height('100%')
      .backgroundColor(PANEL_BG)

      if (this.adjustMode) {
        KeyboardAdjustOverlay({
          panelWidth: this.contentWidth,
          panelHeight: this.panelHeight,
          controller: this.adjust,
          onChange: () => this.applyAdjustGeometry(),
          onCommit: () => this.adjust.persist(),
          onReset: () => this.resetKeyboardGeometry(),
          onDone: () => this.exitKeyboardAdjust()
        })
      }

      if (this.bubbleVisible) {
        this.charBubble()
      }
      if (this.choiceVisible) {
        this.choiceBubble()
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
          panelWidth: this.panelWidth,
          panelHeight: this.panelHeight,
          contentLeft: this.contentLeft,
          contentWidth: this.contentWidth,
          oneHandedEnabled: this.oneHanded,
          rightHanded: this.oneHandedRightHanded,
          expanded: this.oneHandedExpanded,
          adjustMode: this.adjustMode,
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

  // 单击气泡：与按键同宽并浮在按键上方，避免遮挡手指
  @Builder
  charBubble() {
    Text(this.bubbleLabel)
      .fontSize(this.bubbleLabel.length > 1 ? 16 : 25)
      .fontColor(KEY_COLOR)
      .width(this.bubbleWidth)
      .height(58)
      .textAlign(TextAlign.Center)
      .borderRadius(10)
      .backgroundColor(BUBBLE_BG)
      .shadow({ radius: 2, color: '#4D000000', offsetX: 0, offsetY: 0 })
      .position({ x: this.bubbleX, y: this.bubbleY })
  }

  // 长按气泡：白底黑字，选中项为蓝色圆角块白字
  @Builder
  choiceBubble() {
    Row() {
      ForEach(this.choiceChars, (item: string, index: number) => {
        Text(item)
          .fontSize(item.length > 1 ? 18 : 25)
          .fontWeight(this.choiceIndex === index ? FontWeight.Medium : FontWeight.Normal)
          .fontColor(this.choiceIndex === index ? '#FFFFFF' : KEY_COLOR)
          .width(34)
          .height(42)
          .textAlign(TextAlign.Center)
          .borderRadius(3)
          .backgroundColor(this.choiceIndex === index ? ACCENT_COLOR : '#00000000')
      }, (item: string, index: number) => `choice-${index}-${item}`)
    }
    .height(52)
    .padding({ left: 4, right: 4 })
    .borderRadius(4)
    .backgroundColor(BUBBLE_BG)
    .shadow({ radius: 2, color: '#4D000000', offsetX: 0, offsetY: 0 })
    .position({ x: this.bubbleX, y: this.bubbleY })
  }

  // 工具栏：自定义菜单项水平排列，长按可拖拽调整顺序；编辑态左侧换成返回+「定制工具栏」，右侧为完成键
  // 设置菜单页左上角保持语燕图标但换成选中态，再点回到输入键盘
  @Builder
  menuBar() {
    Row() {
      if (this.menuEditMode) {
        Row() {
          Image($r('app.media.ic_menu_back'))
            .width(18)
            .height(18)
            .fillColor(KEY_COLOR)
          Text('定制工具栏')
            .fontSize(15)
            .fontWeight(FontWeight.Medium)
            .fontColor(KEY_COLOR)
            .margin({ left: 6 })
            .maxLines(1)
        }
        .width(MENU_EDIT_HEADER_WIDTH)
        .height('100%')
        .padding({ left: 8 })
        .alignItems(VerticalAlign.Center)
        .onClick(() => this.exitMenuEditMode())
      } else {
        Row() {
          if (this.panelMode === PanelMode.SETTINGS) {
            Image($r('app.media.ic_menu_yuyan_active'))
              .width(32)
              .height(32)
          } else {
            Image($r('app.media.ic_menu_yuyan_normal'))
              .width(32)
              .height(32)
              .fillColor(KEY_COLOR)
          }
        }
        .width(44)
        .height('100%')
        .justifyContent(FlexAlign.Center)
        .onClick(() => {
          if (this.panelMode === PanelMode.SETTINGS) {
            this.closeGridPanels();
          } else {
            this.toggleSettingsPanel();
          }
        })
      }

      Blank()

      if (this.menuEditMode) {
        this.menuBarList(true)
      } else {
        this.menuBarList(false)
      }

      Divider()
        .vertical(true)
        .height(24)
        .strokeWidth(1)
        .color(CATEGORY_DIVIDER)

      Row() {
        if (this.menuEditMode) {
          Image($r('app.media.ic_menu_done'))
            .width(32)
            .height(32)
            .fillColor(ACCENT_COLOR)
        } else {
          Image($r('app.media.ic_menu_hide_keyboard'))
            .width(32)
            .height(32)
            .fillColor(KEY_COLOR)
        }
      }
      .width(47)
      .height('100%')
      .justifyContent(FlexAlign.Center)
      .onClick(() => {
        if (this.menuEditMode) {
          this.exitMenuEditMode();
        } else {
          this.dispatch(KeyboardCommand.HIDE);
        }
      })
    }
    .width('100%')
    .height(42)
    .padding({ right: 2 })
    .backgroundColor(TOOLBAR_BG)
  }

  // 编辑态横向工具栏：自绘可滚动画布（不用 List 内置滚动，避免与拖拽抢触摸）；长按 300ms 拖拽排序，未满长按就滑动则横向滚动
  @Builder
  menuBarList(editable: boolean) {
    if (editable) {
      this.editableBar()
    } else {
      this.readonlyBar()
    }
  }

  @Builder
  readonlyBar() {
    List() {
      ForEach(this.menuBarItems, (id: string) => {
        ListItem() {
          this.menuBarItem(id)
        }
        .width(MENU_BAR_ITEM_WIDTH)
        .height('100%')
      }, (id: string) => id)
    }
    .listDirection(Axis.Horizontal)
    .width(this.menuBarListWidth())
    .height('100%')
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.None)
  }

  @Builder
  editableBar() {
    Stack({ alignContent: Alignment.TopStart }) {
      Row() {
        ForEach(this.menuBarItems, (id: string, index: number) => {
          Stack() {
            this.menuBarItem(id)
          }
          .width(MENU_BAR_ITEM_WIDTH)
          .height('100%')
          .opacity(this.barDragId === id ? 0.25 : 1)
          .onTouch((event: TouchEvent) => this.handleBarTouch(id, index, event))
        }, (id: string) => id)
      }
      .width(this.menuBarItems.length * MENU_BAR_ITEM_WIDTH)
      .height('100%')
      .position({ x: -this.barScrollX, y: 0 })

      if (this.barDragId.length > 0) {
        Stack() {
          this.barGhostItem(this.barDragId)
        }
        .width(MENU_BAR_ITEM_WIDTH)
        .height('100%')
        .position({ x: this.barDragGhostX, y: 0 })
        .hitTestBehavior(HitTestMode.None)
        .opacity(0.95)
      }
    }
    .width(this.menuBarListWidth())
    .height('100%')
    .clip(true)
  }

  @Builder
  barGhostItem(id: string) {
    Stack() {
      Stack() {
        Image(MenuConfig.iconOf(id))
          .width(28)
          .height(28)
          .fillColor(ICON_DIM)
        Image($r('app.media.ic_menu_minus'))
          .width(14)
          .height(14)
          .fillColor(ACCENT_COLOR)
          .offset({ x: 9, y: -9 })
      }
      .width(34)
      .height(34)
      .borderRadius(17)
      .backgroundColor(KEY_BG)
      .shadow({ radius: 6, color: '#33000000', offsetX: 0, offsetY: 2 })
    }
    .width(MENU_BAR_ITEM_WIDTH)
    .height('100%')
  }

  @Builder
  menuBarItem(id: string) {
    Stack() {
      Stack() {
        Image(MenuConfig.iconOf(id))
          .width(28)
          .height(28)
          .fillColor(this.isMenuBarHighlighted(id) ? ACCENT_COLOR : ICON_DIM)
        if (this.menuEditMode) {
          Image($r('app.media.ic_menu_minus'))
            .width(14)
            .height(14)
            .fillColor(ACCENT_COLOR)
            .offset({ x: 9, y: -9 })
        }
      }
      .width(34)
      .height(34)
      .borderRadius(17)
      .backgroundColor(KEY_BG)
    }
    .width(MENU_BAR_ITEM_WIDTH)
    .height('100%')
    .onClick(() => this.onBarItemTap(id))
  }

  @Builder
  previewBar() {
    Row() {
      Text(this.preview)
        .fontSize(14)
        .fontColor(PREVIEW_TEXT)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .width('100%')
    .height(26)
    .padding({ left: 14, right: 14 })
    .backgroundColor(PREVIEW_BG)
  }

  // 子面板头部：左侧返回+标题（常用语右侧带加号），替换键盘菜单栏
  @Builder
  panelToolbar(title: string, showAdd: boolean) {
    Row() {
      Row() {
        Image($r('app.media.ic_menu_back'))
          .width(15)
          .height(15)
          .fillColor(KEY_COLOR)
        Text(title)
          .fontSize(16)
          .fontColor(KEY_COLOR)
          .margin({ left: 6 })
      }
      .height('100%')
      .padding({ left: 14, right: 12 })
      .alignItems(VerticalAlign.Center)
      .onClick(() => {
        if (this.adjustMode) {
          this.exitKeyboardAdjust();
        } else {
          this.closeGridPanels();
        }
      })

      Blank()

      if (showAdd) {
        Row() {
          Image($r('app.media.ic_menu_plus'))
            .width(24)
            .height(24)
            .fillColor(ACCENT_COLOR)
        }
        .width(44)
        .height('100%')
        .justifyContent(FlexAlign.Center)
        .margin({ right: 6 })
        .onClick(() => this.enterShortcutEditor())
      }
    }
    .width('100%')
    .height(42)
    .backgroundColor(PANEL_TOOLBAR_BG)
    .border({ width: { bottom: 0.5 }, color: DIVIDING_LINE })
  }
}
