import {
  T9_CHOICES,
  T9_DIGITS,
  T9_INITIAL,
  T9_LETTERS,
  T9_PUNCTUATIONS,
  T9_ROWS
} from '../KeyMaps';
import { KeyboardCommand } from '../KeyboardTypes';
import {
  FUNCTION_BG, FUNCTION_PRESSED, KEY_BG, KEY_COLOR, KEY_PRESSED, KEY_SEPARATOR, LANG_DIM_COLOR,SUB_COLOR
} from '../KeyboardTheme';

// 九宫格：左列拼音（无编码时显示标点）+ 中间九键 + 右列功能键 + 底部符号/空格/中英/回车
@Component
export struct T9Panel {
  @Prop pinyinList: string[] = [];
  @Prop pinyinCode: string = '';
  @Prop englishMode: boolean = false;
  @Prop pressedKeys: string[] = [];
  onKeyTouch: (keyId: string, label: string, choices: string[], initial: number,
    event: TouchEvent, command: string) => void = () => {
  };
  onDeleteTouch: (event: TouchEvent) => void = () => {
  };
  onDispatch: (command: string) => void = () => {
  };

  build() {
    Row({ space: 6 }) {
      Column() {
        List() {
          if (this.pinyinCode.length > 0) {
            ForEach(this.pinyinList, (item: string, index: number) => {
              ListItem() {
                this.leftCell(item, index)
              }
            }, (item: string, index: number) => `pinyin-${index}-${item}`)
          } else {
            ForEach(T9_PUNCTUATIONS, (item: string, index: number) => {
              ListItem() {
                this.leftCell(item, index)
              }
            }, (item: string, index: number) => `punct-${index}-${item}`)
          }
        }
        .layoutWeight(1)
        .width('100%')
        .scrollBar(BarState.Off)
        .divider({ strokeWidth: 0.5, color: KEY_SEPARATOR })
      }
      .width('16%')
      .height('100%')
      .backgroundColor(FUNCTION_BG)
      .borderRadius(6)

      Column({ space: 5 }) {
        Row({ space: 6 }) {
          Column({ space: 5 }) {
            ForEach(T9_ROWS, (row: number[]) => {
              Row({ space: 6 }) {
                ForEach(row, (index: number) => {
                  this.t9Key(index)
                }, (index: number) => `t9-${index}`)
              }
              .layoutWeight(1)
              .width('100%')
            }, (row: number[], rowIndex: number) => `t9-row-${rowIndex}`)
          }
          .layoutWeight(1)
          .height('100%')

          Column({ space: 5 }) {
            this.t9SideIconKey($r('app.media.sdk_skb_key_delete_icon'))
            this.t9SideKey('重输', KeyboardCommand.RESET)
            this.t9SideKey('123', KeyboardCommand.NUMBER)
          }
          .width('19%')
          .height('100%')
        }
        .layoutWeight(3)
        .width('100%')

        Row({ space: 6 }) {
          this.t9BottomKey('符号', 16, FUNCTION_BG, KeyboardCommand.SYMBOLS)
          this.spaceKey(45)
          this.langToggleKey(16, 0)
          this.enterKey(23)
        }
        .layoutWeight(1)
        .width('100%')
      }
      .layoutWeight(1)
      .height('100%')
    }
    .layoutWeight(1)
    .width('100%')
    .padding({ left: 4, right: 4, top: 6, bottom: 6 })
  }

  private t9Choices(index: number): string[] {
    return T9_CHOICES[index];
  }

  @Builder
  leftCell(item: string, index: number) {
    Text(item)
      .fontSize(15)
      .fontColor(KEY_COLOR)
      .width('100%')
      .height(36)
      .textAlign(TextAlign.Center)
      .onClick(() => this.onDispatch(KeyboardCommand.left(index)))
  }

  @Builder
  t9Key(index: number) {
    Column() {
      if (index === 0) {
        Text('1').fontSize(9).fontColor(SUB_COLOR).height(12)
        Text('分词').fontSize(14).fontColor(KEY_COLOR)
      } else {
        Text(T9_DIGITS[index - 1]).fontSize(9).fontColor(SUB_COLOR).height(12)
        Text(T9_LETTERS[index - 1])
          .fontSize(index >= 6 ? 14 : 16)
          .fontColor(KEY_COLOR)
      }
    }
    .layoutWeight(1)
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .borderRadius(6)
    .backgroundColor(this.pressedKeys.indexOf(`t9-${index}`) >= 0 ? KEY_PRESSED : KEY_BG)
    .onTouch((event: TouchEvent) => this.onKeyTouch(`t9-${index}`,
      index === 0 ? '' : T9_DIGITS[index - 1], this.t9Choices(index), T9_INITIAL[index],
      event, KeyboardCommand.grid(index)))
  }

  @Builder
  t9SideKey(label: string, command: string) {
    Text(label)
      .fontSize(14)
      .fontColor(KEY_COLOR)
      .layoutWeight(1)
      .width('100%')
      .textAlign(TextAlign.Center)
      .borderRadius(6)
      .backgroundColor(FUNCTION_BG)
      .stateStyles({ pressed: { .backgroundColor(FUNCTION_PRESSED) } })
      .onClick(() => this.onDispatch(command))
  }

  @Builder
  t9SideIconKey(icon: Resource) {
    Row() {
      Image(icon)
        .width(26)
        .height(19)
        .objectFit(ImageFit.Contain)
        .fillColor(KEY_COLOR)
    }
    .layoutWeight(1)
    .width('100%')
    .justifyContent(FlexAlign.Center)
    .alignItems(VerticalAlign.Center)
    .borderRadius(6)
    .backgroundColor(FUNCTION_BG)
    .stateStyles({ pressed: { .backgroundColor(FUNCTION_PRESSED) } })
    .onTouch((event: TouchEvent) => this.onDeleteTouch(event))
  }

  @Builder
  t9BottomKey(label: string, weight: number, background: ResourceColor, command: string) {
    Text(label)
      .fontSize(label.length > 1 ? 14 : 18)
      .fontColor(KEY_COLOR)
      .layoutWeight(weight)
      .height('100%')
      .textAlign(TextAlign.Center)
      .borderRadius(6)
      .backgroundColor(background)
      .stateStyles({ pressed: { .backgroundColor(FUNCTION_PRESSED) } })
      .onClick(() => this.onDispatch(command))
  }

  // 空格键：iOS 用空格图标 + 顶部数字 0；长按可输入 0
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
    .onTouch((event: TouchEvent) => this.onKeyTouch('space', '', ['0'], 0, event,
      KeyboardCommand.SPACE))
  }

  // 中英切换键：当前语言字符大号深色、另一语言小号灰色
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
    .stateStyles({ pressed: { .opacity(0.85) } })
    .onClick(() => this.onDispatch(KeyboardCommand.RETURN))
  }
}
