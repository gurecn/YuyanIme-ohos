import { KeyboardCommand } from '../KeyboardTypes';
import {
  ACCENT_COLOR,
  CATEGORY_ACTIVE,
  CATEGORY_BG,
  CATEGORY_TEXT,
  EMOJI_PANEL_BG,
  KEY_BG,
  KEY_COLOR,
  KEY_PRESSED,
  SIDE_KEY_BG,
  SYMBOL_PANEL_BG
} from '../KeyboardTheme';
import { SideIconKey, SideTextKey } from './SideKeys';

// 底部分类标签条：iOS 为满高分段控件，选中段略深、段间竖分隔线（YYIHorizontalScrollView）
@Component
export struct CategoryBar {
  @Prop titles: string[] = [];
  @Prop selected: number = 0;
  onPick: (index: number) => void = () => {
  };

  build() {
    Scroll() {
      Row() {
        ForEach(this.titles, (title: string, index: number) => {
          // iOS 把第一个「常用」分类画成图标（yyi_common_icon）
          if (title === '常用') {
            Row() {
              Image($r('app.media.icon_emojibar_recents'))
                .width(20)
                .height(20)
                .objectFit(ImageFit.Contain)
            }
            .height('100%')
            .padding({ left: 16, right: 16 })
            .justifyContent(FlexAlign.Center)
            .backgroundColor(this.selected === index ? CATEGORY_ACTIVE : CATEGORY_BG)
            .onClick(() => this.onPick(index))
          } else {
            Text(title)
              .fontSize(14)
              .fontColor(CATEGORY_TEXT)
              .height('100%')
              .padding({ left: 16, right: 16 })
              .textAlign(TextAlign.Center)
              .backgroundColor(this.selected === index ? CATEGORY_ACTIVE : CATEGORY_BG)
              .border({
                width: { right: index === this.titles.length - 1 || this.selected === index ? 0 : 0.5 },
                color: '#D5D9E0'
              })
              .onClick(() => this.onPick(index))
          }
        }, (title: string, index: number) => `cat-${index}-${title}`)
      }
      .height('100%')
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .height('100%')
    .padding(2)
    .backgroundColor(CATEGORY_BG)
    .borderRadius(6)
    .scrollable(ScrollDirection.Horizontal)
    .scrollBar(BarState.Off)
  }
}

// 符号面板（对齐 iOS YYISymbolKeyboardView）：
// 中间 4 行流式网格纵向滚动（白底无缝格子）+ 右侧竖排 5 键（删除/上翻/下翻/锁定/返回）+ 底部分类栏
@Component
export struct SymbolPanel {
  @Prop items: string[] = [];
  @Prop titles: string[] = [];
  @Prop category: number = 0;
  @Prop locked: boolean = false;
  onPickCategory: (index: number) => void = () => {
  };
  onTap: (item: string) => void = () => {
  };
  onToggleLock: () => void = () => {
  };
  onDeleteTouch: (event: TouchEvent) => void = () => {
  };
  onDispatch: (command: string) => void = () => {
  };

  private scroller: Scroller = new Scroller();
  @State pressedIndex: number = -1;
  @State gridHeight: number = 0;

