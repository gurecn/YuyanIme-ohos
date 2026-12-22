import { KeyChoices, KeyboardCommand } from './KeyboardTypes';

export const QWERTY_ROW_TOP: string[] = ['q', 'w', 'e', 'r', 't', 'y', 'u', 'i', 'o', 'p'];
export const QWERTY_ROW_MIDDLE: string[] = ['a', 's', 'd', 'f', 'g', 'h', 'j', 'k', 'l'];
export const QWERTY_ROW_BOTTOM: string[] = ['z', 'x', 'c', 'v', 'b', 'n', 'm'];
// 三行键面摊平，双拼韵母提示按这个顺序对齐
export const QWERTY_KEYS: string[] = QWERTY_ROW_TOP.concat(QWERTY_ROW_MIDDLE, QWERTY_ROW_BOTTOM);

// 全键长按候选与右上角副符号，对齐 iOS FullChinese.plist / FullEnglish.plist
export const QWERTY_CHOICES: Map<string, KeyChoices> = new Map<string, KeyChoices>([
  ['q', { chars: ['1', 'Q', 'q'], initial: 0, sub: '1' }],
  ['w', { chars: ['W', '2', 'w'], initial: 1, sub: '2' }],
  ['e', { chars: ['E', '3', 'e'], initial: 1, sub: '3' }],
  ['r', { chars: ['R', '4', 'r'], initial: 1, sub: '4' }],
  ['t', { chars: ['T', '5', 't'], initial: 1, sub: '5' }],
  ['y', { chars: ['Y', '6', 'y'], initial: 1, sub: '6' }],
  ['u', { chars: ['U', '7', 'u'], initial: 1, sub: '7' }],
  ['i', { chars: ['I', '8', 'i'], initial: 1, sub: '8' }],
  ['o', { chars: ['O', '9', 'o'], initial: 1, sub: '9' }],
  ['p', { chars: ['P', 'p', '0'], initial: 2, sub: '0' }],
  ['a', { chars: ['~', 'A', 'a'], initial: 0, sub: '~' }],
  ['s', { chars: ['S', '!', 's'], initial: 1, sub: '!' }],
  ['d', { chars: ['D', '@', 'd'], initial: 1, sub: '@' }],
  ['f', { chars: ['F', '#', 'f'], initial: 1, sub: '#' }],
  ['g', { chars: ['G', '%', 'g'], initial: 1, sub: '%' }],
  ['h', { chars: ['H', '“', 'h'], initial: 1, sub: '“' }],
  ['j', { chars: ['J', '”', 'j'], initial: 1, sub: '”' }],
  ['k', { chars: ['K', '*', 'k'], initial: 1, sub: '*' }],
  ['l', { chars: ['L', 'l', '?'], initial: 2, sub: '?' }],
  ['z', { chars: ['(', 'Z', 'z'], initial: 0, sub: '(' }],
  ['x', { chars: ['X', ')', 'x'], initial: 1, sub: ')' }],
  ['c', { chars: ['C', '-', 'c'], initial: 1, sub: '-' }],
  ['v', { chars: ['V', '_', 'v'], initial: 1, sub: '_' }],
  ['b', { chars: ['B', '：', 'b'], initial: 1, sub: '：' }],
  ['n', { chars: ['N', '；', 'n'], initial: 1, sub: '；' }],
  ['m', { chars: ['M', 'm', '/'], initial: 2, sub: '/' }],
]);

// 符号/表情面板按分类展示，分类内的网格纵向滚动浏览（与 iOS 符号、表情键盘一致）
export interface GridGroup {
  title: string;
  items: string[];
}

// 独立数字键盘（对齐 iOS NineNumber.plist）：中间九宫格 1-9，左列可滚动标点，右列功能键
export const NUM_ROWS: string[][] = [
  ['1', '2', '3'],
  ['4', '5', '6'],
  ['7', '8', '9']
];
export const NUM_PUNCTUATIONS: string[] = ['+', '-', '*', '/', '%', '=', '(', ')', '#', ':', '￥'];

