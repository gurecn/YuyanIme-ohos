// 英文大小写状态机：临时 Shift 与双击锁定。
// 页面把 shiftOn/shiftLock 镜像到 @State，键面与 Shift 键靠镜像刷新
export class EnglishShift {
  shiftOn: boolean = false;
  shiftLock: boolean = false;

  // 英文开关或新会话：复位大小写
  reset(): void {
    this.shiftLock = false;
    this.shiftOn = false;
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

  // 打字母后复位 Shift，锁定大写时保持大写
  track(englishMode: boolean): void {
    if (!englishMode) {
      return;
    }
    this.shiftOn = this.shiftLock;
  }
}