  build() {
    Row({ space: 4 }) {
      Column({ space: 4 }) {
        Scroll(this.scroller) {
          Flex({ wrap: FlexWrap.Wrap }) {
            ForEach(this.items, (item: string, index: number) => {
              Text(item)
                .fontSize(20)
                .fontColor(KEY_COLOR)
                .maxLines(1)
                .width(this.cellWidth(item))
                .height(this.cellHeight())
                .textAlign(TextAlign.Center)
                .backgroundColor(this.pressedIndex === index ? KEY_PRESSED : KEY_BG)
                .onTouch((event: TouchEvent) => this.trackPress(index, event))
                .onClick(() => {
                  this.pressedIndex = -1;
                  this.onTap(item);
                })
            }, (item: string, index: number) => `sym-${this.category}-${index}-${item}`)
          }
          .width('100%')
        }
        .layoutWeight(1)
        .width('100%')
        .scrollBar(BarState.Off)
        .align(Alignment.TopStart)
        .backgroundColor(KEY_BG)
        .borderRadius(6)
        .onAreaChange((oldArea: Area, newArea: Area) => {
          const height: number = Number(newArea.height);
          if (height > 0 && height !== this.gridHeight) {
            this.gridHeight = height;
          }
        })

        Row() {
          CategoryBar({
            titles: this.titles,
            selected: this.category,
            onPick: (index: number) => {
              this.scroller.scrollEdge(Edge.Top);
              this.onPickCategory(index);
            }
          })
        }
        .width('100%')
        .height(42)
        .alignItems(VerticalAlign.Center)
      }
      .layoutWeight(1)
      .height('100%')

      Column({ space: 4 }) {
        SideIconKey({
          icon: $r('app.media.sdk_skb_key_delete_icon'),
          deleteMode: true,
          onTouchKey: (event: TouchEvent) => this.onDeleteTouch(event)
        })
        // 符号网格按屏翻页，在组件内滚动，不经过页面命令分发
        SideIconKey({
          icon: $r('app.media.ic_menu_arrow_up'),
          onTap: () => {
            this.scroller.scrollBy(0, -this.cellHeight() * 4);
          }
        })
        SideIconKey({
          icon: $r('app.media.ic_menu_arrow_down'),
          onTap: () => {
            this.scroller.scrollBy(0, this.cellHeight() * 4);
          }
        })
        this.lockKey()
        SideTextKey({
          label: '返回',
          color: ACCENT_COLOR,
          onTap: () => this.onDispatch(KeyboardCommand.LETTERS)
        })
      }
      .width('19%')
      .height('100%')
    }
    .layoutWeight(1)
    .width('100%')
    .padding({ left: 4, right: 4, top: 4, bottom: 4 })
    .backgroundColor(SYMBOL_PANEL_BG)
  }

  // 符号格宽按文字宽度自适应（iOS 为文字宽 + 26 的流式布局，字号固定 20），保证长符号不被截断
  private cellWidth(text: string): number {
    let units: number = 0;
    for (let i = 0; i < text.length; i++) {
      units += text.charCodeAt(i) > 0xFF ? 1 : 0.55;
    }
    return Math.max(44, Math.round(units * 20 + 26));
  }

  // 符号网格固定 4 行，行高由网格高度均分
  private cellHeight(): number {
    if (this.gridHeight <= 0) {
      return 42;
    }
    return Math.max(30, (this.gridHeight - 2) / 4);
  }

  private trackPress(index: number, event: TouchEvent): void {
    if (event.type === TouchType.Down) {
      this.pressedIndex = index;
    } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
      if (this.pressedIndex === index) {
        this.pressedIndex = -1;
      }
    }
  }

  // 锁定键：锁住后点符号不回到字母键盘（与 iOS 的 yyi_lock / yyi_unlock 一致）
  @Builder
  lockKey() {
    Row() {
      Image(this.locked ? $r('app.media.icon_symbol_lock') : $r('app.media.kb_unlock'))
        .width(20)
        .height(20)
        .objectFit(ImageFit.Contain)
    }
    .layoutWeight(1)
    .width('100%')
    .justifyContent(FlexAlign.Center)
    .alignItems(VerticalAlign.Center)
    .borderRadius(6)
    .backgroundColor(SIDE_KEY_BG)
    .stateStyles({ pressed: { .backgroundColor('#DFE4EA') } })
    .onClick(() => this.onToggleLock())
  }
}

// 表情面板（对齐 iOS YYIEmojiViewController）：
// 4 行 x 8 列纵向滚动网格，删除键悬浮在网格右上角，底部左侧分类标签 + 右侧返回
@Component
export struct EmojiPanel {
  @Prop items: string[] = [];
  @Prop titles: string[] = [];
  @Prop category: number = 0;
  onPickCategory: (index: number) => void = () => {
  };
  onTap: (item: string) => void = () => {
  };
  onDeleteTouch: (event: TouchEvent) => void = () => {
  };
  onDispatch: (command: string) => void = () => {
  };

  private scroller: Scroller = new Scroller();
  @State pressedIndex: number = -1;
  @State gridWidth: number = 0;
  @State gridHeight: number = 0;

