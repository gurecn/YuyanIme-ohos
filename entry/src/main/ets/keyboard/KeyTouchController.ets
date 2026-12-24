import { Settings } from '../core/Settings';
import {
  BUBBLE_RAISE_VP, BUBBLE_SIDE_MARGIN_VP, BUBBLE_TOP_MIN_VP, CHAR_BUBBLE_EXTRA_WIDTH_VP,
  CHAR_BUBBLE_MIN_WIDTH_VP, CHOICE_ITEM_WIDTH_VP, CHOICE_ROW_PADDING_VP, KEY_FALLBACK_WIDTH_VP,
  KEY_MOVE_SLOP_VP
} from './PanelMetrics';
import { KeyboardCommand } from './KeyboardTypes';
import { SpaceCursorGesture } from './SpaceCursorGesture';
import { TouchUtils } from './TouchUtils';

// 按下后拿不到按键区域时的兜底按键框（以触点为中心估算）
const FALLBACK_KEY_OFFSET_X: number = 24;
const FALLBACK_KEY_OFFSET_Y: number = 40;

// 单根手指的一次按键会话：多指同时按下时各自记录状态，互不覆盖
class PressSession {
  fingerId: number = -1;
  keyId: string = '';
  label: string = '';
  command: string = '';
  choices: string[] = [];
  initial: number = 0;
  startX: number = 0;
  startY: number = 0;
  keyX: number = 0;
  keyY: number = 0;
  keyW: number = KEY_FALLBACK_WIDTH_VP;
  bubbleVisible: boolean = false;
  moved: boolean = false;
  long: boolean = false;
  choiceChars: string[] = [];
  choiceIndex: number = 0;
  timer: number = -1;
  cursor: SpaceCursorGesture | null = null;
}

export class KeyTouchHost {
  // 抬手后提交的按键命令（普通按键与长按选中的字符）
  onCommand: (command: string) => void = () => {
  };
  // 按下时的按键反馈，页面按命令映射音效
  onFeedback: (command: string) => void = () => {
  };
  // 空格滑动移光标的单步移动
  onMoveCursor: (dir: number) => void = () => {
  };
  // 任何按键按下都要收起单手悬浮按钮
  onCollapseControls: () => void = () => {
  };
  // 按下态/气泡变化后通知页面把镜像字段刷到 @State
  onPreviewChanged: () => void = () => {
  };
}

// 键面触摸状态机：多指按键会话、长按候选滑动、按键气泡与空格移光标手势。
// 面板只把 onTouch 转进来，命令与镜像状态由本类算好后回调页面；
// 几何（内容区左边距 / 面板顶部 / 内容区宽度）由页面在布局变化时推进来
export class KeyTouchController {
  // 页面在 aboutToAppear 里填好这些闭包（需要引用 struct 自身状态）
  host: KeyTouchHost;
  private fingers: Map<number, PressSession> = new Map<number, PressSession>();
  private contentLeft: number = 0;
  private panelTop: number = 0;
  private contentWidth: number = 0;
  private keyBubbleOn: boolean = false;

  // ---- 供页面镜像到 @State 的渲染状态 ----
  pressedKeys: string[] = [];
  bubbleVisible: boolean = false;
  bubbleLabel: string = '';
  bubbleX: number = 0;
  bubbleY: number = 0;
  bubbleWidth: number = CHAR_BUBBLE_MIN_WIDTH_VP;
  choiceVisible: boolean = false;
  choiceChars: string[] = [];
  choiceIndex: number = 0;

  constructor(host: KeyTouchHost) {
    this.host = host;
  }

  updateGeometry(contentLeft: number, panelTop: number, contentWidth: number): void {
    this.contentLeft = contentLeft;
    this.panelTop = panelTop;
    this.contentWidth = contentWidth;
  }

  setKeyBubble(enabled: boolean): void {
    this.keyBubbleOn = enabled;
  }

  handleKeyTouch(keyId: string, label: string, choices: string[], initial: number,
    event: TouchEvent, command: string): void {
    if (event.type === TouchType.Down) {
      this.onKeyDown(keyId, label, choices, initial, event, command);
    } else if (event.type === TouchType.Move) {
      this.onKeyMove(event);
    } else if (event.type === TouchType.Up) {
      this.onKeyUp(keyId, event);
    } else if (event.type === TouchType.Cancel) {
      this.onKeyCancel(keyId, event);
    }
  }

  // 切面板、新输入会话与页面销毁时调用：不提交任何按键
  reset(): void {
    this.fingers.forEach((press: PressSession) => {
      this.endPressTimer(press);
      if (press.cursor !== null) {
        press.cursor.cancel();
      }
    });
    this.fingers.clear();
    this.syncPressedUi();
  }

