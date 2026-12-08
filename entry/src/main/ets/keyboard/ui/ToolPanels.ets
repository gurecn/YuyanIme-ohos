import { Settings } from '../../core/Settings';
import { ShortcutItem, Shortcuts } from '../../core/Shortcuts';
import { ClipboardItem } from '../../core/Clipboard';
import { KeyboardCommand } from '../KeyboardTypes';
import { ACCENT_COLOR, KEY_BG, KEY_COLOR, SUB_COLOR } from '../KeyboardTheme';

// 键盘内设置入口，为图标网格；顶部对齐、无标题行，返回靠菜单栏的语燕按钮
@Component
export struct SettingsPanel {
  @Prop incognito: boolean = false;
  onDispatch: (command: string) => void = () => {
  };
  onBlocked: () => void = () => {
  };

  build() {
    Row() {
      this.settingEntry($r('app.media.kb_setting_emoji'), '表情', KeyboardCommand.EMOJI, true)
      this.settingEntry($r('app.media.kb_setting_layout'), '键盘选择', KeyboardCommand.LAYOUTS, true)
      this.settingEntry($r('app.media.kb_setting_clipboard'), '剪贴板', KeyboardCommand.CLIPBOARD,
        !this.incognito)
      this.settingEntry($r('app.media.kb_setting_shortcut'), '常用语', KeyboardCommand.SHORTCUTS,
        !this.incognito)
      this.settingEntry($r('app.media.kb_setting_more'), '更多设置', KeyboardCommand.MORE_SETTINGS, true)
    }
    .layoutWeight(1)
    .width('100%')
    .alignItems(VerticalAlign.Top)
    .padding({ top: 20 })
    .backgroundColor('#F5F5F5')
  }

  @Builder
  settingEntry(icon: Resource, label: string, command: string, enabled: boolean) {
    Column() {
      Image(icon)
        .width(32)
        .height(32)
        .objectFit(ImageFit.Contain)
      Text(label)
        .fontSize(12)
        .fontColor(KEY_COLOR)
        .margin({ top: 8 })
    }
    .layoutWeight(1)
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
}

// 键盘选择：不带标题行，返回靠菜单栏的语燕按钮
@Component
export struct LayoutsPanel {
  @Prop currentLayout: number = Settings.LAYOUT_QWERTY;
  onChooseLayout: (layout: number) => void = () => {
  };

  build() {
    Row({ space: 20 }) {
      this.layoutOption(Settings.LAYOUT_T9, '拼音九键')
      this.layoutOption(Settings.LAYOUT_QWERTY, '拼音全键')
    }
    .layoutWeight(1)
    .width('100%')
    .padding({ left: 20, top: 20 })
    .alignItems(VerticalAlign.Top)
    .backgroundColor('#F5F5F5')
  }

  @Builder
  layoutOption(layout: number, label: string) {
    Column() {
      Column() {
        this.layoutPreview(layout)
      }
      .width(84)
      .height(56)
      .borderRadius(6)
      .backgroundColor('#C6CAD1')
      .justifyContent(FlexAlign.Center)

      Text(label)
        .fontSize(12)
        .fontColor(KEY_COLOR)
        .margin({ top: 6 })
    }
    .width(104)
    .padding({ top: 8, bottom: 8 })
    .borderRadius(10)
    .backgroundColor(this.currentLayout === layout ? '#E5EFFF' : KEY_BG)
    .border({ width: 1.5, color: this.currentLayout === layout ? '#3478F6' : '#00000000' })
    .onClick(() => this.onChooseLayout(layout))
  }

  @Builder
  layoutPreview(layout: number) {
    if (layout === Settings.LAYOUT_T9) {
      Row({ space: 3 }) {
        Column()
          .width(12)
          .height(48)
          .borderRadius(3)
          .backgroundColor('#B9BEC6')
        Column({ space: 3 }) {
          Row({ space: 3 }) {
            this.miniKey()
            this.miniKey()
            this.miniKey()
          }
          Row({ space: 3 }) {
            this.miniKey()
            this.miniKey()
            this.miniKey()
          }
          Row({ space: 3 }) {
            this.miniKey()
            this.miniKey()
            this.miniKey()
          }
        }
      }
      .height(48)
      .justifyContent(FlexAlign.Center)
    } else {
      Column({ space: 4 }) {
        Row().width('100%').height(8).borderRadius(2).backgroundColor('#FFFFFF')
        Row().width('88%').height(8).borderRadius(2).backgroundColor('#FFFFFF')
        Row().width('76%').height(8).borderRadius(2).backgroundColor('#FFFFFF')
        Row().width('100%').height(8).borderRadius(2).backgroundColor('#FFFFFF')
      }
      .width(72)
      .height(48)
      .justifyContent(FlexAlign.Center)
    }
  }

  @Builder
  miniKey() {
    Column()
      .width(14)
      .height(14)
      .borderRadius(2)
      .backgroundColor('#FFFFFF')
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
        .divider({ strokeWidth: 1, color: '#DBE2EC', startMargin: 12, endMargin: 12 })
      }
    }
    .layoutWeight(1)
    .width('100%')
    .backgroundColor('#F7F7F7')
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
      .backgroundColor('#FF3B30')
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
            .fontColor('#3478F6')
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
        .divider({ strokeWidth: 0.5, color: '#E5E5E5', startMargin: 16 })
      }
    }
    .layoutWeight(1)
    .width('100%')
    .backgroundColor('#FFFFFF')
  }
}
