// 顶部固定区域（vp）：26vp 拼音预览 + 42vp 候选/工具栏，不随键盘调节缩放
export const PANEL_HEADER_HEIGHT_VP: number = 68;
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
