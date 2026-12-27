import { common } from '@kit.AbilityKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { Settings } from './Settings';
import { SecurityState } from './SecurityState';

const DOMAIN: number = 0x3200;
const TAG: string = 'YYIRem';

// JSON 里的字段可能缺失或类型不对，读取时逐条校验
interface RecentsRecord {
  symbol?: string[];
  emoji?: string[];
}

// 符号与表情面板的「常用」分类：最近上屏的条目置顶。
// 上限刻意与一页网格（8x3）对齐，保证「常用」永远只有一页，
// 这样记录新条目时不会改变分页数量、不会让其它分类的页码错位。
// 与剪贴板走同一共享通道（distributedFilesDir 优先，退回应用级与沙箱目录），宿主可见；
// 它只是扩展本地的临时使用历史，永不纳入备份。非完整体验模式直接跳过记录。
export class Recents {
  static readonly KIND_SYMBOL: string = 'symbol';
  static readonly KIND_EMOJI: string = 'emoji';
  static readonly MAX_COUNT: number = 24;
  private static readonly FILE_NAME: string = 'yuyan_recents.json';
  private static dirs: string[] = [];
  private static data: Map<string, string[]> = new Map<string, string[]>();

  static init(context: common.Context): void {
    if (Recents.dirs.length > 0) {
      return;
    }
    Recents.dirs = Settings.resolveSharedDirs(context);
    Recents.readLocal();
  }

  static list(kind: string): string[] {
    const items: string[] | undefined = Recents.data.get(kind);
    return items === undefined ? [] : items.slice();
  }

  // 返回是否写盘成功；界面在失败时不刷新，避免显示与存储不一致
  static add(kind: string, text: string): boolean {
    if (!SecurityState.isFull() || text.length === 0 || Recents.dirs.length === 0) {
      return false;
    }
    const origin: string[] = Recents.list(kind);
    const kept: string[] = [text];
    for (const item of origin) {
      if (item !== text && kept.length < Recents.MAX_COUNT) {
        kept.push(item);
      }
    }
    Recents.data.set(kind, kept);
    if (!Recents.writeLocal()) {
      Recents.data.set(kind, origin);
      return false;
    }
    return true;
  }

  private static readLocal(): void {
    for (const dir of Recents.dirs) {
      const path: string = Recents.pathOf(dir);
      try {
        if (!fs.accessSync(path)) {
          continue;
        }
        const record: RecentsRecord = JSON.parse(fs.readTextSync(path)) as RecentsRecord;
        Recents.data.set(Recents.KIND_SYMBOL, Recents.clean(record.symbol));
        Recents.data.set(Recents.KIND_EMOJI, Recents.clean(record.emoji));
        return;
      } catch (error) {
        // 单个副本损坏时继续读下一个沙箱
        hilog.error(DOMAIN, TAG, 'read recents from %{public}s failed', dir);
      }
    }
  }

  private static clean(items: string[] | undefined): string[] {
    const result: string[] = [];
    if (items === undefined) {
      return result;
    }
    for (const item of items) {
      if (item.length > 0 && result.indexOf(item) < 0 && result.length < Recents.MAX_COUNT) {
        result.push(item);
      }
    }
    return result;
  }

  private static writeLocal(): boolean {
    const record: RecentsRecord = {
      symbol: Recents.list(Recents.KIND_SYMBOL),
      emoji: Recents.list(Recents.KIND_EMOJI)
    };
    const text: string = JSON.stringify(record);
    let success: boolean = false;
    for (const dir of Recents.dirs) {
      try {
        const path: string = Recents.pathOf(dir);
        const file = fs.openSync(path, fs.OpenMode.CREATE | fs.OpenMode.READ_WRITE | fs.OpenMode.TRUNC);
        try {
          fs.writeSync(file.fd, text);
        } finally {
          fs.closeSync(file);
        }
        success = true;
      } catch (error) {
        hilog.error(DOMAIN, TAG, 'write recents to %{public}s failed', dir);
      }
    }
    return success;
  }

  private static pathOf(dir: string): string {
    return `${dir}/${Recents.FILE_NAME}`;
  }
}