// 「常用」分类在没有历史记录时的兜底内容，取自 iOS SpecificSymbol.plist 的常用页
export const SYMBOL_COMMON: string[] = [
  '.', '。', '，', '？', '！', '、', '：', '；',
  '～', '-', '+', '&', '/', '_', '@', '#',
  '“', '”', '（', '）', '《', '》', '…', '·'
];

// 特殊符号分类，条目与分类顺序取自 iOS SpecificSymbol.plist
export const SYMBOL_GROUPS: GridGroup[] = [
  {
    title: '中文',
    items: [
      '，', '。', '？', '！', '～', '、', '：', '＃',
      '；', '％', '＊', '—', '……', '＆', '·', '￥',
      '（', '）', '‘', '’', '“', '”', '[', ']',
      '『', '』', '〔', '〕', '｛', '｝', '【', '】',
      '‖', '〖', '〗', '《', '》', '「', '」', '｜',
      '〈', '〉', '«', '»', '‹', '›'
    ]
  },
  {
    title: '英文',
    items: [
      ',', '.', '?', '!', ':', ';', '~', '-',
      '*', '_', '#', '@', '/', '=', '+', '&',
      '^', '%', '…', '(', ')', '<', '>', '|',
      '`', '·', '¥', '[', ']', '"', '{', '}',
      '–', '\'', '＂', '＇', '£', '¢', '$', '€'
    ]
  },
  {
    title: '数学',
    items: [
      '=', '+', '-', '·', '/', '×', '÷', '^',
      '＞', '＜', '≥', '≤', '≮', '≯', '≡', '≠',
      '≈', '≒', '±', '√', '³√', 'π', '%', '‰',
      '％', '℅', '½', '⅓', '⅔', '¼', '¾', '∶',
      '∵', '∴', '∷', '㏒', '㏑', '∫', '∬', '∭',
      '∮', '∯', '∰', '∂', '∑', '∏', '∈', '∉',
      '∅', '⊂', '⊃', '⊆', '⊇', '∀', '∃', '∩',
      '∪', '∧', '∨', '∞', '°', '℃', '℉', '㎎',
      '㎏', '㎜', '㎝', '㎞', '㎡', 'm³', 'ml', 'mol'
    ]
  },
  {
    title: '序号',
    items: [
      '①', '②', '③', '④', '⑤', '⑥', '⑦', '⑧',
      '⑨', '⑩', '❶', '❷', '❸', '❹', '❺', '❻',
      '❼', '❽', '❾', '❿', '⒈', '⒉', '⒊', '⒋',
      '⒌', '⒍', '⒎', '⒏', '⒐', '⒑', '⑴', '⑵',
      '⑶', '⑷', '⑸', '⑹', '⑺', '⑻', '⑼', '⑽',
      '㈠', '㈡', '㈢', '㈣', '㈤', '㈥', '㈦', '㈧',
      '㈨', '㈩', 'Ⅰ', 'Ⅱ', 'Ⅲ', 'Ⅳ', 'Ⅴ', 'Ⅵ',
      'Ⅶ', 'Ⅷ', 'Ⅸ', 'Ⅹ', 'Ⅺ', 'Ⅻ', 'ⅰ', 'ⅱ',
      'ⅲ', 'ⅳ', 'ⅴ', 'ⅵ', 'ⅶ', 'ⅷ', 'ⅸ', 'ⅹ'
    ]
  },
  {
    title: '符号',
    items: [
      '○', '◇', '□', '♢', '●', '◆', '■', '♡',
      '♤', '♧', '☆', '囍', '★', '△', '▽', '▲',
      '▼', '◢', '◣', '◤', '◥', '♟', '♚', '♛',
      '♞', '♝', '✘', '✔', '↣', '↑', '←', '↓',
      '→', '↔', '⇔', '↹', '↕', '♀', '♂', '☜',
      '☞', '¿', '♪', '♫', '♬', '※', '§', '¶',
      '©', '®', '™', '№', '☑', '†', '‡', '•'
    ]
  },
  {
    title: '网络',
    items: [
      '.com', '.cn', '.net', '.edu', '.org', '.gov', 'www.', 'http',
      'https', 'ftp', '@qq', '@163', '@126', '@gmail', '@sina', '@139',
      '@sohu', '@hotmail', '@outlook', '@live', '-', '/', ':', '@'
    ]
  }
];

