// 面板高度（vp）：扩展创建面板时按基础高度，键盘页进入常用语编辑时临时加高编辑条
export const PANEL_BASE_HEIGHT_VP: number = 300;
export const EDITOR_STRIP_HEIGHT_VP: number = 94;

// 展开候选面板的网格：4 列 5 行，一屏 20 个候选
export const CANDIDATE_PANEL_COLUMNS: number = 4;
export const CANDIDATE_PANEL_ROWS: number = 5;
// 左右两列固定宽度；网格宽度按剩余空间均分 4 列
export const CANDIDATE_PANEL_SIDE_WIDTH: number = 64;
// 展开时一批取 30 个候选，滚到底再向引擎续取一批
export const CANDIDATE_PANEL_BATCH: number = 30;
