import { common } from '@kit.AbilityKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import yuyanrime from 'libyuyanrime.so';
import { PrivacyManager } from './PrivacyMode';
import { RimeEngine } from './RimeEngine';

const DOMAIN: number = 0x3200;
const TAG: string = 'YYIRime';
const DIR_NAME: string = 'rime/ctl';
const REQUEST_FILE: string = 'pause.json';
const ACK_FILE: string = 'paused.json';
// 扩展侧轮询：宿主写请求后最多等一个间隔就能把引擎收起来
const TICK_MS: number = 1000;
// 暂停请求的有效期：宿主进程中途退出时，扩展最迟在这里设定的时间后把引擎重新拉起
const REQUEST_TTL: number = 30000;
const REQUEST_RENEW_MS: number = 10000;
const ACK_TIMEOUT: number = 15000;
const ACK_POLL_MS: number = 200;

interface PauseRequest {
  id: number;
  expires: number;
}

interface PauseAck {
  id: number;
}

// 输入法扩展常驻，用户词库的 LevelDB 锁与会话同生命周期；宿主应用要直接读写这些文件，
// 必须先让扩展 shutdown —— 它会落盘待提交的用户词并释放锁。两个进程看不到对方的内存，
// 只共享应用级目录，于是用 rime/ctl 下的两份文件往返：
//   pause.json 宿主的暂停请求／paused.json 扩展回执；占用与否以 NAPI isUserDictLocked 探锁为准。
// 恢复不用宿主催：请求文件消失后扩展自己重新拉起引擎，兜底是下次 inputStart 的 enforce。
export class EngineControl {
  private static context: common.Context | undefined = undefined;
  private static timer: number = -1;
  private static handled: number = 0;
  private static ticking: boolean = false;

  // ---- 扩展侧 ----
  static start(context: common.Context): void {
    EngineControl.context = context;
    EngineControl.ensureDir(context);
    if (EngineControl.timer >= 0) {
      return;
    }
    EngineControl.timer = setInterval(() => {
      EngineControl.tick();
    }, TICK_MS);
    EngineControl.tick();
  }

  static stop(): void {
    if (EngineControl.timer >= 0) {
      clearInterval(EngineControl.timer);
      EngineControl.timer = -1;
    }
    EngineControl.handled = 0;
  }

  // inputStart 与 onCreate 拉起引擎前同步查一次：有暂停请求就不启动引擎，
  // 避免等下一次轮询的窗口里把刚释放的锁又抢回去
  static hasActiveRequest(context: common.Context): boolean {
    return EngineControl.readRequest(context) !== undefined;
  }

  private static async tick(): Promise<void> {
    const context: common.Context | undefined = EngineControl.context;
    if (context === undefined || EngineControl.ticking) {
      return;
    }
    EngineControl.ticking = true;
    try {
      const request: PauseRequest | undefined = EngineControl.readRequest(context);
      if (request !== undefined) {
        if (request.id !== EngineControl.handled) {
          await PrivacyManager.pauseEngine();
          EngineControl.handled = request.id;
          const ack: PauseAck = { id: request.id };
          EngineControl.writeJson(EngineControl.ackPath(context), ack);
          hilog.info(DOMAIN, TAG, 'engine paused for host request=%{public}d', request.id);
        }
        return;
      }
      if (EngineControl.handled !== 0) {
        EngineControl.handled = 0;
        EngineControl.removeIfExists(EngineControl.ackPath(context));
        await PrivacyManager.resumeEngine(context);
        hilog.info(DOMAIN, TAG, 'engine resumed after host file access');
      }
    } catch (error) {
      hilog.error(DOMAIN, TAG, 'engine control tick failed: %{public}s', `${error}`);
    } finally {
      EngineControl.ticking = false;
    }
  }

  // ---- 宿主侧 ----
  // 读写引擎自有文件（用户词库、常用语）的唯一入口：引擎可能在扩展进程里开着这些文件时，
  // 先让它 shutdown 再动手；协调不成又拿不到「锁已释放」的证据时直接拒绝，避免写坏用户词库。
  static async runPaused<T>(context: common.Context, task: () => Promise<T>): Promise<T> {
    // 锁探测是地面真相：false = 没人持有；true / undefined（旧版 .so 无导出）一律按可能占用处理
    const mayHold: boolean = EngineControl.userDictLocked(context) !== false;
    const id: number = Date.now();
    EngineControl.ensureDir(context);
    // 请求无条件先落盘：即使此刻没人占用，它也能挡住任务期间 inputStart 把引擎重新拉起来
    EngineControl.writeRequest(context, id);
    // 任务耗时超过请求有效期时，扩展会把引擎重新拉起来抢回文件，所以期间要持续续期
    const renew: number = setInterval(() => {
      EngineControl.writeRequest(context, id);
    }, REQUEST_RENEW_MS);
    try {
      if (mayHold) {
        // 引擎在跑时必须拿到回执；回执后一律复探锁，锁仍被占就拒绝执行
        const acked: boolean = await EngineControl.waitForAck(context, id, ACK_TIMEOUT);
        const locked: boolean | undefined = EngineControl.userDictLocked(context);
        if (!acked && locked !== false) {
          throw new Error('键盘输入法未能及时响应，请稍后重试');
        }
        if (locked === true) {
          throw new Error('键盘输入法仍在占用用户词库，请稍后重试');
        }
      }
      return await task();
    } finally {
      clearInterval(renew);
      EngineControl.removeIfExists(EngineControl.requestPath(context));
      EngineControl.removeIfExists(EngineControl.ackPath(context));
    }
  }

