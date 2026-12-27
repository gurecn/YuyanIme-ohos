import { MenuConfig } from '../MenuConfig';
import {
  MENU_BAR_BADGE_SIZE, MENU_BAR_BUTTON_WIDTH, MENU_BAR_EDIT_HEADER_WIDTH, MENU_BAR_GLYPH_SIZE,
  MENU_BAR_HEIGHT, MENU_BAR_ICON_SIZE, MENU_BAR_ICON_WIDTH, MENU_BAR_ITEM_BG_SIZE, MENU_BAR_ITEM_WIDTH,
  MENU_BAR_RIGHT_WIDTH
} from '../PanelMetrics';
import { TouchUtils } from '../TouchUtils';
import { ACCENT_COLOR, CATEGORY_DIVIDER, ICON_DIM, KEY_BG, KEY_COLOR, TOOLBAR_BG } from '../KeyboardTheme';

// 长按 300ms 进入拖拽；位移超过 8vp 时若列表还能滚动则先当横向滚动；
// 拖拽或滚动结束后 150ms 内屏蔽点击，避免松手误触发角标切换与移除
const DRAG_LONG_PRESS_MS: number = 300;
const DRAG_SLOP: number = 8;
const TAP_SUPPRESS_MS: number = 150;
const DRAG_GHOST_OPACITY: number = 0.95;
const DRAG_PICKED_OPACITY: number = 0.25;
const DIVIDER_HEIGHT_VP: number = 24;
const BADGE_OFFSET: number = 9;

// 工具栏：自定义菜单项水平排列，编辑态长按拖拽换位、未满长按就滑动则横向滚动。
// 拖拽态是纯渲染态，按 SettingsPanel 网格的先例收在本组件内部，页面只在需要时
// 递增 resetToken 要求复位（新输入会话、进出编辑态、切面板、页面销毁）；
// 顺序落盘、移除与命令派发回调给页面，组件不持有持久化
@Component
export struct MenuBar {
  @Prop editMode: boolean = false;
  @Prop @Watch('onItemsChanged') items: string[] = [];
  @Prop highlighted: string[] = [];
  // 基础模式下受限功能（常用语 / 剪贴板）的工具栏项灰显，点击仍派发命令由页面弹说明
  @Prop blocked: string[] = [];
  // 语燕图标是否处于选中态（当前停在设置菜单页）
  @Prop settingsActive: boolean = false;
  @Prop contentWidth: number = 0;
  @Prop @Watch('onResetRequested') resetToken: number = 0;
  onCommand: (command: string) => void = () => {
  };
  onReorder: (from: number, to: number) => void = () => {
  };
  onRemove: (id: string) => void = () => {
  };
  onHeader: () => void = () => {
  };
  onTrailing: () => void = () => {
  };

  @State dragId: string = '';
  @State dragGhostX: number = 0;
  @State scrollX: number = 0;
  private dragFingerId: number = -1;
  private dragFromIndex: number = -1;
  private dragStartX: number = 0;
  private dragStartGhostX: number = 0;
  private dragDeltaX: number = 0;
  private dragging: boolean = false;
  private scrollStartX: number = 0;
  private dragTimer: number = -1;
  private suppressTap: boolean = false;
  private suppressTapTimer: number = -1;

  aboutToDisappear(): void {
    this.clearDragTimer();
    if (this.suppressTapTimer >= 0) {
      clearTimeout(this.suppressTapTimer);
      this.suppressTapTimer = -1;
    }
  }

  // 工具栏项增减后画布宽度会变，夹住滚动偏移避免停在空白处
  onItemsChanged(): void {
    const maxX: number = this.maxScrollX();
    if (this.scrollX > maxX) {
      this.scrollX = maxX;
    }
  }

  onResetRequested(): void {
    this.resetDrag();
  }