// 「常用」分类在没有历史记录时的兜底内容
export const EMOJI_COMMON: string[] = [
  '😀', '😂', '😊', '😍', '🥰', '😘', '😎', '🤔',
  '😭', '😅', '😡', '👍', '👎', '👏', '🙏', '💪',
  '❤️', '🔥', '🎉', '🌹', '💯', '😴', '🙄', '🤣'
];

// 表情分类，条目按 iOS EmojiList.plist 的分类顺序整理
export const EMOJI_GROUPS: GridGroup[] = [
  {
    title: '黄脸',
    items: [
      '😀', '😃', '😄', '😁', '😆', '😅', '🤣', '😂',
      '🙂', '🙃', '😉', '😊', '😇', '🥰', '😍', '🤩',
      '😘', '😗', '😚', '😙', '🥲', '😋', '😛', '😜',
      '🤪', '😝', '🤑', '🤗', '🤭', '🤫', '🤔', '🤐',
      '🤨', '😐', '😑', '😶', '😏', '😒', '🙄', '😬',
      '🤥', '😌', '😔', '😪', '🤤', '😴', '😷', '🤒',
      '🤕', '🤢', '🤮', '🤧', '🥵', '🥶', '😵', '🤯',
      '🤠', '🥳', '😎', '🤓', '🧐', '😕', '😟', '🙁',
      '😮', '😯', '😲', '😳', '🥺', '😦', '😧', '😨',
      '😰', '😥', '😢', '😭', '😱', '😖', '😣', '😞',
      '😓', '😩', '😫', '🥱', '😤', '😡', '😠', '🤬',
      '😈', '👿', '💀', '💩', '🤡', '👹', '👺', '👻',
      '👽', '🤖', '😺', '😸', '😹', '😻', '😼', '😽',
      '🙀', '😿', '😾'
    ]
  },
  {
    title: '人物',
    items: [
      '👍', '👎', '👌', '🤌', '🤏', '✌️', '🤞', '🤟',
      '🤘', '🤙', '👈', '👉', '👆', '👇', '☝️', '✋',
      '🤚', '🖐️', '🖖', '👋', '🤝', '🙏', '✍️', '💅',
      '🤳', '💪', '🦾', '🫶', '❤️', '🧡', '💛', '💚',
      '💙', '💜', '🖤', '🤍', '🤎', '💔', '❣️', '💕',
      '💞', '💓', '💗', '💖', '💘', '💝', '👀', '👁️',
      '👄', '👂', '👃', '🧠', '🫀', '🦷', '👶', '👦',
      '👧', '👨', '👩', '👴', '👵', '🙈', '🙉', '🙊',
      '💃', '🕺', '🚶', '🏃', '👫', '👬', '👭', '💏',
      '💑', '👪'
    ]
  },
  {
    title: '自然',
    items: [
      '🐶', '🐱', '🐭', '🐹', '🐰', '🦊', '🐻', '🐼',
      '🐨', '🐯', '🦁', '🐮', '🐷', '🐸', '🐵', '🐔',
      '🐧', '🐦', '🐤', '🦆', '🦅', '🦉', '🦇', '🐺',
      '🐗', '🐴', '🦄', '🐝', '🐛', '🦋', '🐌', '🐞',
      '🐜', '🐢', '🐍', '🦎', '🐙', '🦑', '🦐', '🦀',
      '🐟', '🐠', '🐡', '🐬', '🐳', '🐋', '🦈', '🐊',
      '🐆', '🐅', '🌵', '🎄', '🌲', '🌳', '🌴', '🌱',
      '🌿', '☘️', '🍀', '🍃', '🍂', '🍁', '🍄', '🌾',
      '💐', '🌷', '🌹', '🌺', '🌻', '🌼', '🌸', '🌞',
      '🌝', '🌚', '🌙', '⭐️', '🌟', '✨', '⚡️', '🔥',
      '🌈', '☀️', '⛅️', '☁️', '🌧', '❄️', '☃️', '⛄️',
      '🌊', '💧'
    ]
  },
  {
    title: '食物',
    items: [
      '🍎', '🍐', '🍊', '🍋', '🍌', '🍉', '🍇', '🍓',
      '🫐', '🍈', '🍒', '🍑', '🥭', '🍍', '🥥', '🥝',
      '🍅', '🍆', '🥑', '🥦', '🥬', '🥒', '🌶️', '🌽',
      '🥕', '🧄', '🧅', '🥔', '🍠', '🥐', '🥯', '🍞',
      '🥖', '🧀', '🥚', '🍳', '🧇', '🥞', '🍔', '🍟',
      '🍕', '🌭', '🥪', '🌮', '🌯', '🥙', '🧆', '🍜',
      '🍝', '🍣', '🍱', '🍤', '🍙', '🍚', '🍛', '🍲',
      '🍥', '🥟', '🍦', '🍧', '🍨', '🍩', '🍪', '🎂',
      '🍰', '🧁', '🍫', '🍬', '🍭', '🍮', '🍯', '🍼',
      '☕️', '🍵', '🍶', '🍺', '🍻', '🥂', '🍷', '🍸',
      '🍹', '🧃', '🥤'
    ]
  },
  {
    title: '活动',
    items: [
      '⚽️', '🏀', '🏈', '⚾️', '🥎', '🎾', '🏐', '🏉',
      '🎱', '🏓', '🏸', '🏒', '🏑', '🥍', '🏏', '🥅',
      '⛳️', '🏹', '🎣', '🥊', '🥋', '🎽', '⛸️', '🥌',
      '🛷', '🎿', '⛷️', '🏂', '🏋️', '🤸', '🤺', '🤾',
      '🏌️', '🏇', '🧘', '🏄', '🏊', '🤽', '🚣', '🧗',
      '🚵', '🚴', '🏆', '🥇', '🥈', '🥉', '🏅', '🎖️',
      '🎗️', '🎫', '🎟️', '🎪', '🤹', '🎭', '🩰', '🎨',
      '🎬', '🎤', '🎧', '🎼', '🎹', '🥁', '🎷', '🎺',
      '🎸', '🪕', '🎻', '🎲', '♟️', '🎯', '🎳', '🎮',
      '🎰', '🧩', '🎁', '🎈', '🎊', '🎉'
    ]
  },
  {
    title: '物品',
    items: [
      '⌚️', '📱', '💻', '⌨️', '🖥', '🖨', '🖱', '💾',
      '💿', '📀', '📷', '📸', '📹', '🎥', '📺', '📻',
      '⏰', '⌛️', '📡', '🔋', '🔌', '💡', '🔦', '🕯',
      '💰', '💳', '💎', '🔑', '🔒', '🔨', '🔧', '🔩',
      '⚙️', '🧲', '🔫', '💉', '💊', '🚪', '🛏', '🛋',
      '🚽', '🚿', '🛁', '🧴', '🧹', '🧺', '🛒', '🚗',
      '🚕', '🚙', '🚌', '🚎', '🏎', '🚓', '🚑', '🚒',
      '🚲', '🛵', '🏍', '✈️', '🚀', '🚁', '⛵️', '🚢',
      '🚂', '🚆', '🚇', '🗿', '🗼', '🏰', '⛺️', '🌋'
    ]
  },
  {
    title: '旗帜',
    items: [
      '🇨🇳', '🇭🇰', '🇲🇴', '🇹🇼', '🇺🇸', '🇬🇧', '🇯🇵', '🇰🇷',
      '🇫🇷', '🇩🇪', '🇮🇹', '🇪🇸', '🇷🇺', '🇮🇳', '🇧🇷', '🇨🇦',
      '🇦🇺', '🇸🇬', '🇹🇭', '🇻🇳', '🇲🇾', '🇮🇩', '🇵🇭', '🇳🇱',
      '🇸🇪', '🇳🇴', '🇩🇰', '🇫🇮', '🇨🇭', '🇦🇹', '🇵🇱', '🇹🇷',
      '🇧🇪', '🇵🇹', '🇬🇷', '🇲🇽', '🇦🇷', '🇨🇱', '🇳🇿', '🇿🇦',
      '🏳️', '🏴', '🏁', '🚩', '🎌', '🏴‍☠️', '🇺🇳', '🇪🇺'
    ]
  }
];

