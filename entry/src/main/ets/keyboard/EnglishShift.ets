// 英文大小写状态机：临时 Shift 与双击锁定。
// 页面把 shiftOn/shiftLock 镜像到 @State，键面与 Shift 键靠镜像刷新
export class EnglishShift {
  shiftOn: boolean = false;
  shiftLock: boolean = false;
  // 临时 Shift 的首字母大写对整个词生效：后续字母让键面复位，但候选与上屏仍保持首字母大写
  wordCapital: boolean = false;

  // 英文开关或新会话：复位大小写
  reset(): void {
    this.shiftLock = false;
    this.shiftOn = false;
    this.wordCapital = false;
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

  // 候选词 / 预编辑 / 上屏文本的大小写：锁定全大写，临时 Shift 首字母大写，其余小写；
  applyCase(text: string): string {
    if (text.length === 0) {
      return text;
    }
    for (let i = 0; i < text.length; i++) {
      if (text.charCodeAt(i) > 0x7F) {
        return text;
      }
    }
    const lower: string = text.toLowerCase();
    if (this.shiftLock) {
      return lower.toUpperCase();
    }
    if (this.shiftOn || this.wordCapital) {
      return lower.charAt(0).toUpperCase() + lower.slice(1);
    }
    return lower;
  }

  tap(): void {
    if (this.shiftLock) {
      this.shiftLock = false;
      this.shiftOn = false;
      this.wordCapital = false;
      return;
    }
    if (this.shiftOn) {
      this.shiftOn = false;
      this.wordCapital = false;
      return;
    }
    this.shiftOn = true;
    this.wordCapital = true;
  }

  doubleTap(): void {
    this.shiftLock = true;
    this.shiftOn = true;
    this.wordCapital = true;
  }

  // 打字母后复位键面 Shift，锁定大写时保持大写；临时 Shift 的首字母大写留到词结束
  track(englishMode: boolean): void {
    if (!englishMode) {
      return;
    }
    this.shiftOn = this.shiftLock;
  }

  // 当前词结束（上屏 / 清空编码）：临时 Shift 复位，锁定大写不受影响
  endWord(englishMode: boolean): void {
    if (!englishMode) {
      return;
    }
    this.shiftOn = this.shiftLock;
    this.wordCapital = this.shiftLock;
  }
}
