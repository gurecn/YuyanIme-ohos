// 顶部固定区域（vp）：26vp 拼音预览 + 42vp 候选/工具栏，不随键盘调节缩放
export const PANEL_HEADER_HEIGHT_VP: number = 68;
export const PREVIEW_BAR_HEIGHT_VP: number = 26;
// 按键区高度（vp）上下限，默认值见 Settings.DEFAULT_KEYBOARD_HEIGHT
export const KEYBOARD_HEIGHT_MIN_VP: number = 150;
export const KEYBOARD_HEIGHT_MAX_VP: number = 320;
// 面板宽度下限：不小于可用宽度的 65%，且不小于 300vp
export const KEYBOARD_WIDTH_MIN_VP: number = 300;
export const KEYBOARD_WIDTH_MIN_RATIO: number = 0.65;
// 单手模式宽度下限：默认宽度 80%，放宽到可用宽度的 50% 且不小于 200vp，避免默认值被 300vp 下限卡死
export const ONE_HANDED_KEYBOARD_WIDTH_MIN_VP: number = 200;
export const ONE_HANDED_KEYBOARD_WIDTH_MIN_RATIO: number = 0.5;
export const EDITOR_STRIP_HEIGHT_VP: number = 94;
// 展开候选面板的网格：4 列 5 行，一屏 20 个候选
export const CANDIDATE_PANEL_COLUMNS: number = 4;
export const CANDIDATE_PANEL_ROWS: number = 5;
// 左右两列固定宽度；网格宽度按剩余空间均分 4 列
export const CANDIDATE_PANEL_SIDE_WIDTH: number = 64;
// 展开时一批取 30 个候选，滚到底再向引擎续取一批
export const CANDIDATE_PANEL_BATCH: number = 30;

// ---- 按键气泡 ----
// 单击气泡：与按键同宽（至少 44vp）并浮在按键上方，避免遮挡手指
export const BUBBLE_HEIGHT_VP: number = 58;
export const BUBBLE_RAISE_VP: number = 58;
export const BUBBLE_TOP_MIN_VP: number = 2;
export const BUBBLE_SIDE_MARGIN_VP: number = 4;
export const CHAR_BUBBLE_MIN_WIDTH_VP: number = 44;
export const CHAR_BUBBLE_EXTRA_WIDTH_VP: number = 16;
// 长按候选气泡：每项 34x42vp，整行 52vp 高、左右各 4vp 内边距
export const CHOICE_ITEM_WIDTH_VP: number = 34;
export const CHOICE_ITEM_HEIGHT_VP: number = 42;
export const CHOICE_ROW_HEIGHT_VP: number = 52;
export const CHOICE_ROW_PADDING_VP: number = 4;

// ---- 工具栏 ----
// 编辑态左侧为返回 + 「定制工具栏」标题，非编辑态左侧为语燕图标
export const MENU_BAR_ITEM_WIDTH: number = 40;
export const MENU_BAR_EDIT_HEADER_WIDTH: number = 114;
export const MENU_BAR_ICON_WIDTH: number = 44;
export const MENU_BAR_RIGHT_WIDTH: number = 50;
// 右侧固定按钮（收起 / 完成）实占宽度，含分隔线
export const MENU_BAR_BUTTON_WIDTH: number = 47;
export const MENU_BAR_ICON_SIZE: number = 32;
export const MENU_BAR_ITEM_BG_SIZE: number = 34;
export const MENU_BAR_GLYPH_SIZE: number = 28;
export const MENU_BAR_BADGE_SIZE: number = 14;
export const MENU_BAR_HEIGHT: number = 42;

// 按下后横/纵向位移超过该值判定为滑动，收起气泡且不再上屏
export const KEY_MOVE_SLOP_VP: number = 24;
// 单手悬浮控件展开所需空白侧宽度：按钮 40vp + 两侧各 4vp 边距
export const ONE_HANDED_BLANK_MIN_VP: number = 48;
// 顶部固定区之外的键盘高度兜底（拿不到按键区域宽度时用）
export const KEY_FALLBACK_WIDTH_VP: number = 48;
