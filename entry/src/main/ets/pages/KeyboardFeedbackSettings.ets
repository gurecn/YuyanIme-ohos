import { common } from '@kit.AbilityKit';
import { PageHeader } from '../components/PageHeader';
import {
  SettingsCard, SettingsDivider, SettingsSectionTitle, SettingsSliderRow, SettingsSwitchRow
} from '../components/SettingsUI';
import { Settings } from '../core/Settings';
import { KeyHaptic } from '../keyboard/KeyHaptic';
import { KeySound, KeySoundEffect } from '../keyboard/KeySound';
import { PAGE_BG } from '../core/AppTheme';

// 按键效果：按键音量与按键振动独立成页，试听/试振均在偏好落盘后触发
@Entry
@Component
struct KeyboardFeedbackSettings {
  @State keySoundOn: boolean = Settings.DEFAULT_KEY_PRESS_SOUND_ENABLE;
  @State keyPressSoundLevel: number = Settings.DEFAULT_KEY_PRESS_SOUND_LEVEL;
  @State vibrationOn: boolean = Settings.DEFAULT_KEY_PRESS_VIBRATION_ENABLE;
  @State vibrationLevel: number = Settings.DEFAULT_KEY_PRESS_VIBRATION_LEVEL;

  private soundTitles: string[] = ['小', '大'];
  private vibrationTitles: string[] = ['跟随系统', '弱', '较弱', '适中', '较强', '强'];
  private keySound: KeySound = new KeySound();
  private keyHaptic: KeyHaptic = new KeyHaptic();

  aboutToAppear(): void {
    const context: common.Context = this.getUIContext().getHostContext() as common.Context;
    Settings.init(context);
    this.keySound.prepare(context);
    this.keySoundOn = Settings.getKeyPressSoundEnable();
    this.keyPressSoundLevel = Settings.getKeyPressSoundLevel();
    this.vibrationOn = Settings.getKeyPressVibrationEnable();
    this.vibrationLevel = Settings.getKeyPressVibrationLevel();
  }

  private onKeySoundOn(isOn: boolean): void {
    const changed: boolean = this.keySoundOn !== isOn;
    this.keySoundOn = isOn;
    Settings.setKeyPressSoundEnable(isOn);
    if (isOn && changed) {
      this.keySound.play(KeySoundEffect.Standard);
    }
  }

  private onVolumePreview(value: number): void {
    this.keyPressSoundLevel = this.clamp(Math.round(value), Settings.KEY_PRESS_SOUND_LEVEL_MIN,
      Settings.KEY_PRESS_SOUND_LEVEL_MAX);
  }

  // 松手或重置时才写入偏好并试听，避免拖动过程中频繁写文件
  private onVolumeCommit(value: number): void {
    const level: number = this.clamp(Math.round(value), Settings.KEY_PRESS_SOUND_LEVEL_MIN,
      Settings.KEY_PRESS_SOUND_LEVEL_MAX);
    this.keyPressSoundLevel = level;
    Settings.setKeyPressSoundLevel(level);
    if (this.keySoundOn) {
      this.keySound.play(KeySoundEffect.Standard);
    }
  }

  private onVibrationOn(isOn: boolean): void {
    const changed: boolean = this.vibrationOn !== isOn;
    this.vibrationOn = isOn;
    Settings.setKeyPressVibrationEnable(isOn);
    if (isOn && changed) {
      this.keyHaptic.play();
    }
  }

  private onVibrationPreview(value: number): void {
    this.vibrationLevel = this.clamp(Math.round(value), Settings.KEY_PRESS_VIBRATION_LEVEL_MIN,
      Settings.KEY_PRESS_VIBRATION_LEVEL_MAX);
  }

  private onVibrationCommit(value: number): void {
    const level: number = this.clamp(Math.round(value), Settings.KEY_PRESS_VIBRATION_LEVEL_MIN,
      Settings.KEY_PRESS_VIBRATION_LEVEL_MAX);
    this.vibrationLevel = level;
    Settings.setKeyPressVibrationLevel(level);
    this.keyHaptic.play();
  }

  private clamp(value: number, min: number, max: number): number {
    return Math.max(min, Math.min(max, value));
  }

  build() {
    Column() {
      PageHeader({ title: '按键效果', onBack: () => this.getUIContext().getRouter().back() })

      Scroll() {
        Column() {
          SettingsSectionTitle({ title: '按键音量' })
          SettingsCard() {
            SettingsSwitchRow({
              title: '按键音量',
              isOn: this.keySoundOn,
              onToggle: (isOn: boolean) => this.onKeySoundOn(isOn),
              onReset: () => this.onKeySoundOn(Settings.DEFAULT_KEY_PRESS_SOUND_ENABLE)
            })
            SettingsDivider()
            SettingsSliderRow({
              title: '音量大小',
              min: Settings.KEY_PRESS_SOUND_LEVEL_MIN,
              max: Settings.KEY_PRESS_SOUND_LEVEL_MAX,
              step: 1,
              defaultValue: Settings.DEFAULT_KEY_PRESS_SOUND_LEVEL,
              tickLabels: this.soundTitles,
              value: this.keyPressSoundLevel,
              rowEnabled: this.keySoundOn,
              onPreviewValue: (value: number) => this.onVolumePreview(value),
              onCommit: (value: number) => this.onVolumeCommit(value),
              onReset: () => this.onVolumeCommit(Settings.DEFAULT_KEY_PRESS_SOUND_LEVEL)
            })
          }

          SettingsSectionTitle({ title: '按键振动' })
          SettingsCard() {
            SettingsSwitchRow({
              title: '按键振动',
              isOn: this.vibrationOn,
              onToggle: (isOn: boolean) => this.onVibrationOn(isOn),
              onReset: () => this.onVibrationOn(Settings.DEFAULT_KEY_PRESS_VIBRATION_ENABLE)
            })
            SettingsDivider()
            SettingsSliderRow({
              title: '振动强度',
              min: Settings.KEY_PRESS_VIBRATION_LEVEL_MIN,
              max: Settings.KEY_PRESS_VIBRATION_LEVEL_MAX,
              step: 1,
              defaultValue: Settings.DEFAULT_KEY_PRESS_VIBRATION_LEVEL,
              tickLabels: this.vibrationTitles,
              value: this.vibrationLevel,
              rowEnabled: this.vibrationOn,
              onPreviewValue: (value: number) => this.onVibrationPreview(value),
              onCommit: (value: number) => this.onVibrationCommit(value),
              onReset: () => this.onVibrationCommit(Settings.DEFAULT_KEY_PRESS_VIBRATION_LEVEL)
            })
          }
        }
        .width('100%')
        .padding({ bottom: 24 })
      }
      .layoutWeight(1)
      .scrollBar(BarState.Off)
      .align(Alignment.Top)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(PAGE_BG)
  }
}
