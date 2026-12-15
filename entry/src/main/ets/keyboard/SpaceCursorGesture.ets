import { Settings } from '../core/Settings';

const TOUCH_SLOP: number = 10;
const DWELL_MS: number = 120;
const START_INTERVAL_MS: number = 70;
const ACCEL_STEP_MS: number = 5;
const MIN_INTERVAL_MS: number = 35;

// 空格键滑动手势：横向位移超过阈值进入移光标态，按设定距离逐段移动；
// 滑到左右边缘停留片刻后自动连续移动，回退到内圈或抬手即停
export class SpaceCursorGesture {
  private onMove: (dir: number) => void;
  private enabled: boolean = false;
  private speed: number = Settings.DEFAULT_SWIPE_MOVE_CURSOR_SPEED;
  private active: boolean = false;
  private beginX: number = 0;
  private beginY: number = 0;
  private lastStepX: number = 0;
  private anchorX: number = 0;
  private edgeDir: number = 0;
  private edgeRunning: boolean = false;
  private edgeInterval: number = 0;
  private timer: number = -1;
  // 递增令牌让已入队但尚未执行的回调失效，避免取消后仍触发一次移动
  private generation: number = 0;

  constructor(onMove: (dir: number) => void) {
    this.onMove = onMove;
  }

  configure(enabled: boolean, speed: number): void {
    this.enabled = enabled;
    this.speed = speed > 0 ? speed : Settings.DEFAULT_SWIPE_MOVE_CURSOR_SPEED;
    if (!enabled) {
      this.cancel();
    }
  }

  isEnabled(): boolean {
    return this.enabled;
  }

  isActive(): boolean {
    return this.active;
  }

  // 按下空格键时记录起点；坐标与宽度都按键盘内容区计算
  begin(x: number, y: number): void {
    this.cancel();
    if (!this.enabled) {
      return;
    }
    this.beginX = x;
    this.beginY = y;
    this.lastStepX = x;
    this.anchorX = x;
  }

  // 返回 true 表示手势已进入移光标态，调用方不再按普通按键处理
  move(x: number, y: number, width: number, onEngage: () => void): boolean {
    if (!this.enabled) {
      return false;
    }
    if (!this.active) {
      const dx: number = Math.abs(x - this.beginX);
      const dy: number = Math.abs(y - this.beginY);
      if (dx < TOUCH_SLOP || dx * 1.5 < dy) {
        return false;
      }
      this.active = true;
      onEngage();
    }
    this.update(x, Math.max(width, 1));
    return true;
  }

  // 抬手/取消：返回是否处于移光标态，供调用方抑制空格上屏
  end(): boolean {
    const wasActive: boolean = this.active;
    this.cancel();
    return wasActive;
  }

  cancel(): void {
    this.cancelEdge();
    this.active = false;
    this.beginX = 0;
    this.beginY = 0;
    this.lastStepX = 0;
    this.anchorX = 0;
  }

  private update(x: number, width: number): void {
    this.anchorX = x;
    const wasOnEdge: boolean = this.edgeDir !== 0;
    this.updateEdge(x, width);
    // 离开边缘恢复手动跟随时把基准对齐当前位置，避免把边缘停留期间的位移一次性补发
    if (wasOnEdge && this.edgeDir === 0) {
      this.lastStepX = x;
    }
    if (!this.edgeRunning) {
      this.stepManual(x);
    }
  }

  private stepManual(x: number): void {
    const step: number = x - this.lastStepX;
    if (Math.abs(step) < this.speed) {
      return;
    }
    const dir: number = step < 0 ? -1 : 1;
    this.lastStepX = x;
    this.onMove(dir);
  }

  // 边缘区域带滞回：进入用 14% 宽度，退出要回到 24% 以内，避免边界抖动反复启停
  private updateEdge(x: number, width: number): void {
    const enterZone: number = Math.max(width * 0.14, 44);
    const exitZone: number = Math.max(width * 0.24, 80);
    const inLeft: boolean = this.edgeDir === -1 ? x <= exitZone : x <= enterZone;
    const inRight: boolean = this.edgeDir === 1 ? x >= width - exitZone : x >= width - enterZone;
    const newDir: number = inLeft ? -1 : inRight ? 1 : 0;
    if (newDir === 0) {
      if (this.edgeDir !== 0) {
        this.cancelEdge();
      }
      return;
    }
    if (newDir === this.edgeDir) {
      return;
    }
    this.cancelEdge();
    this.edgeDir = newDir;
    this.edgeInterval = START_INTERVAL_MS;
    this.scheduleTick(DWELL_MS);
  }

  private scheduleTick(delay: number): void {
    const gen: number = this.generation;
    if (this.timer >= 0) {
      clearTimeout(this.timer);
    }
    this.timer = setTimeout(() => {
      this.timer = -1;
      if (gen !== this.generation || this.edgeDir === 0) {
        return;
      }
      this.tick();
    }, delay);
  }

  private tick(): void {
    this.edgeRunning = true;
    this.lastStepX = this.anchorX;
    this.onMove(this.edgeDir);
    this.edgeInterval = Math.max(this.edgeInterval - ACCEL_STEP_MS, MIN_INTERVAL_MS);
    this.scheduleTick(this.edgeInterval);
  }

  private cancelEdge(): void {
    this.generation++;
    if (this.timer >= 0) {
      clearTimeout(this.timer);
      this.timer = -1;
    }
    this.edgeDir = 0;
    this.edgeRunning = false;
    this.edgeInterval = 0;
  }
}