  // 左栏固定宽度：编辑态为返回 + 标题，非编辑态为语燕图标
  private leftWidth(): number {
    return this.editMode ? MENU_BAR_EDIT_HEADER_WIDTH : MENU_BAR_ICON_WIDTH;
  }

  // 可滚动画布宽度：既不超过工具栏项总宽，也不超过内容区剩余空间
  private listWidth(): number {
    const available: number = Math.max(this.contentWidth - this.leftWidth() - MENU_BAR_RIGHT_WIDTH, 0);
    const items: number = this.items.length * MENU_BAR_ITEM_WIDTH;
    return Math.min(items, available);
  }

  private maxScrollX(): number {
    return Math.max(0, this.items.length * MENU_BAR_ITEM_WIDTH - this.listWidth());
  }

  private clearDragTimer(): void {
    if (this.dragTimer >= 0) {
      clearTimeout(this.dragTimer);
      this.dragTimer = -1;
    }
  }

  private resetDrag(): void {
    this.clearDragTimer();
    this.dragId = '';
    this.dragFingerId = -1;
    this.dragFromIndex = -1;
    this.dragDeltaX = 0;
    this.dragging = false;
    this.scrollX = 0;
  }

  private handleTouch(id: string, index: number, event: TouchEvent): void {
    if (!this.editMode) {
      return;
    }
    if (event.type === TouchType.Down) {
      this.onDown(id, index, event);
      return;
    }
    if (this.dragFingerId < 0) {
      return;
    }
    if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
      this.finish(event.type === TouchType.Up);
      return;
    }
    if (event.type !== TouchType.Move) {
      return;
    }
    let touch: TouchObject | undefined = TouchUtils.find(event.changedTouches, this.dragFingerId);
    if (touch === undefined) {
      touch = TouchUtils.find(event.touches, this.dragFingerId);
    }
    if (touch !== undefined) {
      this.onMove(id, touch.windowX - this.dragStartX);
    }
  }

  private onDown(id: string, index: number, event: TouchEvent): void {
    if (this.dragFingerId >= 0) {
      return;
    }
    const touches: TouchObject[] = TouchUtils.list(event);
    if (touches.length === 0) {
      return;
    }
    const touch: TouchObject = touches[0];
    this.dragFingerId = touch.id;
    this.dragFromIndex = index;
    this.dragStartX = touch.windowX;
    this.dragDeltaX = 0;
    this.dragging = false;
    this.scrollStartX = this.scrollX;
    const maxX: number = Math.max(0, this.listWidth() - MENU_BAR_ITEM_WIDTH);
    this.dragGhostX = TouchUtils.clamp(index * MENU_BAR_ITEM_WIDTH - this.scrollX, 0, maxX);
    this.dragStartGhostX = this.dragGhostX;
    this.clearDragTimer();
    this.dragTimer = setTimeout(() => {
      this.dragTimer = -1;
      if (this.dragFingerId >= 0 && !this.dragging) {
        this.dragId = id;
      }
    }, DRAG_LONG_PRESS_MS);
  }

  private onMove(id: string, dx: number): void {
    if (this.dragId.length === 0) {
      if (Math.abs(dx) <= DRAG_SLOP) {
        return;
      }
      this.clearDragTimer();
      if (this.maxScrollX() > 0) {
        // 未满长按就滑动：当作横向滚动；长按后才是拖拽排序
        this.dragging = true;
        this.scrollX = TouchUtils.clamp(this.scrollStartX - dx, 0, this.maxScrollX());
        return;
      }
      // 工具栏装得下时滑动不产生滚动，直接进入拖拽，避免短列表拖不动
      this.dragId = id;
    }
    this.dragDeltaX = dx;
    const maxX: number = Math.max(0, this.listWidth() - MENU_BAR_ITEM_WIDTH);
    this.dragGhostX = TouchUtils.clamp(this.dragStartGhostX + dx, 0, maxX);
  }

  private finish(commit: boolean): void {
    const wasDragging: boolean = this.dragId.length > 0;
    const wasScrolling: boolean = this.dragging;
    const from: number = this.dragFromIndex;
    const delta: number = this.dragDeltaX;
    this.resetDrag();
    if (wasDragging && commit && from >= 0 && this.items.length > 0) {
      const target: number = TouchUtils.clamp(from + Math.round(delta / MENU_BAR_ITEM_WIDTH), 0,
        this.items.length - 1);
      if (target !== from) {
        this.onReorder(from, target);
      }
    }
    if (wasDragging || wasScrolling) {
      this.suppressTap = true;
      if (this.suppressTapTimer >= 0) {
        clearTimeout(this.suppressTapTimer);
      }
      this.suppressTapTimer = setTimeout(() => {
        this.suppressTap = false;
        this.suppressTapTimer = -1;
      }, TAP_SUPPRESS_MS);
    }
  }

  private itemTap(id: string): void {
    if (this.suppressTap) {
      return;
    }
    if (this.editMode) {
      this.onRemove(id);
      return;
    }
    this.onCommand(MenuConfig.commandOf(id));
  }

  build() {
    Row() {
      if (this.editMode) {
        this.editHeader()
      } else {
        this.yuyanHeader()
      }

      Blank()

      if (this.editMode) {
        this.editableBar()
      } else {
        this.readonlyBar()
      }

      Divider()
        .vertical(true)
        .height(DIVIDER_HEIGHT_VP)
        .strokeWidth(1)
        .color(CATEGORY_DIVIDER)

      Row() {
        if (this.editMode) {
          Image($r('app.media.ic_menu_done'))
            .width(MENU_BAR_ICON_SIZE)
            .height(MENU_BAR_ICON_SIZE)
            .fillColor(ACCENT_COLOR)
        } else {
          Image($r('app.media.ic_menu_hide_keyboard'))
            .width(MENU_BAR_ICON_SIZE)
            .height(MENU_BAR_ICON_SIZE)
            .fillColor(KEY_COLOR)
        }
      }
      .width(MENU_BAR_BUTTON_WIDTH)
      .height('100%')
      .justifyContent(FlexAlign.Center)
      .onClick(() => this.onTrailing())
    }
    .width('100%')
    .height(MENU_BAR_HEIGHT)
    .padding({ right: 2 })
    .backgroundColor(TOOLBAR_BG)
  }

  // 编辑态左侧：返回 + 「定制工具栏」，点击退出编辑
  @Builder
  editHeader() {
    Row() {
      Image($r('app.media.ic_menu_back'))
        .width(18)
        .height(18)
        .fillColor(KEY_COLOR)
      Text('定制工具栏')
        .fontSize(15)
        .fontWeight(FontWeight.Medium)
        .fontColor(KEY_COLOR)
        .margin({ left: 6 })
        .maxLines(1)
    }
    .width(MENU_BAR_EDIT_HEADER_WIDTH)
    .height('100%')
    .padding({ left: 8 })
    .alignItems(VerticalAlign.Center)
    .onClick(() => this.onHeader())
  }

  // 非编辑态左侧：语燕图标，设置菜单页时换成选中态，再点回到输入键盘
  @Builder
  yuyanHeader() {
    Row() {
      if (this.settingsActive) {
        Image($r('app.media.ic_menu_yuyan_active'))
          .width(MENU_BAR_ICON_SIZE)
          .height(MENU_BAR_ICON_SIZE)
      } else {
        Image($r('app.media.ic_menu_yuyan_normal'))
          .width(MENU_BAR_ICON_SIZE)
          .height(MENU_BAR_ICON_SIZE)
          .fillColor(KEY_COLOR)
      }
    }
    .width(MENU_BAR_ICON_WIDTH)
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .onClick(() => this.onHeader())
  }

  @Builder
  readonlyBar() {
    List() {
      ForEach(this.items, (id: string) => {
        ListItem() {
          this.menuBarItem(id)
        }
        .width(MENU_BAR_ITEM_WIDTH)
        .height('100%')
      }, (id: string) => id)
    }
    .listDirection(Axis.Horizontal)
    .width(this.listWidth())
    .height('100%')
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.None)
  }

  // 编辑态横向工具栏：自绘可滚动画布（不用 List 内置滚动，避免与拖拽争抢触摸）
  @Builder
  editableBar() {
    Stack({ alignContent: Alignment.TopStart }) {
      Row() {
        ForEach(this.items, (id: string, index: number) => {
          Stack() {
            this.menuBarItem(id)
          }
          .width(MENU_BAR_ITEM_WIDTH)
          .height('100%')
          .opacity(this.dragId === id ? DRAG_PICKED_OPACITY : 1)
          .onTouch((event: TouchEvent) => this.handleTouch(id, index, event))
        }, (id: string) => id)
      }
      .width(this.items.length * MENU_BAR_ITEM_WIDTH)
      .height('100%')
      .position({ x: -this.scrollX, y: 0 })

      if (this.dragId.length > 0) {
        Stack() {
          this.barGhostItem(this.dragId)
        }
        .width(MENU_BAR_ITEM_WIDTH)
        .height('100%')
        .position({ x: this.dragGhostX, y: 0 })
        .hitTestBehavior(HitTestMode.None)
        .opacity(DRAG_GHOST_OPACITY)
      }
    }
    .width(this.listWidth())
    .height('100%')
    .clip(true)
  }

  // 拖拽浮层：带投影，表示正在被拖动
  @Builder
  barGhostItem(id: string) {
    Stack() {
      Stack() {
        Image(MenuConfig.iconOf(id))
          .width(MENU_BAR_GLYPH_SIZE)
          .height(MENU_BAR_GLYPH_SIZE)
          .fillColor(ICON_DIM)
        Image($r('app.media.ic_menu_minus'))
          .width(MENU_BAR_BADGE_SIZE)
          .height(MENU_BAR_BADGE_SIZE)
          .fillColor(ACCENT_COLOR)
          .offset({ x: BADGE_OFFSET, y: -BADGE_OFFSET })
      }
      .width(MENU_BAR_ITEM_BG_SIZE)
      .height(MENU_BAR_ITEM_BG_SIZE)
      .borderRadius(MENU_BAR_ITEM_BG_SIZE / 2)
      .backgroundColor(KEY_BG)
      .shadow({ radius: 6, color: '#33000000', offsetX: 0, offsetY: 2 })
    }
    .width(MENU_BAR_ITEM_WIDTH)
    .height('100%')
  }

  @Builder
  menuBarItem(id: string) {
    Stack() {
      Stack() {
        Image(MenuConfig.iconOf(id))
          .width(MENU_BAR_GLYPH_SIZE)
          .height(MENU_BAR_GLYPH_SIZE)
          .fillColor(this.highlighted.indexOf(id) >= 0 ? ACCENT_COLOR : ICON_DIM)
          .opacity(this.blocked.indexOf(id) >= 0 ? 0.4 : 1)
        if (this.editMode) {
          Image($r('app.media.ic_menu_minus'))
            .width(MENU_BAR_BADGE_SIZE)
            .height(MENU_BAR_BADGE_SIZE)
            .fillColor(ACCENT_COLOR)
            .offset({ x: BADGE_OFFSET, y: -BADGE_OFFSET })
        }
      }
      .width(MENU_BAR_ITEM_BG_SIZE)
      .height(MENU_BAR_ITEM_BG_SIZE)
      .borderRadius(MENU_BAR_ITEM_BG_SIZE / 2)
      .backgroundColor(KEY_BG)
    }
    .width(MENU_BAR_ITEM_WIDTH)
    .height('100%')
    .onClick(() => this.itemTap(id))
  }
}
