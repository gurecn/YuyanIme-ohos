import { Recents } from '../core/Recents';
import { EMOJI_COMMON, EMOJI_GROUPS, GridGroup, SYMBOL_COMMON, SYMBOL_GROUPS } from './KeyMaps';

// 符号/表情分类目录：「常用」分类置顶，使用记录写回后重排对应分类。
// 页面把 groups 镜像到 @State 参与渲染，模型本身不依赖 UI
export const RECENT_BLANK_SLOT: number = 7;

export class GridCatalog {
  symbolGroups: GridGroup[] = [];
  emojiGroups: GridGroup[] = [];

  reload(): void {
    this.symbolGroups = this.buildGroups(SYMBOL_GROUPS, SYMBOL_COMMON, Recents.KIND_SYMBOL);
    this.emojiGroups = this.buildGroups(EMOJI_GROUPS, EMOJI_COMMON, Recents.KIND_EMOJI);
  }

  // 下面几个助手接收页面镜像的分类数组而不是回读 catalog：build() 只有读到 @State 才会随重排刷新
  static titles(groups: GridGroup[]): string[] {
    const titles: string[] = [];
    for (const group of groups) {
      titles.push(group.title);
    }
    return titles;
  }

  // 越界下标返回空数组：重建目录后分类可能变少，界面宁可空网格也不要崩
  static items(groups: GridGroup[], index: number): string[] {
    if (index < 0 || index >= groups.length) {
      return [];
    }
    return groups[index].items;
  }

  // 分类下标兜回 0，供页面在 reload 目录后校正镜像
  static clampIndex(index: number, groups: GridGroup[]): number {
    return index >= groups.length ? 0 : index;
  }

  // 在 slot 处插一格空位，给悬浮在网格右上角的删除按钮腾出点击区
  static withBlankSlot(items: string[], slot: number): string[] {
    const display: string[] = [];
    for (let i = 0; i < items.length; i++) {
      if (i === slot) {
        display.push('');
      }
      display.push(items[i]);
    }
    return display;
  }

  // 返回 false 表示位次没变（已是常用首位或写盘失败），界面无需重排
  remember(kind: string, text: string): boolean {
    const recent: string[] = Recents.list(kind);
    if (recent.length > 0 && recent[0] === text) {
      return false;
    }
    if (!Recents.add(kind, text)) {
      return false;
    }
    if (kind === Recents.KIND_EMOJI) {
      this.emojiGroups = this.buildGroups(EMOJI_GROUPS, EMOJI_COMMON, kind);
    } else {
      this.symbolGroups = this.buildGroups(SYMBOL_GROUPS, SYMBOL_COMMON, kind);
    }
    return true;
  }

  // 「常用」分类始终存在（无历史时用默认条目兜底），分类下标才不会随使用记录变化
  private buildGroups(preset: GridGroup[], fallback: string[], kind: string): GridGroup[] {
    const recent: string[] = Recents.list(kind);
    const groups: GridGroup[] = [
      { title: '常用', items: recent.length > 0 ? recent : fallback }
    ];
    for (const group of preset) {
      groups.push(group);
    }
    return groups;
  }
}
