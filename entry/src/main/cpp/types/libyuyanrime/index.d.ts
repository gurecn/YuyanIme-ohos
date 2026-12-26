export interface RimeContextInfo {
  composition: string;
  cursorPos: number;
  candidates: string[];
  comments: string[];
  selectKeys: string;
  pageSize: number;
  pageNo: number;
  highlightedIndex: number;
  isLastPage: boolean;
  preview: string;
}

export interface RimeStatusInfo {
  schemaId: string;
  schemaName: string;
  isAsciiMode: boolean;
  isFullShape: boolean;
  isSimplified: boolean;
  isTraditional: boolean;
  isComposing: boolean;
  isDisabled: boolean;
}

export const startup: (userDir: string, sharedDir: string, fullCheck: boolean) => boolean;

/** 后台线程启动引擎并在同一把锁内选择方案，返回 Promise 避免阻塞输入法主线程 */
export const startupAsync: (userDir: string, sharedDir: string, fullCheck: boolean,
  schemaId: string) => Promise<boolean>;

export const shutdown: () => void;

export const isLicensed: () => boolean;

export const setPageSize: (pageSize: number) => void;

export const processKey: (keycode: number, mask: number) => boolean;

export const replaceKey: (caretPos: number, length: number, key: string) => boolean;

export const clearComposition: () => void;

export const getCommit: () => string | null;

export const getContext: () => RimeContextInfo | null;

export const getStatus: () => RimeStatusInfo | null;

export const setOption: (name: string, value: boolean) => void;

export const getCurrentSchema: () => string;

export const selectSchema: (schemaId: string) => boolean;

export const selectCandidate: (index: number) => boolean;

/** 判断候选是否来自用户词典（只有用户词才允许删除） */
export const isUserDictCandidate: (index: number) => boolean;

/** 删除用户词（系统词库不可删，调用前应先 isUserDictCandidate 判断） */
export const deleteCandidate: (index: number) => boolean;

/** 查上一个上屏词的联想词，索引顺序与 selectAssociate 一致 */
export const getAssociateList: (word: string) => string[];

/** 更新选中联想词的权重，文本由宿主自己上屏 */
export const selectAssociate: (index: number) => boolean;

export const getKeycodeByName: (name: string) => number;

/** 返回候选拼音列表，以换行分隔 */
export const getRimePinyins: () => string;

/** 选择候选拼音，索引与 getRimePinyins 的顺序一致 */
export const selectRimePinyin: (index: number) => boolean;

/** 返回 "0" 无算式 / "2" 需扩大窗口 / "1\n<候选行>" */
export const getYuyanExpressionCandidates: (text: string, window: number) => string;

/** 每行格式：codes<TAB>keep<TAB>updated_at<TAB>content */
export const getYuyanPhrases: () => string;

export const addYuyanPhrase: (codes: string, content: string, keep: boolean) => boolean;

export const removeYuyanPhrase: (content: string) => boolean;

/** 按内容前四个汉字派生默认快捷码（拼音首字母，跳过非汉字），无汉字返回空串 */
export const deriveYuyanPhraseCode: (content: string) => string;

/** 开关隐私模式：true 时停止自造词与词频学习，可随时调用 */
export const setPrivacyMode: (enabled: boolean) => boolean;

/** 清空常用语（需引擎已启动且授权有效），完成后内存与文件都会回到默认值 */
export const clearPhrases: () => boolean;

/** 探测 userDir 下各 *.userdb 的文件锁是否被其它进程持有；宿主应用直接读写用户词库前先用它判断 */
export const isUserDictLocked: (userDir: string) => boolean;
