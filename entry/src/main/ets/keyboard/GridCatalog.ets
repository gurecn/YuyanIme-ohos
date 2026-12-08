import { Recents } from '../core/Recents';
import { EMOJI_COMMON, EMOJI_GROUPS, GridGroup, SYMBOL_COMMON, SYMBOL_GROUPS } from './KeyMaps';

// 符号/表情分类目录：「常用」分类置顶，使用记录写回后重排对应分类。
// 页面把 groups 镜像到 @State 参与渲染，模型本身不依赖 UI
export class GridCatalog {
  symbolGroups: GridGroup[] = [];
  emojiGroups: GridGroup[] = [];

  reload(): void {
    this.symbolGroups = this.buildGroups(SYMBOL_GROUPS, SYMBOL_COMMON, Recents.KIND_SYMBOL);
    this.emojiGroups = this.buildGroups(EMOJI_GROUPS, EMOJI_COMMON, Recents.KIND_EMOJI);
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