  private onKeyDown(keyId: string, label: string, choices: string[], initial: number,
    event: TouchEvent, command: string): void {
    const touches: TouchObject[] = TouchUtils.list(event);
    if (touches.length === 0) {
      return;
    }
    const fresh: TouchObject[] = [];
    for (const touch of touches) {
      if (event.changedTouches.length > 0 || !this.fingers.has(touch.id)) {
        fresh.push(touch);
      }
    }
    if (fresh.length === 0) {
      return;
    }
    this.host.onCollapseControls();
    this.host.onFeedback(command);
    const area: Area = event.target.area;
    for (const touch of fresh) {
      this.startPress(touch, area, keyId, label, choices, initial, command);
    }
    this.syncPressedUi();
  }

  private startPress(touch: TouchObject, area: Area, keyId: string, label: string, choices: string[],
    initial: number, command: string): void {
    const existing: PressSession | undefined = this.fingers.get(touch.id);
    if (existing !== undefined) {
      this.endPressTimer(existing);
      if (existing.cursor !== null) {
        existing.cursor.cancel();
      }
      this.fingers.delete(touch.id);
    }
    const press: PressSession = new PressSession();
    press.fingerId = touch.id;
    press.keyId = keyId;
    press.label = label;
    press.command = command;
    press.choices = choices.slice();
    press.initial = initial;
    press.startX = touch.windowX;
    press.startY = touch.windowY;
    const keyW: number = Number(area.width);
    if (keyW > 0) {
      press.keyX = Number(area.globalPosition.x) - this.contentLeft;
      press.keyY = Number(area.globalPosition.y) - this.panelTop;
      press.keyW = keyW;
    } else {
      press.keyX = touch.windowX - this.contentLeft - FALLBACK_KEY_OFFSET_X;
      press.keyY = touch.windowY - this.panelTop - FALLBACK_KEY_OFFSET_Y;
      press.keyW = KEY_FALLBACK_WIDTH_VP;
    }
    press.bubbleVisible = label.length > 0 && this.keyBubbleOn;
    if (press.choices.length > 0) {
      press.timer = setTimeout(() => this.startChoice(touch.id), Settings.getLongPressTimeout());
    }
    if (keyId === 'space') {
      press.cursor = this.openSpaceCursor();
      press.cursor.begin(touch.windowX - this.contentLeft, touch.windowY - this.panelTop);
    }
    this.fingers.set(touch.id, press);
  }

  private openSpaceCursor(): SpaceCursorGesture {
    const cursor: SpaceCursorGesture = new SpaceCursorGesture((dir: number) => {
      this.host.onMoveCursor(dir);
    });
    cursor.configure(Settings.getSpaceSwipeMoveCursor(), Settings.getSwipeMoveCursorSpeed());
    return cursor;
  }

  private endPressTimer(press: PressSession): void {
    if (press.timer >= 0) {
      clearTimeout(press.timer);
      press.timer = -1;
    }
  }

  // 空格滑动进入移光标态：本指不再当作普通按键，气泡与长按候选一起取消
  private onSpaceSwipeEngage(press: PressSession): void {
    this.endPressTimer(press);
    press.long = false;
    press.moved = true;
    press.bubbleVisible = false;
    press.choiceChars = [];
    this.syncPressedUi();
  }

  private startChoice(fingerId: number): void {
    const press: PressSession | undefined = this.fingers.get(fingerId);
    if (press === undefined) {
      return;
    }
    press.timer = -1;
    if (press.moved || press.choices.length === 0) {
      return;
    }
    press.long = true;
    press.choiceChars = press.choices;
    press.choiceIndex = press.initial;
    this.syncPressedUi();
  }

  private onKeyMove(event: TouchEvent): void {
    const touches: TouchObject[] = TouchUtils.list(event);
    for (const touch of touches) {
      const press: PressSession | undefined = this.fingers.get(touch.id);
      if (press === undefined) {
        continue;
      }
      if (press.cursor !== null && press.cursor.isEnabled()) {
        const handled: boolean = press.cursor.move(touch.windowX - this.contentLeft,
          touch.windowY - this.panelTop, this.contentWidth, () => this.onSpaceSwipeEngage(press));
        if (handled) {
          continue;
        }
      }
      if (press.long && press.choiceChars.length > 0) {
        const index: number = Math.floor((touch.windowX - this.contentLeft - this.choiceOriginX(press))
          / CHOICE_ITEM_WIDTH_VP);
        const next: number = TouchUtils.clamp(index, 0, press.choiceChars.length - 1);
        if (next !== press.choiceIndex) {
          press.choiceIndex = next;
          this.syncPressedUi();
        }
        continue;
      }
      if (!press.moved && (Math.abs(touch.windowX - press.startX) > KEY_MOVE_SLOP_VP ||
        Math.abs(touch.windowY - press.startY) > KEY_MOVE_SLOP_VP)) {
        press.moved = true;
        press.bubbleVisible = false;
        this.syncPressedUi();
      }
    }
  }