  private static async waitForAck(context: common.Context, id: number, timeout: number): Promise<boolean> {
    const deadline: number = Date.now() + timeout;
    while (Date.now() < deadline) {
      const ack: PauseAck | undefined = EngineControl.readJson<PauseAck>(EngineControl.ackPath(context));
      if (ack !== undefined && ack.id === id) {
        return true;
      }
      await new Promise<void>((resolve: () => void) => {
        setTimeout(resolve, ACK_POLL_MS);
      });
    }
    return false;
  }

  // undefined = 探测不了（旧版 .so 没有这个导出），此时按可能占用处理
  private static userDictLocked(context: common.Context): boolean | undefined {
    try {
      return yuyanrime.isUserDictLocked(RimeEngine.userDataDir(context));
    } catch (error) {
      hilog.error(DOMAIN, TAG, 'probe user dict lock failed: %{public}s', `${error}`);
      return undefined;
    }
  }

  // ---- 文件协议 ----
  private static writeRequest(context: common.Context, id: number): void {
    // 失效点必须按当前时间重算，续期才真的往后推：id 是请求首次落盘的时间戳，
    // 只用来让扩展识别「这条请求已经处理过」，拿它算期限会让每次续期写回同一个值。
    const request: PauseRequest = { id: id, expires: Date.now() + REQUEST_TTL };
    EngineControl.writeJson(EngineControl.requestPath(context), request);
  }

  private static readRequest(context: common.Context): PauseRequest | undefined {
    const request: PauseRequest | undefined =
      EngineControl.readJson<PauseRequest>(EngineControl.requestPath(context));
    if (request === undefined || typeof request.id !== 'number' || typeof request.expires !== 'number') {
      return undefined;
    }
    if (request.expires <= Date.now()) {
      EngineControl.removeIfExists(EngineControl.requestPath(context));
      return undefined;
    }
    return request;
  }

  private static dirPath(context: common.Context): string {
    return `${RimeEngine.appDir(context)}/${DIR_NAME}`;
  }

  private static requestPath(context: common.Context): string {
    return `${EngineControl.dirPath(context)}/${REQUEST_FILE}`;
  }

  private static ackPath(context: common.Context): string {
    return `${EngineControl.dirPath(context)}/${ACK_FILE}`;
  }

  private static ensureDir(context: common.Context): void {
    const dir: string = EngineControl.dirPath(context);
    if (EngineControl.exists(dir)) {
      return;
    }
    try {
      fs.mkdirSync(dir, true);
    } catch (error) {
      // 另一个进程同时建目录时 mkdirSync 会抛，目录在就行
      if (!EngineControl.exists(dir)) {
        hilog.error(DOMAIN, TAG, 'create engine ctl dir failed: %{public}s', `${error}`);
      }
    }
  }

  private static exists(path: string): boolean {
    try {
      return fs.accessSync(path);
    } catch (error) {
      return false;
    }
  }

  private static writeJson(path: string, value: Object): void {
    const temp: string = `${path}.tmp`;
    try {
      const file = fs.openSync(temp, fs.OpenMode.CREATE | fs.OpenMode.READ_WRITE | fs.OpenMode.TRUNC);
      try {
        fs.writeSync(file.fd, JSON.stringify(value));
      } finally {
        fs.closeSync(file);
      }
      // 读者按固定文件名取内容，先写临时文件再改名，避免读到写了一半的 JSON。
      // rename 本身是原子的，直接覆盖即可：先 unlink 会在两次调用之间留下「文件不存在」的
      // 窗口，扩展读到这个空档会把暂停请求当成已撤销，提前把引擎拉回来。
      try {
        fs.renameSync(temp, path);
      } catch (error) {
        // 个别文件系统覆盖已存在文件时 rename 会报 File exists（PrivacyMode 写共享目录时遇到过），
        // 退回先删后改名；rime/ctl 在应用级沙箱，正常不会走到这里
        EngineControl.removeIfExists(path);
        fs.renameSync(temp, path);
      }
    } catch (error) {
      hilog.error(DOMAIN, TAG, 'write %{public}s failed: %{public}s', path, `${error}`);
      EngineControl.removeIfExists(temp);
    }
  }

  private static readJson<T>(path: string): T | undefined {
    try {
      if (!EngineControl.exists(path)) {
        return undefined;
      }
      return JSON.parse(fs.readTextSync(path)) as T;
    } catch (error) {
      return undefined;
    }
  }

  private static removeIfExists(path: string): void {
    try {
      if (EngineControl.exists(path)) {
        fs.unlinkSync(path);
      }
    } catch (error) {
      hilog.error(DOMAIN, TAG, 'remove %{public}s failed: %{public}s', path, `${error}`);
    }
  }
}
