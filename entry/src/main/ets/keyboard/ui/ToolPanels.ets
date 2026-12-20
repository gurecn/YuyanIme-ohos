import { Settings } from '../../core/Settings';
import { ShortcutItem, Shortcuts } from '../../core/Shortcuts';
import { ClipboardItem } from '../../core/Clipboard';
import { KeyboardCommand } from '../KeyboardTypes';
import {
  ACCENT_COLOR, DELETE_RED, DIVIDING_LINE, ICON_DIM, KEY_COLOR, LINK_BLUE, LIST_BG, LIST_DIVIDER,
  PANEL_TOOLBAR_BG, SUB_COLOR, TOOL_PANEL_BG
} from '../KeyboardTheme';

// 键盘内设置入口，为图标网格；顶部对齐、无标题行，左上角语燕图标为选中态
@Component
export struct SettingsPanel {
  @Prop incognito: boolean = false;
  @Prop oneHanded: boolean = false;
  onDispatch: (command: string) => void = () => {
  };
  onBlocked: () => void = () => {
  };

  build() {
    Flex({ wrap: FlexWrap.Wrap, alignItems: ItemAlign.Start }) {
      this.settingEntry($r('app.media.ic_menu_emoji'), '表情', KeyboardCommand.EMOJI, true)
      this.settingEntry($r('app.media.ic_menu_keyboard'), '键盘选择', KeyboardCommand.LAYOUTS, true)
      this.settingEntry($r('app.media.ic_menu_clipboard'), '剪贴板', KeyboardCommand.CLIPBOARD, !this.incognito)
      this.settingEntry($r('app.media.ic_menu_phrases'), '常用语', KeyboardCommand.SHORTCUTS, !this.incognito)
      this.settingEntry($r('app.media.ic_menu_height'), '键盘调节', KeyboardCommand.ADJUST, true)
      this.oneHandedEntry()
      this.settingEntry($r('app.media.ic_menu_setting'), '更多设置', KeyboardCommand.MORE_SETTINGS, true)
    }
    .layoutWeight(1)
    .width('100%')
    .padding({ top: 12 })
    .backgroundColor(TOOL_PANEL_BG)
  }

  @Builder
  settingEntry(icon: Resource, label: string, command: string, enabled: boolean) {
    Column() {
      Image(icon)
        .width(32)
        .height(32)
        .objectFit(ImageFit.Contain)
        .fillColor(KEY_COLOR)
      Text(label)
        .fontSize(12)
        .fontColor(KEY_COLOR)
        .margin({ top: 8 })
    }
    .width('25%')
    .padding({ top: 12, bottom: 12 })
    .justifyContent(FlexAlign.Center)
    .opacity(enabled ? 1 : 0.4)
    .onClick(() => {
      if (!enabled) {
        this.onBlocked();
        return;
      }
      this.onDispatch(command);
    })
  }

  // 单手模式入口：开启态高亮图标与标题，点击一键切换开关
  @Builder
  oneHandedEntry() {
    Column() {
      Image($r('app.media.ic_menu_one_hand'))
        .width(32)
        .height(32)
        .objectFit(ImageFit.Contain)
        .fillColor(this.oneHanded ? ACCENT_COLOR : KEY_COLOR)
      Text('单手模式')
        .fontSize(12)
        .fontColor(this.oneHanded ? ACCENT_COLOR : KEY_COLOR)
        .margin({ top: 8 })
    }
    .width('25%')
    .padding({ top: 12, bottom: 12 })
    .justifyContent(FlexAlign.Center)
    .onClick(() => this.onDispatch(KeyboardCommand.ONE_HANDED))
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
