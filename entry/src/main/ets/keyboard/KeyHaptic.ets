import { vibrator } from '@kit.SensorServiceKit';
import { Settings } from '../core/Settings';

const KEYBOARD_EFFECT_ID: string = 'haptic.effect.soft';
// 弱 / 较弱 / 适中 / 较强 / 强 五档强度与不支持预设效果时的时长兜底
const INTENSITIES: number[] = [25, 42, 60, 80, 100];
const DURATIONS: number[] = [12, 16, 20, 26, 34];

// 按键振动：开关关闭时不振动，开启后 1 跟随系统、2–6 五档渐强
export class KeyHaptic {
  private supported: boolean | undefined = undefined;

  private supportsPreset(): boolean {
    if (this.supported === undefined) {
      try {
        this.supported = vibrator.isSupportEffectSync(KEYBOARD_EFFECT_ID);
      } catch (error) {
        this.supported = false;
      }
    }
    return this.supported;
  }

  play(): void {
    if (!Settings.getKeyPressVibrationEnable()) {
      return;
    }
    const level: number = Settings.getKeyPressVibrationLevel();
    if (level <= 0) {
      return;
    }
    const attribute: vibrator.VibrateAttribute = { usage: 'touch' };
    let effect: vibrator.VibrateEffect;
    if (level === 1) {
      effect = this.supportsPreset()
        ? { type: 'preset', effectId: KEYBOARD_EFFECT_ID }
        : { type: 'time', duration: 15 };
    } else {
      const index: number = Math.max(0, Math.min(INTENSITIES.length - 1, level - 2));
      effect = this.supportsPreset()
        ? { type: 'preset', effectId: KEYBOARD_EFFECT_ID, intensity: INTENSITIES[index] }
        : { type: 'time', duration: DURATIONS[index] };
    }
    vibrator.startVibration(effect, attribute).catch(() => {});
  }
}
