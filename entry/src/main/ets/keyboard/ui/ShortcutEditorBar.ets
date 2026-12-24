import { EDITOR_FIELD_CODE, EDITOR_FIELD_CONTENT } from '../ShortcutEditor';
import { ACCENT_COLOR, EDITOR_BG, FIELD_BG, FIELD_BORDER, KEY_COLOR, SUB_COLOR } from '../KeyboardTheme';
import { EDITOR_STRIP_HEIGHT_VP } from '../PanelMetrics';

const FIELD_FONT_SIZE: number = 14;
const CODE_FIELD_WIDTH_VP: number = 60;
const CARET_WIDTH_VP: number = 2;
const CARET_HEIGHT_VP: number = 18;
// 光标贴边时多留的余量，避免字符被裁
const CARET_MARGIN_VP: number = 12;
const CARET_REVEAL_VP: number = 2;
const FIELD_SIDE_PADDING_VP: number = 8;
const STRIP_SIDE_PADDING_VP: number = 16;
const TITLE_HEIGHT_VP: number = 30;
const FIELD_HEIGHT_VP: number = 40;
const ACTION_FONT_SIZE: number = 13;
const ACTION_HIT_PADDING_VP: number = 10;

// 常用语编辑条：标题/取消/保存 + 编码与内容两个并排输入框（对齐 iOS）。
// 文本与光标状态由页面镜像后传入；内容框的横向滚动器与光标可见区由本组件自己管，
// 因为只有它知道自己量到的可视宽度和实际滚动偏移——点击吸附成字符下标也在这里算
@Component
export struct ShortcutEditorBar {
  @Prop origin: string = '';
  @Prop codes: string = '';
  @Prop content: string = '';
  @Prop field: number = EDITOR_FIELD_CONTENT;
  @Prop canSave: boolean = false;
  @Prop codePreview: string = '';
  @Prop @Watch('onCaretMoved') prefix: string = '';
  @Prop suffix: string = '';
  // 光标显隐也参与监听：从编码字段切回内容字段时前缀没变，但光标刚出现
  @Prop @Watch('onCaretMoved') showCaret: boolean = false;
  // 合成字符边界：把点击横坐标吸附到最近的字符缝，而不是半个 emoji
  @Prop boundaries: number[] = [];
  onCancel: () => void = () => {
  };
  onSave: () => void = () => {
  };
  onPickField: (field: number) => void = () => {
  };
  onPickCursor: (index: number) => void = () => {
  };
  private scroller: Scroller = new Scroller();
  private fieldWidth: number = 0;

  // 前缀变化即光标移动（长度一定变），滚到可视区
  onCaretMoved(): void {
    this.ensureCaretVisible();
  }

  // 前缀文本宽度（vp），用于定位光标与吸附点击
  private textWidthVp(text: string): number {
    if (text.length === 0) {
      return 0;
    }
    const context = this.getUIContext();
    const px: number = context.getMeasureUtils().measureText({ textContent: text, fontSize: FIELD_FONT_SIZE });
    return context.px2vp(px);
  }

  // 把光标滚进可视区，两侧各留一点边距
  private ensureCaretVisible(): void {
    if (!this.showCaret || this.fieldWidth <= 0) {
      return;
    }
    // 延后到布局后再测量前缀宽度，避免在 onAreaChange 回调里重排版
    setTimeout(() => {
      const caretX: number = this.textWidthVp(this.prefix);
      const current = this.scroller.currentOffset();
      if (current === undefined) {
        return;
      }
      const viewW: number = this.fieldWidth;
      let offset: number = current.xOffset;
      if (caretX + CARET_REVEAL_VP > offset + viewW) {
        offset = caretX + CARET_REVEAL_VP - viewW + CARET_MARGIN_VP;
      } else if (caretX < offset) {
        offset = caretX - CARET_MARGIN_VP;
      }
      this.scroller.scrollTo({ xOffset: Math.max(offset, 0), yOffset: 0, animation: false });
    }, 0);
  }

  // 点击落在哪两个字符之间：把 x 换算成画布坐标，再吸附到最近的字符边界
  private cursorAt(event: ClickEvent): number {
    if (this.content.length === 0) {
      return 0;
    }
    const current = this.scroller.currentOffset();
    const targetX: number = event.x + (current === undefined ? 0 : current.xOffset);
    let best: number = 0;
    let bestDistance: number = Math.abs(targetX);
    for (const boundary of this.boundaries) {
      const distance: number = Math.abs(this.textWidthVp(this.content.substring(0, boundary)) - targetX);
      if (distance < bestDistance) {
        bestDistance = distance;
        best = boundary;
      }
    }
    return best;
  }

