import { QWERTY_CHOICES, QWERTY_KEYS, QWERTY_ROW_BOTTOM, QWERTY_ROW_MIDDLE, QWERTY_ROW_TOP } from '../KeyMaps';
import { KeyChoices, KeyboardCommand } from '../KeyboardTypes';
import {
  ACCENT_COLOR, FUNCTION_BG, FUNCTION_PRESSED, KEY_BG, KEY_COLOR, KEY_PRESSED, LANG_DIM_COLOR, SUB_COLOR
} from '../KeyboardTheme';

// 全键盘：键面随 Shift/Caps 大小写，字母键的按下气泡与长按候选由页面处理。
// 双拼时页面把 mnemonics 按 QWERTY_KEYS 顺序传进来，键底标出当前方案的韵母
@Component
export struct QwertyPanel {
  @Prop englishMode: boolean = false;
  @Prop shiftOn: boolean = false;
  @Prop shiftLock: boolean = false;
  // 英文拼写模式：true 组词补全（带 A 图标 3/4/5），false 直输（图标 0/1/2）
  @Prop spellMode: boolean = false;
  @Prop longPressTimeout: number = 400;
  @Prop pressedKeys: string[] = [];
  @Prop mnemonics: string[] = [];
  @State shiftPressed: boolean = false;
  @State shiftMenuVisible: boolean = false;
  private shiftFingers: Set<number> = new Set<number>();
  onKeyTouch: (keyId: string, label: string, choices: string[], initial: number,
    event: TouchEvent, command: string) => void = () => {
  };
  onDeleteTouch: (event: TouchEvent) => void = () => {
  };
  onShiftTap: () => void = () => {
  };
  onShiftDoubleTap: () => void = () => {
  };
  onShiftLongPress: () => void = () => {
  };
  onDispatch: (command: string) => void = () => {
  };

  build() {
    Column({ space: 5 }) {
      Row() {
        ForEach(QWERTY_ROW_TOP, (key: string) => {
          this.keyCap(key)
        }, (key: string) => key)
      }
      .layoutWeight(1)
      .width('100%')

      Row() {
        ForEach(QWERTY_ROW_MIDDLE, (key: string) => {
          this.keyCap(key)
        }, (key: string) => key)
      }
      .layoutWeight(1)
      .width('96%')

      Row() {
        if (this.englishMode) {
          this.shiftKey(1.3)
        } else {
          this.weightKey('分词', 1.3, FUNCTION_BG, KeyboardCommand.APOSTROPHE)
        }
        ForEach(QWERTY_ROW_BOTTOM, (key: string) => {
          this.keyCap(key)
        }, (key: string) => key)
        this.deleteKey(1.3)
      }
      .layoutWeight(1)
      .width('100%')

      Row() {
        this.weightKey('123', 1.3, FUNCTION_BG, KeyboardCommand.NUMBER)
        this.weightKey('符', 1.3, FUNCTION_BG, KeyboardCommand.SYMBOLS)
        this.weightKey('，', 1.0, KEY_BG, KeyboardCommand.COMMA)
        this.spaceKey(2.3)
        this.weightKey('。', 1.0, KEY_BG, KeyboardCommand.PERIOD)
        this.langToggleKey(1.3, 2)
        this.enterKey(1.8)
      }
      .layoutWeight(1)
      .width('100%')
    }
    .layoutWeight(1)
    .width('100%')
    .padding({ left: 4, right: 4, top: 5, bottom: 5 })
  }

  // 键面字母：中文恒大写；英文按 Shift/Caps 显示大小写
  private keyLabel(key: string): string {
    if (!this.englishMode) {
      return key.toUpperCase();
    }
    const caps: boolean = this.englishMode && (this.shiftOn || this.shiftLock);
    return caps ? key.toUpperCase() : key;
  }

  private keyChoices(key: string): KeyChoices {
    const choices: KeyChoices | undefined = QWERTY_CHOICES.get(key);
    if (choices === undefined) {
      return { chars: [], initial: 0, sub: '' };
    }
    return choices;
  }

