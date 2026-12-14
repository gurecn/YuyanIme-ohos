import { EDITOR_FIELD_CODE, EDITOR_FIELD_CONTENT } from '../ShortcutEditor';
import { ACCENT_COLOR, EDITOR_BG, FIELD_BG, FIELD_BORDER, KEY_COLOR, SUB_COLOR } from '../KeyboardTheme';
import { EDITOR_STRIP_HEIGHT_VP } from '../PanelMetrics';

// 常用语编辑条：标题/取消/保存 + 编码与内容两个并排输入框（对齐 iOS）。
// 文本与光标状态由页面镜像后传入，滚动器由页面持有以便驱动光标可见
@Component
export struct ShortcutEditorBar {
  @Prop origin: string = '';
  @Prop codes: string = '';
  @Prop content: string = '';
  @Prop field: number = EDITOR_FIELD_CONTENT;
  @Prop canSave: boolean = false;
  @Prop codePreview: string = '';
  @Prop prefix: string = '';
  @Prop suffix: string = '';
  @Prop showCaret: boolean = false;
  scroller: Scroller = new Scroller();
  onCancel: () => void = () => {
  };
  onSave: () => void = () => {
  };
  onPickField: (field: number) => void = () => {
  };
  onContentTap: (event: ClickEvent) => void = () => {
  };
  onFieldResize: (width: number) => void = () => {
  };

  build() {
    Column() {
      Row() {
        Text(this.origin.length > 0 ? '编辑常用语' : '添加常用语')
          .fontSize(13)
          .fontColor(SUB_COLOR)
        Blank()
        Text('取消')
          .fontSize(13)
          .fontColor(SUB_COLOR)
          .padding({ left: 10, right: 10 })
          .onClick(() => this.onCancel())
        Text('保存')
          .fontSize(13)
          .fontWeight(this.canSave ? FontWeight.Medium : FontWeight.Normal)
          .fontColor(this.canSave ? ACCENT_COLOR : SUB_COLOR)
          .padding({ left: 10, right: 10 })
          .onClick(() => this.onSave())
      }
      .width('100%')
      .height(30)
      .padding({ left: 16, right: 16 })

      Row() {
        // 编码框：固定宽度，只收字母数字，超长露尾部
        Row() {
          Text(this.codes.length === 0 ? '快捷码' : this.codePreview)
            .fontSize(14)
            .fontColor(this.codes.length === 0 ? SUB_COLOR : KEY_COLOR)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .width(60)
        .height(40)
        .padding({ left: 8, right: 8 })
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
                .fontSize(14)
                .fontColor(SUB_COLOR)
            }
            .width('100%')
            .height('100%')
            .alignItems(VerticalAlign.Center)
            .onClick((event: ClickEvent) => this.onContentTap(event))
          } else {
            Scroll(this.scroller) {
              Row() {
                Text(this.prefix)
                  .fontSize(14)
                  .fontColor(KEY_COLOR)
                  .maxLines(1)
                if (this.showCaret) {
                  Column()
                    .width(2)
                    .height(18)
                    .borderRadius(1)
                    .backgroundColor(ACCENT_COLOR)
                }
                Text(this.suffix)
                  .fontSize(14)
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
              this.onFieldResize(Number(newArea.width));
            })
            .onClick((event: ClickEvent) => this.onContentTap(event))
          }
        }
        .layoutWeight(1)
        .height(40)
        .margin({ left: 8 })
        .padding({ left: 8, right: 8 })
        .borderRadius(6)
        .borderWidth(1)
        .borderColor(this.field === EDITOR_FIELD_CONTENT ? ACCENT_COLOR : FIELD_BORDER)
        .backgroundColor(FIELD_BG)
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 8 })
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .height(EDITOR_STRIP_HEIGHT_VP)
    .alignItems(HorizontalAlign.Start)
    .backgroundColor(EDITOR_BG)
  }
}
