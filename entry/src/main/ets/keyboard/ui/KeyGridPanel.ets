import { GridKey, T9_PUNCTUATIONS } from '../KeyMaps';
import { KeyboardCommand } from '../KeyboardTypes';
import {FUNCTION_BG, FUNCTION_PRESSED, KEY_BG, KEY_COLOR, KEY_PRESSED, KEY_SEPARATOR, LANG_DIM_COLOR,SUB_COLOR} from '../KeyboardTheme';

// 笔画 / 乱序17 共用的九宫格键面：左列编码中给拼音、空闲时给标点，
// 中间是按 columns 切行的主键区，右侧可选功能列，底部符号/空格/中英/回车
@Component
export struct KeyGridPanel {
  @Prop keys: GridKey[] = [];
  @Prop sideKeys: GridKey[] = [];
  @Prop columns: number = 3;
  // 主键字号：笔画的形似笔画要大一些，乱序17 三字母键要收一些
  @Prop labelSize: number = 20;
  @Prop showNumberKey: boolean = false;
  @Prop showLeftPrefix: boolean = true;
  @Prop pinyinList: string[] = [];
  @Prop pinyinCode: string = '';
  @Prop englishMode: boolean = false;
  @Prop pressedKeys: string[] = [];
  // 主键区里的删除键没有按下态来源（不走气泡通道），自己记一份
  @State gridDeletePressed: boolean = false;
  private gridDeleteFingers: Set<number> = new Set<number>();
  onKeyTouch: (keyId: string, label: string, choices: string[], initial: number,
    event: TouchEvent, command: string) => void = () => {
  };
  onDeleteTouch: (event: TouchEvent) => void = () => {
  };
  onDispatch: (command: string) => void = () => {
  };

  private rows(): GridKey[][] {
    const size: number = this.columns > 0 ? this.columns : 1;
    const rows: GridKey[][] = [];
    for (let start = 0; start < this.keys.length; start += size) {
      rows.push(this.keys.slice(start, start + size));
    }
    return rows;
  }

  build() {
    Row({ space: 6 }) {
      if (this.showLeftPrefix) {
        Column() {
          List() {
            if (this.pinyinCode.length > 0) {
              ForEach(this.pinyinList, (item: string, index: number) => {
                ListItem() {
                  this.leftCell(item, index)
                }
              }, (item: string, index: number) => `grid-pinyin-${index}-${item}`)
            } else {
              ForEach(T9_PUNCTUATIONS, (item: string, index: number) => {
                ListItem() {
                  this.leftCell(item, index)
                }
              }, (item: string, index: number) => `grid-punct-${index}-${item}`)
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
      }

      Column({ space: 5 }) {
        Row({ space: 6 }) {
          Column({ space: 5 }) {
            ForEach(this.rows(), (row: GridKey[], rowIndex: number) => {
              Row({ space: 5 }) {
                ForEach(row, (key: GridKey, keyIndex: number) => {
                  this.mainKey(key, rowIndex * this.columns + keyIndex)
                }, (key: GridKey, keyIndex: number) => `grid-${rowIndex}-${keyIndex}-${key.label}`)
              }
              .layoutWeight(1)
              .width('100%')
            }, (row: GridKey[], rowIndex: number) => `grid-row-${rowIndex}`)
          }
          .layoutWeight(1)
          .height('100%')

          if (this.sideKeys.length > 0) {
            Column({ space: 5 }) {
              ForEach(this.sideKeys, (key: GridKey, index: number) => {
                this.sideKey(key, index)
              }, (key: GridKey, index: number) => `grid-side-${index}-${key.label}`)
            }
            .width('19%')
            .height('100%')
          }
        }
        .layoutWeight(3)
        .width('100%')

        Row({ space: 6 }) {
          this.bottomKey('符号', 16, FUNCTION_BG, KeyboardCommand.SYMBOLS)
          if (this.showNumberKey) {
            this.bottomKey('123', 16, FUNCTION_BG, KeyboardCommand.NUMBER)
          }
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

  // 键顶小字（笔画序号）与键底小字（乱序17 韵母）都可能为空，占位高度固定以免键面跳动
  @Builder
  mainKey(key: GridKey, index: number) {
    Column() {
      Text(key.top)
        .fontSize(9)
        .fontColor(SUB_COLOR)
        .height(12)
      Text(key.label)
        .fontSize(this.isDelete(key) ? 14 : this.labelSize)
        .fontColor(KEY_COLOR)
      Text(key.bottom)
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
    .backgroundColor(this.deletePressed(key, index) ? KEY_PRESSED : KEY_BG)
    .onTouch((event: TouchEvent) => {
      // 乱序17 把删除并进了主键区，长按连删的触摸走删除通道
      if (this.isDelete(key)) {
        this.onGridDeleteTouch(event);
      } else {
        this.onKeyTouch(`grid-${index}`, key.label, key.choices === undefined ? [] : key.choices, 0,
          event, key.command);
      }
    })
  }

  private onGridDeleteTouch(event: TouchEvent): void {
    if (event.changedTouches.length > 0) {
      for (const touch of event.changedTouches) {
        if (event.type === TouchType.Down) {
          this.gridDeleteFingers.add(touch.id);
        } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
          this.gridDeleteFingers.delete(touch.id);
        }
      }
      this.gridDeletePressed = this.gridDeleteFingers.size > 0;
    } else if (event.type === TouchType.Down) {
      this.gridDeletePressed = true;
    } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
      this.gridDeleteFingers.clear();
      this.gridDeletePressed = false;
    }
    this.onDeleteTouch(event);
  }

  private isDelete(key: GridKey): boolean {
    return key.command === KeyboardCommand.BACKSPACE;
  }

  private deletePressed(key: GridKey, index: number): boolean {
    return this.isDelete(key) ? this.gridDeletePressed : this.pressedKeys.indexOf(`grid-${index}`) >= 0;
  }

  // 删除键是触摸键（长按连删），其余是点击键
  @Builder
  sideKey(key: GridKey, index: number) {
    Row() {
      if (this.isDelete(key)) {
        Image($r('app.media.sdk_skb_key_delete_icon'))
          .width(26)
          .height(19)
          .objectFit(ImageFit.Contain)
          .fillColor(KEY_COLOR)
      } else {
        Text(key.label)
          .fontSize(key.label.length > 1 ? 14 : 18)
          .fontColor(KEY_COLOR)
          .textAlign(TextAlign.Center)
      }
    }
    .layoutWeight(1)
    .width('100%')
    .justifyContent(FlexAlign.Center)
    .alignItems(VerticalAlign.Center)
    .borderRadius(6)
    .backgroundColor(FUNCTION_BG)
    .stateStyles({ pressed: { .backgroundColor(FUNCTION_PRESSED) } })
    .onTouch((event: TouchEvent) => {
      if (this.isDelete(key)) {
        this.onDeleteTouch(event);
      }
    })
    .onClick(() => {
      if (!this.isDelete(key)) {
        this.onDispatch(key.command);
      }
    })
  }

  @Builder
  bottomKey(label: string, weight: number, background: ResourceColor, command: string) {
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
