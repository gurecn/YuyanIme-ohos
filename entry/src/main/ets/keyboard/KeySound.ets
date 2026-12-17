import { common } from '@kit.AbilityKit';
import { audio } from '@kit.AudioKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { media } from '@kit.MediaKit';
import { Settings } from '../core/Settings';

const DOMAIN: number = 0x3200;
const TAG: string = 'YYIRime';
const SOUND_FILES: string[] = [
  'sound/keypress_standard.wav',
  'sound/keypress_space.wav',
  'sound/keypress_delete.wav',
  'sound/keypress_return.wav'
];
// 键盘连续快速按键时允许叠加的短音流数量
const MAX_STREAMS: number = 4;

export enum KeySoundEffect {
  Standard = 0,
  Space = 1,
  Delete = 2,
  Return = 3
}

// 按键音效：开关由 key_press_sound_enable 控制，音量按 key_press_sound_level / 100 线性映射
export class KeySound {
  private pool: media.SoundPool | undefined = undefined;
  private soundIds: number[] = [];
  private loading: boolean = false;

  // 键盘页面出现时预加载，首次按键即可出声
  prepare(context: common.Context): void {
    if (this.pool !== undefined || this.loading) {
      return;
    }
    this.loading = true;
    this.load(context)
      .then((soundIds: number[]) => {
        this.soundIds = soundIds;
      })
      .catch((error: BusinessError) => {
        this.loading = false;
        hilog.error(DOMAIN, TAG, 'key sound load failed: %{public}s', error.message);
      });
  }

  private async load(context: common.Context): Promise<number[]> {
    const rendererInfo: audio.AudioRendererInfo = {
      usage: audio.StreamUsage.STREAM_USAGE_MUSIC,
      rendererFlags: 1
    };
    const pool: media.SoundPool = await media.createSoundPool(MAX_STREAMS, rendererInfo);
    this.pool = pool;
    const soundIds: number[] = [];
    for (const file of SOUND_FILES) {
      const fd = context.resourceManager.getRawFdSync(file);
      soundIds.push(await pool.load(fd.fd, fd.offset, fd.length));
    }
    return soundIds;
  }

  play(effect: KeySoundEffect = KeySoundEffect.Standard): void {
    if (!Settings.getKeyPressSoundEnable()) {
      return;
    }
    const level: number = Settings.getKeyPressSoundLevel();
    if (level <= 0) {
      return;
    }
    if (this.pool === undefined || effect >= this.soundIds.length || this.soundIds[effect] <= 0) {
      return;
    }
    const volume: number = level / 100;
    const params: media.PlayParameters = {
      loop: 0,
      leftVolume: volume,
      rightVolume: volume
    };
    this.pool.play(this.soundIds[effect], params).catch((error: BusinessError) => {
      hilog.warn(DOMAIN, TAG, 'key sound play failed: %{public}s', error.message);
    });
  }
}