  private choiceRowWidth(press: PressSession): number {
    return press.choiceChars.length * CHOICE_ITEM_WIDTH_VP + CHOICE_ROW_PADDING_VP * 2;
  }

  // 候选行居中于按键，再夹进内容区，避免贴边被裁
  private choiceOriginX(press: PressSession): number {
    const width: number = this.choiceRowWidth(press);
    return TouchUtils.clamp(press.keyX + (press.keyW - width) / 2, BUBBLE_SIDE_MARGIN_VP,
      Math.max(BUBBLE_SIDE_MARGIN_VP, this.contentWidth - width - BUBBLE_SIDE_MARGIN_VP));
  }

  // 缺少 changedTouches 时按键 id 兜底取出该键上的所有手指，避免残留会话
  private releaseIds(event: TouchEvent, keyId: string): number[] {
    const ids: number[] = TouchUtils.changedIds(event);
    if (ids.length > 0) {
      return ids;
    }
    this.fingers.forEach((press: PressSession, id: number) => {
      if (press.keyId === keyId) {
        ids.push(id);
      }
    });
    return ids;
  }

  private onKeyUp(keyId: string, event: TouchEvent): void {
    const ids: number[] = this.releaseIds(event, keyId);
    for (const id of ids) {
      const press: PressSession | undefined = this.fingers.get(id);
      if (press === undefined) {
        continue;
      }
      this.fingers.delete(id);
      this.finishPress(press, true);
    }
    this.syncPressedUi();
  }

  private finishPress(press: PressSession, commit: boolean): void {
    this.endPressTimer(press);
    const swiped: boolean = press.cursor !== null ? press.cursor.end() : false;
    const wasLong: boolean = press.long;
    const choice: string = wasLong && press.choiceChars.length > 0 ?
      press.choiceChars[press.choiceIndex] : '';
    if (!commit || swiped) {
      return;
    }
    if (wasLong) {
      if (choice.length > 0) {
        this.host.onCommand(KeyboardCommand.raw(choice));
      }
    } else if (!press.moved && press.command.length > 0) {
      this.host.onCommand(press.command);
    }
  }

  private onKeyCancel(keyId: string, event: TouchEvent): void {
    const ids: number[] = this.releaseIds(event, keyId);
    for (const id of ids) {
      const press: PressSession | undefined = this.fingers.get(id);
      if (press === undefined) {
        continue;
      }
      this.fingers.delete(id);
      this.finishPress(press, false);
    }
    this.syncPressedUi();
  }

  // 多指同时在按时只画最后一个气泡：长按候选优先于单击气泡。
  // 镜像字段算完后通知页面刷 @State
  private syncPressedUi(): void {
    this.updatePressedUi();
    this.host.onPreviewChanged();
  }

  private updatePressedUi(): void {
    const keys: string[] = [];
    let choiceOwner: PressSession | null = null;
    let tapOwner: PressSession | null = null;
    this.fingers.forEach((press: PressSession) => {
      if (keys.indexOf(press.keyId) < 0) {
        keys.push(press.keyId);
      }
      if (press.long && press.choiceChars.length > 0) {
        choiceOwner = press;
      } else if (press.bubbleVisible && press.label.length > 0) {
        tapOwner = press;
      }
    });
    this.pressedKeys = keys;
    if (choiceOwner !== null) {
      const owner: PressSession = choiceOwner;
      this.bubbleVisible = false;
      this.choiceChars = owner.choiceChars.slice();
      this.choiceIndex = owner.choiceIndex;
      this.choiceVisible = true;
      this.bubbleX = this.choiceOriginX(owner);
      this.bubbleY = Math.max(BUBBLE_TOP_MIN_VP, owner.keyY - BUBBLE_RAISE_VP);
      return;
    }
    if (tapOwner !== null) {
      const owner: PressSession = tapOwner;
      const width: number = Math.max(owner.keyW + CHAR_BUBBLE_EXTRA_WIDTH_VP, CHAR_BUBBLE_MIN_WIDTH_VP);
      this.choiceVisible = false;
      this.choiceChars = [];
      this.choiceIndex = 0;
      this.bubbleLabel = owner.label;
      this.bubbleWidth = width;
      this.bubbleX = TouchUtils.clamp(owner.keyX + (owner.keyW - width) / 2, BUBBLE_SIDE_MARGIN_VP,
        this.contentWidth - width - BUBBLE_SIDE_MARGIN_VP);
      this.bubbleY = Math.max(BUBBLE_TOP_MIN_VP, owner.keyY - BUBBLE_RAISE_VP);
      this.bubbleVisible = true;
      return;
    }
    this.bubbleVisible = false;
    this.choiceVisible = false;
    this.choiceChars = [];
    this.choiceIndex = 0;
  }
}
