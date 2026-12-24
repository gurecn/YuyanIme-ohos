// 触摸事件的公共取指逻辑：部分机型/回调里 changedTouches 为空，需要回退到 touches。
// 按键会话、删除键连发与工具栏拖拽都要这套兜底，集中一处避免各写一遍
export class TouchUtils {
  // 本次事件涉及的手指：优先 changedTouches，为空时退回全部在按手指
  static list(event: TouchEvent): TouchObject[] {
    if (event.changedTouches.length > 0) {
      return event.changedTouches;
    }
    return event.touches.length > 0 ? event.touches : [];
  }

  // 取本次事件的手指 id 列表，供抬起/取消时逐指结算
  static changedIds(event: TouchEvent): number[] {
    const ids: number[] = [];
    for (const touch of event.changedTouches) {
      ids.push(touch.id);
    }
    return ids;
  }

  // 在 fingers 里找指定 id 的那根手指，找不到返回 undefined
  static find(fingers: TouchObject[], id: number): TouchObject | undefined {
    for (const touch of fingers) {
      if (touch.id === id) {
        return touch;
      }
    }
    return undefined;
  }

  static clamp(value: number, min: number, max: number): number {
    return Math.max(min, Math.min(max, value));
  }
}