export const T9_DIGITS: string[] = ['2', '3', '4', '5', '6', '7', '8', '9'];
export const T9_LETTERS: string[] = ['ABC', 'DEF', 'GHI', 'JKL', 'MNO', 'PQRS', 'TUV', 'WXYZ'];
// t9_pinyin 的 speller 使用分组大写字母，九键按键按分组送入
export const T9_KEYS: string[] = ['A', 'D', 'G', 'J', 'M', 'P', 'T', 'W'];
export const T9_PUNCTUATIONS: string[] = ['，', '。', '？', '！', '…', '：', '；', '~', '.', '-', '@'];
export const T9_ROWS: number[][] = [[0, 1, 2], [3, 4, 5], [6, 7, 8]];
// 九键长按候选，顺序与 iOS NineChinese.plist 的 chars 一致
export const T9_CHOICES: string[][] = [
  ['1'],
  ['A', 'B', 'C', '2', 'a', 'b', 'c'],
  ['D', 'E', 'F', 'd', 'e', 'f', '3'],
  ['4', 'G', 'H', 'I', 'g', 'h', 'i'],
  ['J', 'K', 'L', '5', 'j', 'k', 'l'],
  ['M', 'N', 'O', 'm', 'n', 'o', '6'],
  ['7', 'P', 'Q', 'R', 'S', 'p', 'q', 'r', 's'],
  ['T', 'U', 'V', '8', 't', 'u', 'v'],
  ['W', 'X', 'Y', 'Z', 'w', 'x', 'y', 'z', '9'],
];
export const T9_INITIAL: number[] = [0, 3, 6, 0, 3, 6, 0, 3, 8];

