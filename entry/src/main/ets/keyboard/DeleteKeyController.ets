import { TouchUtils } from './TouchUtils';

// 删除键长按连删：按住 400ms 后每 50ms 删一次，抬起立即停止；
// 多指同时按住删除键时只在第一根落下时计时、最后一根抬起时结束。
// 页面只提供「一次退格」与按键反馈，手指集合与计时器由本类持有
const DELETE_HOLD_MS: number = 400;
const DELETE_REPEAT_MS: number = 50;

export class DeleteKeyHost {
  // 短按与连删都走这里，页面据此派发 KeyboardCommand.BACKSPACE
  onBackspace: () => void = () => {
  };
  // 手指落下时的按键反馈（页面按删除音效播放）
  onPress: () => void = () => {
  };
}

export class DeleteKeyController {
  // 页面在 aboutToAppear 里填好这些闭包（需要引用 struct 自身状态）
  host: DeleteKeyHost;
  private fingers: Set<number> = new Set<number>();
  private holdTimer: number = -1;
  private repeatTimer: number = -1;
  private repeating: boolean = false;

  constructor(host: DeleteKeyHost) {
    this.host = host;
  }

  handleTouch(event: TouchEvent): void {
    if (event.type === TouchType.Down) {
      this.onDown(event);
    } else if (event.type === TouchType.Up) {
      this.onUp(event);
    } else if (event.type === TouchType.Cancel) {
      this.onCancel(event);
    }
  }

  // 切面板、新输入会话与页面销毁时调用：只收计时和手指，不补发退格
  clear(): void {
    this.fingers.clear();
    this.stopRepeat();
  }

  private onDown(event: TouchEvent): void {
    const touches: TouchObject[] = TouchUtils.list(event);
    if (touches.length === 0) {
      return;
    }
    const wasEmpty: boolean = this.fingers.size === 0;
    let added: boolean = false;
    for (const touch of touches) {
      if (this.fingers.has(touch.id)) {
        continue;
      }
      this.fingers.add(touch.id);
      added = true;
    }
    if (!added) {
      return;
    }
    this.host.onPress();
    if (wasEmpty) {
      this.repeating = false;
      if (this.holdTimer >= 0) {
        clearTimeout(this.holdTimer);
      }
      this.holdTimer = setTimeout(() => this.startRepeat(), DELETE_HOLD_MS);
    }
  }

  // 缺少 changedTouches 时把该键上所有手指当作抬起，避免残留会话
  private releasedIds(event: TouchEvent): number[] {
    const ids: number[] = TouchUtils.changedIds(event);
    if (ids.length > 0) {
      return ids;
    }
    this.fingers.forEach((id: number) => {
      ids.push(id);
    });
    return ids;
  }

  private onUp(event: TouchEvent): void {
    const ids: number[] = this.releasedIds(event);
    let released: boolean = false;
    for (const id of ids) {
      if (this.fingers.delete(id)) {
        released = true;
      }
    }
    if (!released || this.fingers.size > 0) {
      return;
    }
    const repeated: boolean = this.repeating;
    this.stopRepeat();
    // 已经连删过就不再补一次，否则短按才等价于退格
    if (!repeated) {
      this.host.onBackspace();
    }
  }

  private onCancel(event: TouchEvent): void {
    const ids: number[] = this.releasedIds(event);
    for (const id of ids) {
      this.fingers.delete(id);
    }
    if (this.fingers.size === 0) {
      this.stopRepeat();
    }
  }

  private startRepeat(): void {
    this.holdTimer = -1;
    if (this.fingers.size === 0) {
      return;
    }
    this.repeating = true;
    this.host.onBackspace();
    if (this.repeatTimer >= 0) {
      clearInterval(this.repeatTimer);
    }
    this.repeatTimer = setInterval(() => {
      if (this.fingers.size > 0) {
        this.host.onBackspace();
      }
    }, DELETE_REPEAT_MS);
  }

  private stopRepeat(): void {
    if (this.holdTimer >= 0) {
      clearTimeout(this.holdTimer);
      this.holdTimer = -1;
    }
    if (this.repeatTimer >= 0) {
      clearInterval(this.repeatTimer);
      this.repeatTimer = -1;
    }
    this.repeating = false;
  }
}
