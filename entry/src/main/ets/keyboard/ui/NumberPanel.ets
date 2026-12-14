import { NUM_PUNCTUATIONS, NUM_ROWS } from '../KeyMaps';
import { KeyboardCommand } from '../KeyboardTypes';
import {FUNCTION_BG, FUNCTION_PRESSED, KEY_BG, KEY_COLOR, KEY_PRESSED, KEY_SEPARATOR, TOOL_PANEL_BG} from '../KeyboardTheme';
import { SideIconKey, SideTextKey } from './SideKeys';

// 数字键盘：
// 左列可滚动标点 + 中间九宫格 + 右列功能键 + 底部「符号 / 0 / 空格」
@Component
export struct NumberPanel {
  onDeleteTouch: (event: TouchEvent) => void = () => {
  };
  onDispatch: (command: string) => void = () => {
  };

  build() {
    Row({ space: 6 }) {
      Column() {
        List() {
          ForEach(NUM_PUNCTUATIONS, (item: string) => {
            ListItem() {
              Text(item)
                .fontSize(18)
                .fontColor(KEY_COLOR)
                .width('100%')
                .height(36)
                .textAlign(TextAlign.Center)
                .backgroundColor('#00000000')
                .stateStyles({ pressed: { .backgroundColor(FUNCTION_PRESSED) } })
                .onClick(() => this.onDispatch(KeyboardCommand.raw(item)))
            }
          }, (item: string) => `num-punct-${item}`)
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
        // 与九宫格一致：外层 Row 固定 3 份高度，内层列显式 100% 高度，
        // 数字键据此按行均分，避免百分比高度回落到整列导致按键放大重叠
        Row({ space: 6 }) {
          Column({ space: 5 }) {
            ForEach(NUM_ROWS, (row: string[], rowIndex: number) => {
              Row({ space: 6 }) {
                ForEach(row, (digit: string) => {
                  Column() {
                    Text(digit)
                      .fontSize(22)
                      .fontColor(KEY_COLOR)
                  }
                  .layoutWeight(1)
                  .height('100%')
                  .justifyContent(FlexAlign.Center)
                  .borderRadius(6)
                  .backgroundColor(KEY_BG)
                  .stateStyles({ pressed: { .backgroundColor(KEY_PRESSED) } })
                  .onClick(() => this.onDispatch(KeyboardCommand.raw(digit)))
                }, (digit: string) => `num-${rowIndex}-${digit}`)
              }
              .layoutWeight(1)
              .width('100%')
            }, (row: string[], rowIndex: number) => `num-row-${rowIndex}`)
          }
          .layoutWeight(1)
          .height('100%')
        }
        .layoutWeight(3)
        .width('100%')

        Row({ space: 6 }) {
          this.numberBottomKey('符号', FUNCTION_BG, KeyboardCommand.SYMBOLS)
          this.numberBottomKey('0', KEY_BG, KeyboardCommand.raw('0'))
          this.numberSpaceKey()
        }
        .layoutWeight(1)
        .width('100%')
      }
      .layoutWeight(1)
      .height('100%')

      Column({ space: 5 }) {
        SideIconKey({
          icon: $r('app.media.sdk_skb_key_delete_icon'),
          bgColor: KEY_BG,
          deleteMode: true,
          onTouchKey: (event: TouchEvent) => this.onDeleteTouch(event)
        })
        SideTextKey({
          label: '@',
          bgColor: KEY_BG,
          color: KEY_COLOR,
          onTap: () => this.onDispatch(KeyboardCommand.raw('@'))
        })
        SideTextKey({
          label: '返回',
          bgColor: KEY_BG,
          color: KEY_COLOR,
          onTap: () => this.onDispatch(KeyboardCommand.LETTERS)
        })
        this.sideEnterKey()
      }
      .width('16%')
      .height('100%')
    }
    .layoutWeight(1)
    .width('100%')
    .padding({ left: 4, right: 4, top: 6, bottom: 6 })
    .backgroundColor(TOOL_PANEL_BG)
  }

  // 数字键盘底部行键：符号 / 0
  @Builder
  numberBottomKey(label: string, background: ResourceColor, command: string) {
    Text(label)
      .fontSize(label.length > 1 ? 15 : 20)
      .fontColor(KEY_COLOR)
      .layoutWeight(1)
      .height('100%')
      .textAlign(TextAlign.Center)
      .borderRadius(6)
      .backgroundColor(background)
      .stateStyles({ pressed: { .backgroundColor(FUNCTION_PRESSED) } })
      .onClick(() => this.onDispatch(command))
  }

  @Builder
  numberSpaceKey() {
    Row() {
      Image($r('app.media.sdk_skb_key_space_icon'))
        .width(26)
        .height(16)
        .objectFit(ImageFit.Contain)
        .fillColor(KEY_COLOR)
    }
    .layoutWeight(1)
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .alignItems(VerticalAlign.Center)
    .borderRadius(6)
    .backgroundColor(KEY_BG)
    .stateStyles({ pressed: { .backgroundColor(KEY_PRESSED) } })
    .onClick(() => this.onDispatch(KeyboardCommand.SPACE))
  }

  // 数字键盘右下角的发送键，高度由右列均分
  @Builder
  sideEnterKey() {
    Stack({ alignContent: Alignment.Center }) {
      Image($r('app.media.sdk_skb_key_enter_icon'))
        .width(26)
        .height(19)
        .objectFit(ImageFit.Contain)
        .fillColor(Color.White)
    }
    .layoutWeight(1)
    .width('100%')
    .borderRadius(6)
    .linearGradient({ angle: 180, colors: [['#2891FF', 0.0], ['#2869FF', 1.0]] })
    .stateStyles({ pressed: { .opacity(0.85) } })
    .onClick(() => this.onDispatch(KeyboardCommand.RETURN))
  }
}