// 笔画/乱序17 的键面条目：label 是键面主符号，top 是键顶小字，bottom 是键底韵母提示。
// choices 是长按候选，缺省表示该键没有长按菜单；菜单默认落在第一项（对齐 Android 初始焦点）
export interface GridKey {
  label: string;
  top: string;
  bottom: string;
  command: string;
  choices?: string[];
}

// 笔画：prism 由 speller/algebra 的 xform 转成大写编码，送小写查不到音节（与乱序17 同口径）
export const STROKE_KEYS: GridKey[] = [
  { label: '一', top: '1', bottom: '', command: KeyboardCommand.char('H') },
  { label: '丨', top: '2', bottom: '', command: KeyboardCommand.char('S') },
  { label: '丿', top: '3', bottom: '', command: KeyboardCommand.char('P') },
  { label: '丶', top: '4', bottom: '', command: KeyboardCommand.char('N') },
  { label: '⼄', top: '5', bottom: '', command: KeyboardCommand.char('Z') },
  { label: '通配', top: '6', bottom: '', command: KeyboardCommand.char('X') },
  { label: '分词', top: '7', bottom: '', command: KeyboardCommand.APOSTROPHE },
  { label: '-', top: '8', bottom: '', command: KeyboardCommand.char('-') },
  { label: '=', top: '9', bottom: '', command: KeyboardCommand.char('=') },
];

