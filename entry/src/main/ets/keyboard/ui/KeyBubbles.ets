import {
  BUBBLE_HEIGHT_VP, CHOICE_ITEM_HEIGHT_VP, CHOICE_ITEM_WIDTH_VP, CHOICE_ROW_HEIGHT_VP,
  CHOICE_ROW_PADDING_VP
} from '../PanelMetrics';
import { ACCENT_COLOR, BUBBLE_BG, KEY_COLOR } from '../KeyboardTheme';

// 气泡字号：单字大、多字（如长按候选的 sh / Ch）收紧以适配槽宽
const GLYPH_FONT_SIZE: number = 25;
const LABEL_FONT_SIZE: number = 16;
const CHOICE_FONT_SIZE: number = 18;
const CHAR_BUBBLE_RADIUS: number = 10;
const CHOICE_ITEM_RADIUS: number = 3;
const CHOICE_ROW_RADIUS: number = 4;
const BUBBLE_SHADOW_RADIUS: number = 2;
const BUBBLE_SHADOW_COLOR: string = '#4D000000';
const CHOICE_SELECTED_COLOR: string = '#FFFFFF';
const CHOICE_CELL_TRANSPARENT: string = '#00000000';
const ITEM_MULTI_CHAR: number = 1;

// 单击气泡：与按键同宽并浮在按键上方，避免遮挡手指
// 槽位名不能叫 width，会和 CommonAttribute.width 冲突
@Component
export struct CharBubble {
  @Prop label: string = '';
  @Prop x: number = 0;
  @Prop y: number = 0;
  @Prop bubbleWidth: number = 0;

  build() {
    Text(this.label)
      .fontSize(this.label.length > ITEM_MULTI_CHAR ? LABEL_FONT_SIZE : GLYPH_FONT_SIZE)
      .fontColor(KEY_COLOR)
      .width(this.bubbleWidth)
      .height(BUBBLE_HEIGHT_VP)
      .textAlign(TextAlign.Center)
      .borderRadius(CHAR_BUBBLE_RADIUS)
      .backgroundColor(BUBBLE_BG)
      .shadow({ radius: BUBBLE_SHADOW_RADIUS, color: BUBBLE_SHADOW_COLOR, offsetX: 0, offsetY: 0 })
      .position({ x: this.x, y: this.y })
  }
}

// 长按候选气泡：白底黑字，选中项为蓝色圆角块白字；横向位置由页面按内容区夹取后传入
@Component
export struct ChoiceBubble {
  @Prop chars: string[] = [];
  @Prop index: number = 0;
  @Prop x: number = 0;
  @Prop y: number = 0;

  build() {
    Row() {
      ForEach(this.chars, (item: string, index: number) => {
        Text(item)
          .fontSize(item.length > ITEM_MULTI_CHAR ? CHOICE_FONT_SIZE : GLYPH_FONT_SIZE)
          .fontWeight(this.index === index ? FontWeight.Medium : FontWeight.Normal)
          .fontColor(this.index === index ? CHOICE_SELECTED_COLOR : KEY_COLOR)
          .width(CHOICE_ITEM_WIDTH_VP)
          .height(CHOICE_ITEM_HEIGHT_VP)
          .textAlign(TextAlign.Center)
          .borderRadius(CHOICE_ITEM_RADIUS)
          .backgroundColor(this.index === index ? ACCENT_COLOR : CHOICE_CELL_TRANSPARENT)
      }, (item: string, index: number) => `choice-${index}-${item}`)
    }
    .height(CHOICE_ROW_HEIGHT_VP)
    .padding({ left: CHOICE_ROW_PADDING_VP, right: CHOICE_ROW_PADDING_VP })
    .borderRadius(CHOICE_ROW_RADIUS)
    .backgroundColor(BUBBLE_BG)
    .shadow({ radius: BUBBLE_SHADOW_RADIUS, color: BUBBLE_SHADOW_COLOR, offsetX: 0, offsetY: 0 })
    .position({ x: this.x, y: this.y })
  }
}