  build() {
    Column({ space: 4 }) {
      Stack({ alignContent: Alignment.TopEnd }) {
        Scroll(this.scroller) {
          Flex({ wrap: FlexWrap.Wrap }) {
            ForEach(this.items, (item: string, index: number) => {
              if (item.length === 0) {
                Text('')
                  .width(this.cellWidth())
                  .height(this.cellHeight())
              } else {
                Text(item)
                  .fontSize(26)
                  .maxLines(1)
                  .width(this.cellWidth())
                  .height(this.cellHeight())
                  .textAlign(TextAlign.Center)
                  .backgroundColor(this.pressedIndex === index ? KEY_PRESSED : '#00000000')
                  .onTouch((event: TouchEvent) => this.trackPress(index, event))
                  .onClick(() => {
                    this.pressedIndex = -1;
                    this.onTap(item);
                  })
              }
            }, (item: string, index: number) => `emoji-${this.category}-${index}-${item}`)
          }
          .width('100%')
        }
        .width('100%')
        .height('100%')
        .scrollBar(BarState.Off)
        .align(Alignment.TopStart)
        .backgroundColor(KEY_BG)
        .borderRadius(6)
        .onAreaChange((oldArea: Area, newArea: Area) => {
          const width: number = Number(newArea.width);
          const height: number = Number(newArea.height);
          if (width > 0 && width !== this.gridWidth) {
            this.gridWidth = width;
          }
          if (height > 0 && height !== this.gridHeight) {
            this.gridHeight = height;
          }
        })

        // 删除键悬浮在网格第一行最右格上方，iOS 用白底 + #A9B1C1 20% 遮罩，左侧大圆角
        Row() {
          Image($r('app.media.sdk_skb_key_delete_icon'))
            .width(26)
            .height(19)
            .objectFit(ImageFit.Contain)
        }
        .width(this.cellWidth())
        .height(this.cellHeight())
        .justifyContent(FlexAlign.Center)
        .alignItems(VerticalAlign.Center)
        .backgroundColor('#F2F4F7')
        .borderRadius({ topLeft: 16, bottomLeft: 16 })
        .stateStyles({ pressed: { .backgroundColor('#DDE2E9') } })
        .onTouch((event: TouchEvent) => this.onDeleteTouch(event))
      }
      .layoutWeight(1)
      .width('100%')

      Row() {
        Row() {
          CategoryBar({
            titles: this.titles,
            selected: this.category,
            onPick: (index: number) => {
              this.scroller.scrollEdge(Edge.Top);
              this.onPickCategory(index);
            }
          })
        }
        .layoutWeight(1)
        .height('100%')

        Text('返回')
          .fontSize(14)
          .fontColor(ACCENT_COLOR)
          .width(60)
          .height('100%')
          .textAlign(TextAlign.Center)
          .borderRadius(6)
          .backgroundColor(CATEGORY_BG)
          .stateStyles({ pressed: { .backgroundColor(CATEGORY_ACTIVE) } })
          .onClick(() => this.onDispatch(KeyboardCommand.LETTERS))
      }
      .width('100%')
      .height(42)
      .alignItems(VerticalAlign.Center)
    }
    .layoutWeight(1)
    .width('100%')
    .padding({ left: 4, right: 4, top: 4, bottom: 4 })
    .backgroundColor(EMOJI_PANEL_BG)
  }

  // 表情 4 行 x 8 列铺满网格区域，向下取整避免 8 倍宽度溢出导致换行
  private cellWidth(): number {
    // 首帧还没有 onAreaChange 的数据，先用 352 估算，避免只排得下 7 列
    const width: number = this.gridWidth > 0 ? this.gridWidth : 352;
    return Math.floor(width / 8 * 100) / 100;
  }

  private cellHeight(): number {
    if (this.gridHeight <= 0) {
      return 44;
    }
    return Math.floor(this.gridHeight / 4 * 100) / 100;
  }

  private trackPress(index: number, event: TouchEvent): void {
    if (event.type === TouchType.Down) {
      this.pressedIndex = index;
    } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
      if (this.pressedIndex === index) {
        this.pressedIndex = -1;
      }
    }
  }
}