  private tapContent(event: ClickEvent): void {
    this.onPickField(EDITOR_FIELD_CONTENT);
    this.onPickCursor(this.cursorAt(event));
  }

  build() {
    Column() {
      Row() {
        Text(this.origin.length > 0 ? '编辑常用语' : '添加常用语')
          .fontSize(ACTION_FONT_SIZE)
          .fontColor(SUB_COLOR)
        Blank()
        Text('取消')
          .fontSize(ACTION_FONT_SIZE)
          .fontColor(SUB_COLOR)
          .padding({ left: ACTION_HIT_PADDING_VP, right: ACTION_HIT_PADDING_VP })
          .onClick(() => this.onCancel())
        Text('保存')
          .fontSize(ACTION_FONT_SIZE)
          .fontWeight(this.canSave ? FontWeight.Medium : FontWeight.Normal)
          .fontColor(this.canSave ? ACCENT_COLOR : SUB_COLOR)
          .padding({ left: ACTION_HIT_PADDING_VP, right: ACTION_HIT_PADDING_VP })
          .onClick(() => this.onSave())
      }
      .width('100%')
      .height(TITLE_HEIGHT_VP)
      .padding({ left: STRIP_SIDE_PADDING_VP, right: STRIP_SIDE_PADDING_VP })

      Row() {
        // 编码框：固定宽度，只收字母数字，超长露尾部
        Row() {
          Text(this.codes.length === 0 ? '快捷码' : this.codePreview)
            .fontSize(FIELD_FONT_SIZE)
            .fontColor(this.codes.length === 0 ? SUB_COLOR : KEY_COLOR)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .width(CODE_FIELD_WIDTH_VP)
        .height(FIELD_HEIGHT_VP)
        .padding({ left: FIELD_SIDE_PADDING_VP, right: FIELD_SIDE_PADDING_VP })
        .alignItems(VerticalAlign.Center)
        .justifyContent(this.codes.length === 0 ? FlexAlign.Start : FlexAlign.End)
        .borderRadius(6)
        .borderWidth(1)
        .borderColor(this.field === EDITOR_FIELD_CODE ? ACCENT_COLOR : FIELD_BORDER)
        .backgroundColor(FIELD_BG)
        .onClick(() => this.onPickField(EDITOR_FIELD_CODE))

        // 内容框：单行横向滚动，光标随点击定位并保持在可视区内
        Stack({ alignContent: Alignment.TopStart }) {
          if (this.content.length === 0) {
            Row() {
              Text('常用语内容')
                .fontSize(FIELD_FONT_SIZE)
                .fontColor(SUB_COLOR)
            }
            .width('100%')
            .height('100%')
            .alignItems(VerticalAlign.Center)
            .onClick((event: ClickEvent) => this.tapContent(event))
          } else {
            Scroll(this.scroller) {
              Row() {
                Text(this.prefix)
                  .fontSize(FIELD_FONT_SIZE)
                  .fontColor(KEY_COLOR)
                  .maxLines(1)
                if (this.showCaret) {
                  Column()
                    .width(CARET_WIDTH_VP)
                    .height(CARET_HEIGHT_VP)
                    .borderRadius(1)
                    .backgroundColor(ACCENT_COLOR)
                }
                Text(this.suffix)
                  .fontSize(FIELD_FONT_SIZE)
                  .fontColor(KEY_COLOR)
                  .maxLines(1)
              }
              .height('100%')
              .alignItems(VerticalAlign.Center)
            }
            .scrollable(ScrollDirection.Horizontal)
            .scrollBar(BarState.Off)
            // 滚动由光标驱动，触摸用于定位光标
            .enableScrollInteraction(false)
            .width('100%')
            .height('100%')
            .onAreaChange((oldArea: Area, newArea: Area) => {
              this.fieldWidth = Number(newArea.width);
              this.ensureCaretVisible();
            })
            .onClick((event: ClickEvent) => this.tapContent(event))
          }
        }
        .layoutWeight(1)
        .height(FIELD_HEIGHT_VP)
        .margin({ left: FIELD_SIDE_PADDING_VP })
        .padding({ left: FIELD_SIDE_PADDING_VP, right: FIELD_SIDE_PADDING_VP })
        .borderRadius(6)
        .borderWidth(1)
        .borderColor(this.field === EDITOR_FIELD_CONTENT ? ACCENT_COLOR : FIELD_BORDER)
        .backgroundColor(FIELD_BG)
      }
      .width('100%')
      .padding({ left: STRIP_SIDE_PADDING_VP, right: STRIP_SIDE_PADDING_VP, top: 8 })
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .height(EDITOR_STRIP_HEIGHT_VP)
    .alignItems(HorizontalAlign.Start)
    .backgroundColor(EDITOR_BG)
  }
}
