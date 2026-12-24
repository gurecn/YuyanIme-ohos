import { MENU_BAR_HEIGHT, MENU_BAR_ICON_WIDTH, PREVIEW_BAR_HEIGHT_VP } from '../PanelMetrics';
import { ACCENT_COLOR, DIVIDING_LINE, KEY_COLOR, PANEL_TOOLBAR_BG, PREVIEW_BG, PREVIEW_TEXT } from '../KeyboardTheme';

const PREVIEW_SIDE_PADDING_VP: number = 14;
const PREVIEW_FONT_SIZE: number = 14;
const TOOLBAR_TITLE_FONT_SIZE: number = 16;
const TOOLBAR_TITLE_ICON_SIZE: number = 15;
const TOOLBAR_TITLE_ICON_MARGIN: number = 6;
const TOOLBAR_BACK_PADDING: number = 12;
const TOOLBAR_ADD_ICON_SIZE: number = 24;
const TOOLBAR_ADD_MARGIN_RIGHT: number = 6;
const TOOLBAR_DIVIDER_WIDTH: number = 0.5;

// 拼音预览条：常显，菜单栏位置不随面板切换跳动
@Component
export struct PreviewBar {
  @Prop text: string = '';

  build() {
    Row() {
      Text(this.text)
        .fontSize(PREVIEW_FONT_SIZE)
        .fontColor(PREVIEW_TEXT)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .width('100%')
    .height(PREVIEW_BAR_HEIGHT_VP)
    .padding({ left: PREVIEW_SIDE_PADDING_VP, right: PREVIEW_SIDE_PADDING_VP })
    .backgroundColor(PREVIEW_BG)
  }
}

// 子面板头部：左侧返回 + 标题（常用语右侧带加号），替换键盘菜单栏
@Component
export struct PanelToolbar {
  @Prop title: string = '';
  @Prop showAdd: boolean = false;
  onBack: () => void = () => {
  };
  onAdd: () => void = () => {
  };

  build() {
    Row() {
      Row() {
        Image($r('app.media.ic_menu_back'))
          .width(TOOLBAR_TITLE_ICON_SIZE)
          .height(TOOLBAR_TITLE_ICON_SIZE)
          .fillColor(KEY_COLOR)
        Text(this.title)
          .fontSize(TOOLBAR_TITLE_FONT_SIZE)
          .fontColor(KEY_COLOR)
          .margin({ left: TOOLBAR_TITLE_ICON_MARGIN })
      }
      .height('100%')
      .padding({ left: PREVIEW_SIDE_PADDING_VP, right: TOOLBAR_BACK_PADDING })
      .alignItems(VerticalAlign.Center)
      .onClick(() => this.onBack())

      Blank()

      if (this.showAdd) {
        Row() {
          Image($r('app.media.ic_menu_plus'))
            .width(TOOLBAR_ADD_ICON_SIZE)
            .height(TOOLBAR_ADD_ICON_SIZE)
            .fillColor(ACCENT_COLOR)
        }
        .width(MENU_BAR_ICON_WIDTH)
        .height('100%')
        .justifyContent(FlexAlign.Center)
        .margin({ right: TOOLBAR_ADD_MARGIN_RIGHT })
        .onClick(() => this.onAdd())
      }
    }
    .width('100%')
    .height(MENU_BAR_HEIGHT)
    .backgroundColor(PANEL_TOOLBAR_BG)
    .border({ width: { bottom: TOOLBAR_DIVIDER_WIDTH }, color: DIVIDING_LINE })
  }
}
