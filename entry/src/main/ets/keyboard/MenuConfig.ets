import { Settings } from '../core/Settings';
import { KeyboardCommand } from './KeyboardTypes';

// 菜单项目录与持久化：ID 与 Android SkbMenuMode 名称一致，键名与 iOS 对齐（keyboard_menu_order / keyboard_menu_bar）
export interface MenuEntry {
  id: string;
  label: string;
  icon: Resource;
  command: string;
}

export class MenuConfig {
  static readonly EMOJICON: string = 'Emojicon';
  static readonly SWITCH_KEYBOARD: string = 'SwitchKeyboard';
  static readonly CLIPBOARD: string = 'ClipBoard';
  static readonly PHRASES: string = 'Phrases';
  static readonly KEYBOARD_HEIGHT: string = 'KeyboardHeight';
  static readonly ONE_HANDED: string = 'OneHanded';
  static readonly SETTINGS: string = 'Settings';
  static readonly CUSTOM: string = 'Custom';

  static readonly ALL_IDS: string[] = [
    MenuConfig.EMOJICON,
    MenuConfig.SWITCH_KEYBOARD,
    MenuConfig.CLIPBOARD,
    MenuConfig.PHRASES,
    MenuConfig.KEYBOARD_HEIGHT,
    MenuConfig.ONE_HANDED,
    MenuConfig.CUSTOM,
    MenuConfig.SETTINGS
  ];

  private static cached: MenuEntry[] | undefined = undefined;

  static entries(): MenuEntry[] {
    if (MenuConfig.cached === undefined) {
      MenuConfig.cached = [
        {
          id: MenuConfig.EMOJICON, label: '表情', icon: $r('app.media.ic_menu_emoji'),
          command: KeyboardCommand.EMOJI_TOGGLE
        },
        {
          id: MenuConfig.SWITCH_KEYBOARD, label: '键盘选择', icon: $r('app.media.ic_menu_keyboard'),
          command: KeyboardCommand.LAYOUTS
        },
        {
          id: MenuConfig.CLIPBOARD, label: '剪贴板', icon: $r('app.media.ic_menu_clipboard'),
          command: KeyboardCommand.CLIPBOARD
        },
        {
          id: MenuConfig.PHRASES, label: '常用语', icon: $r('app.media.ic_menu_phrases'),
          command: KeyboardCommand.SHORTCUTS
        },
        {
          id: MenuConfig.KEYBOARD_HEIGHT, label: '键盘调节', icon: $r('app.media.ic_menu_height'),
          command: KeyboardCommand.ADJUST
        },
        {
          id: MenuConfig.ONE_HANDED, label: '单手模式', icon: $r('app.media.ic_menu_one_hand'),
          command: KeyboardCommand.ONE_HANDED
        },
        {
          id: MenuConfig.CUSTOM, label: '定制工具栏', icon: $r('app.media.ic_menu_custom'),
          command: KeyboardCommand.CUSTOM_MENU
        },
        {
          id: MenuConfig.SETTINGS, label: '更多设置', icon: $r('app.media.ic_menu_setting'),
          command: KeyboardCommand.MORE_SETTINGS
        }
      ];
    }
    return MenuConfig.cached;
  }

  static entry(id: string): MenuEntry {
    for (const entry of MenuConfig.entries()) {
      if (entry.id === id) {
        return entry;
      }
    }
    return MenuConfig.entries()[0];
  }

  static iconOf(id: string): Resource {
    return MenuConfig.entry(id).icon;
  }

  static labelOf(id: string): string {
    return MenuConfig.entry(id).label;
  }

  static commandOf(id: string): string {
    return MenuConfig.entry(id).command;
  }

  // 设置面板顺序必须覆盖全部菜单项：缺失的已知项补在末尾，未知/重复项丢弃
  static sanitizeOrder(raw: string | undefined): string[] {
    if (raw === undefined) {
      return MenuConfig.ALL_IDS.slice();
    }
    const result: string[] = MenuConfig.parse(raw);
    for (const id of MenuConfig.ALL_IDS) {
      if (result.indexOf(id) < 0) {
        result.push(id);
      }
    }
    return result;
  }

  // 工具栏允许为空：未配置过（undefined）取默认，空串表示用户已清空
  static sanitizeBar(raw: string | undefined): string[] {
    if (raw === undefined) {
      return [MenuConfig.EMOJICON];
    }
    return MenuConfig.parse(raw);
  }

  private static parse(raw: string): string[] {
    const result: string[] = [];
    for (const id of raw.split(',')) {
      if (MenuConfig.ALL_IDS.indexOf(id) >= 0 && result.indexOf(id) < 0) {
        result.push(id);
      }
    }
    return result;
  }

  static getOrder(): string[] {
    return MenuConfig.sanitizeOrder(Settings.getMenuOrderRaw());
  }

  static setOrder(ids: string[]): void {
    Settings.setMenuOrderRaw(ids.join(','));
  }

  static getBar(): string[] {
    return MenuConfig.sanitizeBar(Settings.getMenuBarRaw());
  }

  static setBar(ids: string[]): void {
    Settings.setMenuBarRaw(ids.join(','));
  }

  static toggleBar(bar: string[], id: string): string[] {
    const result: string[] = bar.slice();
    const index: number = result.indexOf(id);
    if (index >= 0) {
      result.splice(index, 1);
    } else if (MenuConfig.ALL_IDS.indexOf(id) >= 0) {
      result.push(id);
    }
    return result;
  }

  static move(list: string[], from: number, to: number): string[] {
    const result: string[] = list.slice();
    if (from < 0 || from >= result.length || to < 0 || to >= result.length || from === to) {
      return result;
    }
    const moved: string = result[from];
    result.splice(from, 1);
    result.splice(to, 0, moved);
    return result;
  }
}
