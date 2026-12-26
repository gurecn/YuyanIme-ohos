import { common } from '@kit.AbilityKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import yuyanrime from 'libyuyanrime.so';
import { PrivacyManager } from './PrivacyMode';
import { RimeEngine } from './RimeEngine';

const DOMAIN: number = 0x3200;
const TAG: string = 'YYIRime';
const DIR_NAME: string = 'rime/ctl';
const HEARTBEAT_FILE: string = 'heartbeat.json';
const REQUEST_FILE: string = 'pause.json';
const ACK_FILE: string = 'paused.json';
// 扩展侧轮询：宿主写请求后最多等一个间隔就能把引擎收起来
const TICK_MS: number = 1000;
// 心跳只在引擎在跑时写，写满一个周期就够宿主判断「扩展进程活着」
const HEARTBEAT_MS: number = 10000;
const HEARTBEAT_TTL: number = 25000;
// 暂停请求的有效期：宿主进程中途退出时，扩展最迟在这里设定的时间后把引擎重新拉起
const REQUEST_TTL: number = 30000;
const REQUEST_RENEW_MS: number = 10000;
const ACK_TIMEOUT: number = 15000;
// 看起来没人占用时只多等一个轮询周期：够了就不必为一次没人持有的文件干等 15 秒
const GRACE_TIMEOUT: number = 2500;
const ACK_POLL_MS: number = 200;

interface Heartbeat {
  ts: number;
}

interface PauseRequest {
  id: number;
  expires: number;
}

interface PauseAck {
  id: number;
}

// 输入法扩展常驻，用户词库的 LevelDB 锁与会话同生命周期；宿主应用要直接读写这些文件，
// 必须先让扩展 shutdown —— 它会落盘待提交的用户词并释放锁。两个进程看不到对方的内存，
// 只共享应用级目录，于是用 rime/ctl 下的三份文件往返：
//   heartbeat.json 扩展心跳（仅引擎在跑时写）／pause.json 宿主的暂停请求／paused.json 扩展回执。
// 恢复不用宿主催：请求文件消失后扩展自己重新拉起引擎，兜底是下次 inputStart 的 enforce。
export class EngineControl {
  private static context: common.Context | undefined = undefined;
  private static timer: number = -1;
  private static handled: number = 0;
  private static ticking: boolean = false;
  private static beatAt: number = 0;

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
    const context: common.Context | undefined = EngineControl.context;
    if (context !== undefined) {
      EngineControl.removeIfExists(EngineControl.heartbeatPath(context));
    }
    EngineControl.handled = 0;
    EngineControl.beatAt = 0;
  }

  private static async tick(): Promise<void> {
    const context: common.Context | undefined = EngineControl.context;
    if (context === undefined || EngineControl.ticking) {
      return;
    }
    EngineControl.ticking = true;
    try {
      const now: number = Date.now();
      const heartbeat: string = EngineControl.heartbeatPath(context);
      const running: boolean = RimeEngine.isPrepared();
      if (running && now - EngineControl.beatAt >= HEARTBEAT_MS) {
        const beat: Heartbeat = { ts: now };
        EngineControl.writeJson(heartbeat, beat);
        EngineControl.beatAt = now;
      } else if (!running && EngineControl.handled === 0) {
        EngineControl.beatAt = 0;
        EngineControl.removeIfExists(heartbeat);
      }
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
    const mayHold: boolean = EngineControl.mayHoldEngineFiles(context);
    const id: number = Date.now();
    EngineControl.ensureDir(context);
    // 请求无条件先落盘：即使此刻没人占用，它也能挡住任务期间 inputStart 把引擎重新拉起来
    EngineControl.writeRequest(context, id);
    // 任务耗时超过请求有效期时，扩展会把引擎重新拉起来抢回文件，所以期间要持续续期
    const renew: number = setInterval(() => {
      EngineControl.writeRequest(context, id);
    }, REQUEST_RENEW_MS);
    try {
      // 引擎在跑时必须拿到回执；看起来没人占用时只等一个轮询周期，收不到就退回锁探测的结论
      const acked: boolean =
        await EngineControl.waitForAck(context, id, mayHold ? ACK_TIMEOUT : GRACE_TIMEOUT);
      const locked: boolean | undefined = EngineControl.userDictLocked(context);
      if (!acked && locked !== false) {
        throw new Error('键盘输入法未能及时响应，请稍后重试');
      }
      if (locked === true) {
        throw new Error('键盘输入法仍在占用用户词库，请稍后重试');
      }
      return await task();
    } finally {
      clearInterval(renew);
      EngineControl.removeIfExists(EngineControl.requestPath(context));
      EngineControl.removeIfExists(EngineControl.ackPath(context));
    }
  }

  // 心跳新鲜 = 扩展进程活着且引擎在跑；锁探测为真 = 用户词库确实被打开着。两者都不成立时
  // 没人持有这些文件（扩展进程被回收时锁会随进程释放），宿主可以直接读写。
  private static mayHoldEngineFiles(context: common.Context): boolean {
    const beat: Heartbeat | undefined = EngineControl.readJson<Heartbeat>(
      EngineControl.heartbeatPath(context));
    if (beat !== undefined && typeof beat.ts === 'number' && Date.now() - beat.ts < HEARTBEAT_TTL) {
      return true;
    }
    return EngineControl.userDictLocked(context) === true;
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

  // undefined = 探测不了（旧版 .so 没有这个导出），此时只信心跳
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
    const request: PauseRequest = { id: id, expires: id + REQUEST_TTL };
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

  private static heartbeatPath(context: common.Context): string {
    return `${EngineControl.dirPath(context)}/${HEARTBEAT_FILE}`;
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
      // 读者按固定文件名取内容，先写临时文件再改名，避免读到写了一半的 JSON
      EngineControl.removeIfExists(path);
      fs.renameSync(temp, path);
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
