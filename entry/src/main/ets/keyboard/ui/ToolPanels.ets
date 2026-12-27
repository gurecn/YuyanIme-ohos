import { Settings } from '../../core/Settings';
import { ShortcutItem, Shortcuts } from '../../core/Shortcuts';
import { ClipboardItem } from '../../core/Clipboard';
import { KeyboardCommand } from '../KeyboardTypes';
import { MenuConfig } from '../MenuConfig';
import {
  ACCENT_COLOR, DELETE_RED, DIVIDING_LINE, ICON_DIM, KEY_COLOR, LINK_BLUE, LIST_BG, LIST_DIVIDER,
  PANEL_TOOLBAR_BG, SUB_COLOR, TOOL_PANEL_BG
} from '../KeyboardTheme';

// 键盘内设置入口，为图标网格；顶部对齐、无标题行，左上角语燕图标为选中态
// 菜单定制编辑态：自定义长按拖拽调整网格顺序，右上角加/减角标切换是否显示在工具栏
const SETTINGS_COLUMNS: number = 4;
const SETTINGS_CELL_HEIGHT: number = 78;
const SETTINGS_GRID_TOP: number = 12;
const MENU_DRAG_LONG_PRESS_MS: number = 300;
const MENU_DRAG_SLOP: number = 8;

@Component
export struct SettingsPanel {
  @Prop incognito: boolean = false;
  @Prop fullExperience: boolean = true;
  @Prop oneHanded: boolean = false;
  @Prop order: string[] = [];
  @Prop barItems: string[] = [];
  @Prop editMode: boolean = false;
  @Prop panelWidth: number = 0;
  onDispatch: (command: string) => void = () => {
  };
  onBlocked: (id: string) => void = () => {
  };
  onToggleBar: (id: string) => void = () => {
  };
  onMoveOrder: (from: number, to: number) => void = () => {
  };

  @State dragId: string = '';
  @State dragGhostX: number = 0;
  @State dragGhostY: number = 0;
  @State dragTarget: number = -1;
  private dragTimer: number = -1;
  private dragFingerId: number = -1;
  private dragFromIndex: number = -1;
  private dragStartX: number = 0;
  private dragStartY: number = 0;
  private dragStartGhostX: number = 0;
  private dragStartGhostY: number = 0;
  private suppressTap: boolean = false;
  private suppressTimer: number = -1;

  aboutToDisappear(): void {
    this.clearDragTimer();
    if (this.suppressTimer >= 0) {
      clearTimeout(this.suppressTimer);
      this.suppressTimer = -1;
    }
    this.dragFingerId = -1;
  }

  build() {
    Column() {
      if (this.editMode) {
        this.editableGrid()
      } else {
        this.staticGrid()
      }
    }
    .layoutWeight(1)
    .width('100%')
    .backgroundColor(TOOL_PANEL_BG)
  }