// 笔画右列：删除键由面板按命令识别，触摸走长按连删而不是点击
export const STROKE_SIDE_KEYS: GridKey[] = [
  { label: '删除', top: '', bottom: '', command: KeyboardCommand.BACKSPACE },
  { label: '重输', top: '', bottom: '', command: KeyboardCommand.RESET },
  { label: '@', top: '', bottom: '', command: KeyboardCommand.raw('@') },
];

// 乱序17：17 个双拼键 + 删除铺满 6×3，没有右侧功能列。
// 拼写码是大写末码，小写会被 schema 当成单字简拼（与 iOS 的 uppercaseString 一致）
const LX17_TITLES: string[] = ['HP', 'Sh', 'Zh', 'B', 'oXv', 'MS',
  'L', 'D', 'Y', 'WZ', 'JK', 'NR',
  'Ch', 'Q~', 'G', 'FC', 'T'];
const LX17_CODES: string[] = ['H', 'S', 'Z', 'B', 'X', 'M',
  'L', 'D', 'Y', 'W', 'J', 'N',
  'C', 'Q', 'G', 'F', 'T'];
const LX17_MNEMONICS: string[] = ['a ia ua', 'en in', 'ang iao', 'ao iong', 'uai uan', 'ie uo',
  'ai ue', 'u', 'eng ing', 'e', 'i', 'an',
  'iang ui', 'ian uang', 'ei un', 'iu ou', 'er ong'];
// 乱序17 长按候选，顺序与 LX17_TITLES 对齐，取 Android PopupPreset 对应键的条目；
// 键面不显示小符号副标（Android 的 labelSmall），所以不带 PopupSmallPreset 的标点
const LX17_CHOICES: string[][] = [
  ['H', 'P', 'A', 'h', 'p', 'a'],
  ['sh', 'Sh'],
  ['zh', 'Zh'],
  ['b', 'B'],
  ['V', 'X', 'O', '³', 'v', 'x', 'o'],
  ['s', 'm', 'S', 'M'],
  ['l', 'L'],
  ['d', 'D'],
  ['y', 'Y'],
  ['Z', 'W', 'E', '⁵', 'z', 'w', 'e'],
  ['I', 'K', 'J', '⁶', 'i', 'k', 'j'],
  ['r', 'n', 'R', 'N'],
  ['Ch', 'ch'],
  ['q', 'Q'],
  ['g', 'G'],
  ['f', 'C', 'c', 'F'],
  ['t', 'T'],
];

export const LX17_KEYS: GridKey[] = LX17_TITLES.map((title: string, index: number): GridKey => {
  return {
    label: title,
    top: '',
    bottom: LX17_MNEMONICS[index],
    command: KeyboardCommand.char(LX17_CODES[index]),
    choices: LX17_CHOICES[index]
  };
}).concat([
  { label: '删除', top: '', bottom: '', command: KeyboardCommand.BACKSPACE }
]);