  // 韵母提示按 QWERTY_KEYS 顺序对齐；非双拼布局 mnemonics 为空
  private mnemonic(key: string): string {
    const index: number = QWERTY_KEYS.indexOf(key);
    return index >= 0 && index < this.mnemonics.length ? this.mnemonics[index] : '';
  }

  // 副符号（数字/符号）在上、字母在下，双拼韵母在最下，整体居中
  @Builder
  keyCap(key: string) {
    Column() {
      Text(this.keyChoices(key).sub)
        .fontSize(9)
        .fontColor(SUB_COLOR)
        .height(12)
      Text(this.keyLabel(key))
        .fontSize(19)
        .fontColor(KEY_COLOR)
      Text(this.mnemonic(key))
        .fontSize(9)
        .fontColor(SUB_COLOR)
        .height(12)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .layoutWeight(1)
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .borderRadius(6)
    .backgroundColor(this.pressedKeys.indexOf(`q-${key}`) >= 0 ? KEY_PRESSED : KEY_BG)
    .margin({ left: 2, right: 2 })
    .onTouch((event: TouchEvent) => this.onKeyTouch(`q-${key}`, this.keyLabel(key),
      this.keyChoices(key).chars, this.keyChoices(key).initial, event, KeyboardCommand.char(key)))
  }

  @Builder
  weightKey(label: string, weight: number, background: ResourceColor, command: string) {
    Text(label)
      .fontSize(label.length > 1 ? 14 : 18)
      .fontColor(KEY_COLOR)
      .layoutWeight(weight)
      .height('100%')
      .textAlign(TextAlign.Center)
      .borderRadius(6)
      .backgroundColor(background)
      .margin({ left: 2, right: 2 })
      .stateStyles({ pressed: { .backgroundColor(FUNCTION_PRESSED) } })
      .onClick(() => this.onDispatch(command))
  }

  // 中英切换键：「中/英」富文本，当前语言字符大号深色、另一语言小号灰色
  @Builder
  langToggleKey(weight: number, margin: number) {
    Text() {
      Span(this.englishMode ? '中/' : '中')
        .fontSize(this.englishMode ? 12 : 18)
        .fontColor(this.englishMode ? LANG_DIM_COLOR : KEY_COLOR)
      Span(this.englishMode ? '英' : '/英')
        .fontSize(this.englishMode ? 18 : 12)
        .fontColor(this.englishMode ? KEY_COLOR : LANG_DIM_COLOR)
    }
    .layoutWeight(weight)
    .height('100%')
    .textAlign(TextAlign.Center)
    .borderRadius(6)
    .backgroundColor(FUNCTION_BG)
    .margin({ left: margin, right: margin })
    .stateStyles({ pressed: { .backgroundColor(FUNCTION_PRESSED) } })
    .onClick(() => this.onDispatch(KeyboardCommand.ENGLISH))
  }

  // 空格键：用空格图标 + 顶部数字 0；长按可输入 0
  @Builder
  spaceKey(weight: number) {
    Column() {
      Text('0')
        .fontSize(9)
        .fontColor(SUB_COLOR)
        .height(12)
      Image($r('app.media.sdk_skb_key_space_icon'))
        .width(26)
        .height(16)
        .objectFit(ImageFit.Contain)
        .fillColor(KEY_COLOR)
    }
    .layoutWeight(weight)
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .borderRadius(6)
    .backgroundColor(this.pressedKeys.indexOf('space') >= 0 ? KEY_PRESSED : KEY_BG)
    .margin({ left: 2, right: 2 })
    .onTouch((event: TouchEvent) => this.onKeyTouch('space', '', ['0'], 0, event,
      KeyboardCommand.SPACE))
  }

  // 回车键：发送键为蓝色渐变 + 白色回车图标
  @Builder
  enterKey(weight: number) {
    Stack({ alignContent: Alignment.Center }) {
      Image($r('app.media.sdk_skb_key_enter_icon'))
        .width(26)
        .height(19)
        .objectFit(ImageFit.Contain)
        .fillColor(Color.White)
    }
    .layoutWeight(weight)
    .height('100%')
    .borderRadius(6)
    .linearGradient({ angle: 180, colors: [['#2891FF', 0.0], ['#2869FF', 1.0]] })
    .margin({ left: 2, right: 2 })
    .stateStyles({ pressed: { .opacity(0.85) } })
    .onClick(() => this.onDispatch(KeyboardCommand.RETURN))
  }

  @Builder
  deleteKey(weight: number) {
    Row() {
      Image($r('app.media.sdk_skb_key_delete_icon'))
        .width(26)
        .height(19)
        .objectFit(ImageFit.Contain)
        .fillColor(KEY_COLOR)
    }
    .layoutWeight(weight)
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .alignItems(VerticalAlign.Center)
    .borderRadius(6)
    .backgroundColor(FUNCTION_BG)
    .margin({ left: 2, right: 2 })
    .stateStyles({ pressed: { .backgroundColor(FUNCTION_PRESSED) } })
    .onTouch((event: TouchEvent) => this.onDeleteTouch(event))
  }

  // 英文 Shift：单击临时大写，双击锁定，长按弹出单项菜单切换拼写/直输模式。
  @Builder
  shiftKey(weight: number) {
    Stack({ alignContent: Alignment.Center }) {
      Image(this.shiftIcon())
        .width(40)
        .height(40)
        .objectFit(ImageFit.Contain)
        .fillColor(KEY_COLOR)
    }
    .layoutWeight(weight)
    .height('100%')
    .borderRadius(6)
    .backgroundColor(this.shiftPressed ? KEY_PRESSED : KEY_BG)
    .margin({ left: 2, right: 2 })
    .gesture(
      GestureGroup(GestureMode.Exclusive,
        LongPressGesture({ repeat: false, duration: this.longPressTimeout })
          .onAction(() => {
            this.shiftMenuVisible = true;
          })
          .onActionEnd(() => {
            this.shiftMenuVisible = false;
            this.onShiftLongPress();
          })
          .onActionCancel(() => {
            this.shiftMenuVisible = false;
          }),
        TapGesture({ count: 2 }).onAction(() => this.onShiftDoubleTap()),
        TapGesture({ count: 1 }).onAction(() => this.onShiftTap())
      )
    )
    .bindPopup(this.shiftMenuVisible, {
      builder: this.shiftMenuBuilder,
      placement: Placement.Top,
      enableArrow: false,
      autoCancel: false,
      mask: false,
      popupColor: Color.Transparent,
      radius: 0,
      onStateChange: (event) => {
        if (!event.isVisible) {
          this.shiftMenuVisible = false;
        }
      }
    })
    .onTouch((event: TouchEvent) => this.onShiftTouch(event))
  }

  private shiftIcon(): Resource {
    if (this.spellMode) {
      if (this.shiftLock) {
        return $r('app.media.shift_lock_5_icon');
      }
      return this.shiftOn ? $r('app.media.shift_on_4_icon') : $r('app.media.shift_off_3_icon');
    }
    if (this.shiftLock) {
      return $r('app.media.shift_lock_2_icon');
    }
    return this.shiftOn ? $r('app.media.shift_on_1_icon') : $r('app.media.shift_off_0_icon');
  }

  // 长按菜单项：显示可切换到的另一种模式（与 Android 一致）
  @Builder
  shiftMenuBuilder() {
    Text(this.spellMode ? '直输模式' : '拼写模式')
      .fontSize(16)
      .fontColor(KEY_COLOR)
      .textAlign(TextAlign.Center)
      .height(44)
      .padding({ left: 14, right: 14 })
      .backgroundColor(ACCENT_COLOR)
      .borderRadius(6)
  }

  private onShiftTouch(event: TouchEvent): void {
    if (event.changedTouches.length > 0) {
      for (const touch of event.changedTouches) {
        if (event.type === TouchType.Down) {
          this.shiftFingers.add(touch.id);
        } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
          this.shiftFingers.delete(touch.id);
        }
      }
      this.shiftPressed = this.shiftFingers.size > 0;
      return;
    }
    if (event.type === TouchType.Down) {
      this.shiftPressed = true;
    } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
      this.shiftFingers.clear();
      this.shiftPressed = false;
    }
  }
}