  @Builder
  staticGrid() {
    List({ space: 0 }) {
      ForEach(this.order, (id: string) => {
        ListItem() {
          this.menuEntry(id)
        }
        .height(SETTINGS_CELL_HEIGHT)
      }, (id: string) => id)
    }
    .lanes(SETTINGS_COLUMNS, 0)
    .width('100%')
    .height('100%')
    .padding({ top: SETTINGS_GRID_TOP })
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.None)
  }

  // 编辑态不用 List/ForEach.onMove（输入法扩展窗口下真机不触发），改为绝对定位网格 + 自定义触摸拖拽
  @Builder
  editableGrid() {
    Stack({ alignContent: Alignment.TopStart }) {
      ForEach(this.order, (id: string, index: number) => {
        Stack() {
          this.menuEntry(id)
        }
        .width(this.cellWidth())
        .height(SETTINGS_CELL_HEIGHT)
        .position({
          x: this.cellWidth() * (index % SETTINGS_COLUMNS),
          y: SETTINGS_GRID_TOP + Math.floor(index / SETTINGS_COLUMNS) * SETTINGS_CELL_HEIGHT
        })
        .opacity(this.dragId === id ? 0.25 : 1)
        .border({
          width: this.dragTarget === index && this.dragId !== id ? 1.5 : 0,
          color: ACCENT_COLOR,
          radius: 10
        })
        .onTouch((event: TouchEvent) => this.handleTouch(id, index, event))
      }, (id: string) => id)

      if (this.dragId.length > 0) {
        Stack() {
          this.ghostEntry(this.dragId)
        }
        .width(this.cellWidth())
        .height(SETTINGS_CELL_HEIGHT)
        .position({ x: this.dragGhostX, y: this.dragGhostY })
        .hitTestBehavior(HitTestMode.None)
        .backgroundColor(TOOL_PANEL_BG)
        .borderRadius(10)
        .shadow({ radius: 8, color: '#33000000', offsetX: 0, offsetY: 2 })
      }
    }
    .width('100%')
    .height('100%')
  }

  private cellWidth(): number {
    return this.panelWidth > 0 ? this.panelWidth / SETTINGS_COLUMNS : 90;
  }

  private clearDragTimer(): void {
    if (this.dragTimer >= 0) {
      clearTimeout(this.dragTimer);
      this.dragTimer = -1;
    }
  }

  private handleTouch(id: string, index: number, event: TouchEvent): void {
    if (!this.editMode) {
      return;
    }
    if (event.type === TouchType.Down) {
      if (this.dragFingerId >= 0) {
        return;
      }
      const touch: TouchObject | undefined = event.changedTouches.length > 0
        ? event.changedTouches[0] : (event.touches.length > 0 ? event.touches[0] : undefined);
      if (touch === undefined) {
        return;
      }
      this.dragFingerId = touch.id;
      this.dragFromIndex = index;
      this.dragStartX = touch.windowX;
      this.dragStartY = touch.windowY;
      this.dragGhostX = this.cellWidth() * (index % SETTINGS_COLUMNS);
      this.dragGhostY = SETTINGS_GRID_TOP + Math.floor(index / SETTINGS_COLUMNS) * SETTINGS_CELL_HEIGHT;
      this.dragStartGhostX = this.dragGhostX;
      this.dragStartGhostY = this.dragGhostY;
      this.dragTarget = -1;
      this.clearDragTimer();
      this.dragTimer = setTimeout(() => {
        this.dragTimer = -1;
        this.dragId = id;
        this.dragTarget = index;
      }, MENU_DRAG_LONG_PRESS_MS);
      return;
    }
    if (this.dragFingerId < 0) {
      return;
    }
    if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
      this.finishDrag(event.type === TouchType.Up);
      return;
    }
    if (event.type !== TouchType.Move) {
      return;
    }
    let touch: TouchObject | undefined = undefined;
    for (const item of event.changedTouches) {
      if (item.id === this.dragFingerId) {
        touch = item;
        break;
      }
    }
    if (touch === undefined) {
      for (const item of event.touches) {
        if (item.id === this.dragFingerId) {
          touch = item;
          break;
        }
      }
    }
    if (touch === undefined) {
      return;
    }
    const dx: number = touch.windowX - this.dragStartX;
    const dy: number = touch.windowY - this.dragStartY;
    if (this.dragId.length === 0) {
      if (Math.abs(dx) > MENU_DRAG_SLOP || Math.abs(dy) > MENU_DRAG_SLOP) {
        // 未等满长按就开始拖动时直接进入拖拽，避免轻微提前移动被当成取消
        this.clearDragTimer();
        this.dragId = id;
        this.dragTarget = index;
      } else {
        return;
      }
    }
    this.dragGhostX = this.dragStartGhostX + dx;
    this.dragGhostY = this.dragStartGhostY + dy;
    this.dragTarget = this.targetIndex(this.dragFromIndex, dx, dy);
  }

  private targetIndex(from: number, dx: number, dy: number): number {
    const cellW: number = this.cellWidth();
    const fromCol: number = from % SETTINGS_COLUMNS;
    const fromRow: number = Math.floor(from / SETTINGS_COLUMNS);
    const rows: number = Math.max(1, Math.ceil(this.order.length / SETTINGS_COLUMNS));
    const col: number = Math.min(SETTINGS_COLUMNS - 1, Math.max(0, fromCol + Math.round(dx / cellW)));
    const row: number = Math.min(rows - 1, Math.max(0, fromRow + Math.round(dy / SETTINGS_CELL_HEIGHT)));
    return Math.min(this.order.length - 1, row * SETTINGS_COLUMNS + col);
  }

  private finishDrag(commit: boolean): void {
    const wasDragging: boolean = this.dragId.length > 0;
    const from: number = this.dragFromIndex;
    const target: number = this.dragTarget;
    this.clearDragTimer();
    this.dragId = '';
    this.dragTarget = -1;
    this.dragFingerId = -1;
    this.dragFromIndex = -1;
    if (wasDragging && commit && from >= 0 && target >= 0 && target !== from) {
      this.handleMoveOrder(from, target);
    }
    if (wasDragging) {
      this.suppressTap = true;
      if (this.suppressTimer >= 0) {
        clearTimeout(this.suppressTimer);
      }
      this.suppressTimer = setTimeout(() => {
        this.suppressTap = false;
        this.suppressTimer = -1;
      }, 150);
    }
  }

  private handleMoveOrder(from: number, to: number): void {
    this.order = MenuConfig.move(this.order, from, to);
    this.onMoveOrder(from, to);
  }

  private isEntryEnabled(id: string): boolean {
    if (id === MenuConfig.CLIPBOARD || id === MenuConfig.PHRASES) {
      return !this.incognito && this.fullExperience;
    }
    return true;
  }

  // 单手模式开启时高亮，与设置面板原有表现一致
  private isHighlighted(id: string): boolean {
    return id === MenuConfig.ONE_HANDED && this.oneHanded;
  }

  private isInBar(id: string): boolean {
    return this.barItems.indexOf(id) >= 0;
  }

  @Builder
  menuEntry(id: string) {
    Column() {
      Stack({ alignContent: Alignment.TopEnd }) {
        Image(MenuConfig.iconOf(id))
          .width(32)
          .height(32)
          .objectFit(ImageFit.Contain)
          .fillColor(this.isHighlighted(id) ? ACCENT_COLOR : KEY_COLOR)
        if (this.editMode) {
          Image(this.isInBar(id) ? $r('app.media.ic_menu_minus') : $r('app.media.ic_menu_plus'))
            .width(18)
            .height(18)
            .fillColor(ACCENT_COLOR)
            .offset({ x: 9, y: -5 })
            .hitTestBehavior(HitTestMode.Block)
            .onClick(() => {
              if (this.suppressTap) {
                return;
              }
              this.onToggleBar(id);
            })
        }
      }

      Text(MenuConfig.labelOf(id))
        .fontSize(12)
        .fontColor(this.isHighlighted(id) ? ACCENT_COLOR : KEY_COLOR)
        .margin({ top: 8 })
        .maxLines(1)
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .opacity(this.isEntryEnabled(id) ? 1 : 0.4)
    .onClick(() => {
      if (this.suppressTap || this.editMode) {
        return;
      }
      if (!this.isEntryEnabled(id)) {
        this.onBlocked(id);
        return;
      }
      this.onDispatch(MenuConfig.commandOf(id));
    })
  }

  @Builder
  ghostEntry(id: string) {
    Column() {
      Stack({ alignContent: Alignment.TopEnd }) {
        Image(MenuConfig.iconOf(id))
          .width(32)
          .height(32)
          .objectFit(ImageFit.Contain)
          .fillColor(this.isHighlighted(id) ? ACCENT_COLOR : KEY_COLOR)
        Image(this.isInBar(id) ? $r('app.media.ic_menu_minus') : $r('app.media.ic_menu_plus'))
          .width(18)
          .height(18)
          .fillColor(ACCENT_COLOR)
          .offset({ x: 9, y: -5 })
      }

      Text(MenuConfig.labelOf(id))
        .fontSize(12)
        .fontColor(this.isHighlighted(id) ? ACCENT_COLOR : KEY_COLOR)
        .margin({ top: 8 })
        .maxLines(1)
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
  }
}

// 键盘选择：面板内不带标题行，返回与标题由 Keyboard 的面板头部承担
interface LayoutOption {
  layout: number;
  label: string;
  icon: Resource;
}

@Component
export struct LayoutsPanel {
  @Prop currentLayout: number = Settings.LAYOUT_QWERTY;
  onChooseLayout: (layout: number) => void = () => {
  };

  private options(): LayoutOption[] {
    return [
      { layout: Settings.LAYOUT_T9, label: '拼音九键', icon: $r('app.media.selece_input_mode_py9') },
      { layout: Settings.LAYOUT_QWERTY, label: '拼音全键', icon: $r('app.media.selece_input_mode_py26') },
      {
        layout: Settings.LAYOUT_DOUBLE,
        label: Settings.doublePinyinDisplayName(Settings.getDoublePinyinSchema()),
        icon: $r('app.media.selece_input_mode_dpy26')
      },
      { layout: Settings.LAYOUT_LX17, label: '乱序17', icon: $r('app.media.selece_input_mode_lx17') },
      { layout: Settings.LAYOUT_STROKE, label: '笔画', icon: $r('app.media.selece_input_mode_stroke') }
    ];
  }

  build() {
    Flex({ wrap: FlexWrap.Wrap, alignItems: ItemAlign.Start }) {
      ForEach(this.options(), (option: LayoutOption) => {
        this.layoutOption(option)
      }, (option: LayoutOption) => `${option.layout}-${option.label}`)
    }
    .layoutWeight(1)
    .width('100%')
    .padding({ left: 12, top: 16 })
    .backgroundColor(TOOL_PANEL_BG)
  }

  @Builder
  layoutOption(option: LayoutOption) {
    Column() {
      // 与 Android 的键盘选择共用 selece_input_mode_* 图标：40dp 画布需原尺寸渲染
      Image(option.icon)
        .width(48)
        .height(48)
        .objectFit(ImageFit.Contain)
        .fillColor(this.currentLayout === option.layout ? ACCENT_COLOR : ICON_DIM)

      Text(option.label)
        .fontSize(12)
        .fontColor(KEY_COLOR)
        .margin({ top: 6 })
        .maxLines(1)
    }
    .width('25%')
    .padding(8)
    .onClick(() => this.onChooseLayout(option.layout))
  }
}

// 常用语：点击上屏，左滑编辑/删除；新增与编辑都在面板内用自托管输入完成
@Component
export struct ShortcutsPanel {
  @Prop items: ShortcutItem[] = [];
  onDispatch: (command: string) => void = () => {
  };
  onEdit: (item: ShortcutItem) => void = () => {
  };
  onDelete: (item: ShortcutItem) => void = () => {
  };

  build() {
    Column() {
      if (this.items.length === 0) {
        Column({ space: 6 }) {
          Text('暂无常用语')
            .fontSize(15)
            .fontColor(KEY_COLOR)
          Text('点右上角 + 号创建，左滑条目可编辑或删除')
            .fontSize(12)
            .fontColor(SUB_COLOR)
        }
        .layoutWeight(1)
        .width('100%')
        .justifyContent(FlexAlign.Center)
      } else {
        List() {
          ForEach(this.items, (item: ShortcutItem) => {
            ListItem() {
              Row() {
                Text(item.content)
                  .fontSize(15)
                  .fontColor(KEY_COLOR)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .layoutWeight(1)
                Text(Shortcuts.displayCode(item.codes))
                  .fontSize(12)
                  .fontColor(SUB_COLOR)
                  .margin({ left: 8 })
              }
              .width('100%')
              .height(44)
              .padding({ left: 12, right: 12 })
              .onClick(() => this.onDispatch(KeyboardCommand.raw(item.content)))
            }
            .swipeAction({
              end: {
                builder: () => {
                  this.shortcutSwipe(item)
                }
              }
            })
          }, (item: ShortcutItem) => item.content)
        }
        .layoutWeight(1)
        .width('100%')
        .scrollBar(BarState.Off)
        .divider({ strokeWidth: 1, color: DIVIDING_LINE, startMargin: 12, endMargin: 12 })
      }
    }
    .layoutWeight(1)
    .width('100%')
    .backgroundColor(LIST_BG)
  }

  @Builder
  shortcutSwipe(item: ShortcutItem) {
    Row() {
      Row() {
        Text('编辑')
          .fontSize(14)
          .fontColor(Color.White)
      }
      .width(60)
      .height('100%')
      .backgroundColor(ACCENT_COLOR)
      .justifyContent(FlexAlign.Center)
      .onClick(() => this.onEdit(item))

      Row() {
        Text('删除')
          .fontSize(14)
          .fontColor(Color.White)
      }
      .width(60)
      .height('100%')
      .backgroundColor(DELETE_RED)
      .justifyContent(FlexAlign.Center)
      .onClick(() => this.onDelete(item))
    }
    .height('100%')
  }
}

// 剪贴板：顶部粘贴控件由系统授权读取，历史点条目上屏、右侧删除
@Component
export struct ClipboardPanel {
  @Prop items: ClipboardItem[] = [];
  @Prop granted: boolean = false;
  onDispatch: (command: string) => void = () => {
  };
  onPaste: () => void = () => {
  };

  build() {
    Column() {
      Row() {
        if (this.granted) {
          Text('复制文字后会自动收录')
            .fontSize(12)
            .fontColor(SUB_COLOR)
        } else {
          PasteButton({ icon: PasteIconStyle.LINES, text: PasteDescription.PASTE, buttonType: ButtonType.Capsule })
            .onClick(() => this.onPaste())
        }
        Blank()
        if (this.items.length > 0) {
          Text('清空')
            .fontSize(13)
            .fontColor(LINK_BLUE)
            .padding({ left: 10, right: 10 })
            .onClick(() => this.onDispatch(KeyboardCommand.CLEAR_CLIPBOARD))
        }
      }
      .width('100%')
      .height(48)
      .padding({ left: 16, right: 16 })

      if (this.items.length === 0) {
        Column({ space: 6 }) {
          Text('暂无剪贴板记录')
            .fontSize(15)
            .fontColor(KEY_COLOR)
          Text(this.granted ? '复制文字后会自动出现在这里' : '点击上方「粘贴」读取系统剪贴板')
            .fontSize(12)
            .fontColor(SUB_COLOR)
        }
        .layoutWeight(1)
        .width('100%')
        .justifyContent(FlexAlign.Center)
      } else {
        List() {
          ForEach(this.items, (item: ClipboardItem) => {
            ListItem() {
              Row() {
                Row() {
                  Text(item.content)
                    .fontSize(14)
                    .fontColor(KEY_COLOR)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                    .layoutWeight(1)
                }
                .layoutWeight(1)
                .height('100%')
                .onClick(() => this.onDispatch(KeyboardCommand.raw(item.content)))

                Text('×')
                  .fontSize(18)
                  .fontColor(SUB_COLOR)
                  .width(40)
                  .height('100%')
                  .textAlign(TextAlign.Center)
                  .onClick(() => this.onDispatch(KeyboardCommand.clipboardRemove(item.id)))
              }
              .width('100%')
              .height(44)
              .padding({ left: 16 })
            }
          }, (item: ClipboardItem) => `${item.id}_${item.content}`)
        }
        .layoutWeight(1)
        .width('100%')
        .scrollBar(BarState.Off)
        .divider({ strokeWidth: 0.5, color: LIST_DIVIDER, startMargin: 16 })
      }
    }
    .layoutWeight(1)
    .width('100%')
    .backgroundColor(PANEL_TOOLBAR_BG)
  }
}
