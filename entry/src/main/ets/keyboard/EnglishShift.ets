import { Settings } from '../core/Settings';

// 英文大小写状态机：临时 Shift、双击锁定与句首自动大写。
// 页面把 shiftOn/shiftLock 镜像到 @State，键面与 Shift 键靠镜像刷新
export class EnglishShift {
  shiftOn: boolean = false;
  shiftLock: boolean = false;
  private tail: string = '';

  // 英文开关或新会话：清空句首缓冲，自动大写开启时回到句首大写态
  reset(englishMode: boolean): void {
    this.tail = '';
    this.shiftLock = false;
    this.shiftOn = englishMode && Settings.getAutoShift();
  }

  // 当前是否输出大写：锁定大写或临时 Shift；仅英文生效
  capsActive(englishMode: boolean): boolean {
    return englishMode && (this.shiftOn || this.shiftLock);
  }

  // 键面字母：中文恒大写；英文按 Shift/Caps 显示大小写
  label(key: string, englishMode: boolean): string {
    if (!englishMode) {
      return key.toUpperCase();
    }
    return this.capsActive(englishMode) ? key.toUpperCase() : key;
  }

  tap(): void {
    if (this.shiftLock) {
      this.shiftLock = false;
      this.shiftOn = false;
      return;
    }
    this.shiftOn = !this.shiftOn;
  }

  doubleTap(): void {
    this.shiftLock = true;
    this.shiftOn = true;
  }

  // 记录英文已上屏文本并刷新大小写：打字母后复位 Shift，自动大写开启时在句首重新大写
  track(text: string, englishMode: boolean): void {
    if (!englishMode) {
      return;
    }
    this.tail = (this.tail + text).substring(Math.max(0, this.tail.length + text.length - 24));
    if (this.shiftLock) {
      this.shiftOn = true;
    } else if (Settings.getAutoShift()) {
      this.shiftOn = isSentenceStart(this.tail);
    } else {
      this.shiftOn = false;
    }
  }
}

// 句首判断与 iOS 正则一致：空文本或以句末标点（可带空格）结尾
function isSentenceStart(text: string): boolean {
  if (text.length === 0) {
    return true;
  }
  return /[。.?？!！\n][ ]*$/.test(text);
}