// 双拼韵母提示，按 QWERTY 键位给出当前方案的韵母，取自 iOS YYIDoublePinyinMnemonicMap
export const DOUBLE_MNEMONICS: Map<string, Map<string, string>> = new Map<string, Map<string, string>>([
  ['natural', new Map<string, string>([
    ['Q', 'iu'], ['W', 'ia ua'], ['R', 'uan van'], ['T', 'ue ve'], ['Y', 'uai ing'],
    ['U', 'sh'], ['I', 'ch'], ['O', 'uo'], ['P', 'un vn'], ['S', 'iong ong'],
    ['D', 'iang uang'], ['F', 'en'], ['G', 'eng'], ['H', 'ang'], ['J', 'an'],
    ['K', 'ao'], ['L', 'ai'], ['Z', 'ei'], ['X', 'ie'], ['C', 'iao'],
    ['V', 'ui zh'], ['B', 'ou'], ['N', 'in'], ['M', 'ian']])],
  ['abc', new Map<string, string>([
    ['Q', 'ei'], ['W', 'ian'], ['E', 'ch'], ['R', 'iu er'], ['T', 'iang uang'],
    ['Y', 'ing'], ['O', 'uo'], ['P', 'uan'], ['A', 'zh'], ['S', 'iong ong'],
    ['D', 'ia ua'], ['F', 'en'], ['G', 'eng'], ['H', 'ang'], ['J', 'an'],
    ['K', 'ao'], ['L', 'ai'], ['Z', 'iao'], ['X', 'ie'],
    ['C', 'in uai'], ['V', 've sh'], ['B', 'ou'], ['N', 'un'], ['M', 'ue ui']])],
  ['mspy', new Map<string, string>([
    ['Q', 'iu'], ['W', 'ia ua'], ['R', 'uan er'], ['T', 'ue'], ['Y', 'uai v'],
    ['U', 'sh'], ['I', 'ch'], ['O', 'uo'], ['P', 'un'], ['S', 'ong iong'],
    ['D', 'iang uang'], ['F', 'en'], ['G', 'eng'], ['H', 'ang'], ['J', 'an'],
    ['K', 'ao'], ['L', 'ai'], ['Z', 'ei'], ['X', 'ie'], ['C', 'iao'],
    ['V', 've ui zh'], ['B', 'ou'], ['N', 'in'], ['M', 'ian']])],
  ['sogou', new Map<string, string>([
    ['Q', 'iu'], ['W', 'ia ua'], ['R', 'uan er'], ['T', 'ue ve'], ['Y', 'uai v'],
    ['U', 'sh'], ['I', 'ch'], ['O', 'uo'], ['P', 'un'], ['S', 'ong iong'],
    ['D', 'iang uang'], ['F', 'en'], ['G', 'eng'], ['H', 'ang'], ['J', 'an'],
    ['K', 'ao'], ['L', 'ai'], ['Z', 'ei'], ['X', 'ie'], ['C', 'iao'],
    ['V', 'ui zh'], ['B', 'ou'], ['N', 'in'], ['M', 'ian']])],
  ['ziguang', new Map<string, string>([
    ['Q', 'ao'], ['W', 'en'], ['R', 'an'], ['T', 'eng'], ['Y', 'in uai'],
    ['U', 'zh'], ['I', 'sh'], ['O', 'uo'], ['P', 'ai'], ['A', 'ch'],
    ['S', 'ang'], ['D', 'ie'], ['F', 'ian'], ['G', 'iang uang'],
    ['H', 'ong iong'], ['J', 'iu er'], ['K', 'ei'], ['L', 'uan'], ['Z', 'ou'],
    ['X', 'ia ua'], ['B', 'iao'], ['N', 'ui ve ue'], ['M', 'un']])],
  ['flypy', new Map<string, string>([
    ['Q', 'iu'], ['W', 'ei'], ['R', 'uan van'], ['T', 'ue ve'], ['Y', 'un vn'],
    ['U', 'sh'], ['I', 'ch'], ['O', 'uo'], ['P', 'ie'], ['S', 'iong ong'],
    ['D', 'ai'], ['F', 'en'], ['G', 'eng'], ['H', 'ang'], ['J', 'an'],
    ['K', 'ing uai'], ['L', 'iang uang'], ['Z', 'ou'], ['X', 'ia ua'], ['C', 'ao'],
    ['V', 'ui zh'], ['B', 'in'], ['N', 'iao'], ['M', 'ian']])],
]);
