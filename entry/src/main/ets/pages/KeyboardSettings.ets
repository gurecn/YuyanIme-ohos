import { common } from '@kit.AbilityKit';
import { PageHeader } from '../components/PageHeader';
import { Settings } from '../core/Settings';
import { KeyHaptic } from '../keyboard/KeyHaptic';
import { KeySound, KeySoundEffect } from '../keyboard/KeySound';
import {
  ACCENT_COLOR, CARD_BG, DETAIL_COLOR, DIVIDER_COLOR, FIELD_BG, PAGE_BG, TITLE_COLOR, TRACK_COLOR
} from '../core/AppTheme';

// 键盘设置：按键音效、按键振动、候选词大小；另加按键气泡开关
@Entry
@Component
struct KeyboardSettings {
  @State keySoundOn: boolean = Settings.DEFAULT_KEY_PRESS_SOUND_ENABLE;
  @State keyPressSoundLevel: number = Settings.DEFAULT_KEY_PRESS_SOUND_LEVEL;
  @State vibrationOn: boolean = Settings.DEFAULT_KEY_PRESS_VIBRATION_ENABLE;
  @State vibrationLevel: number = Settings.DEFAULT_KEY_PRESS_VIBRATION_LEVEL;
  @State keyBubbleOn: boolean = false;
  @State fontSizeIndex: number = 2;
  @State spaceSwipeMoveCursor: boolean = true;
  @State swipeMoveCursorSpeed: number = Settings.DEFAULT_SWIPE_MOVE_CURSOR_SPEED;

  private fontSizes: number[] = Settings.CANDIDATE_FONT_SIZES;
  private fontSizeTitles: string[] = ['小', '偏小', '标准', '偏大', '大'];
  private vibrationTitles: string[] = ['跟随系统', '弱', '较弱', '适中', '较强', '强'];
  private keySound: KeySound = new KeySound();
  private keyHaptic: KeyHaptic = new KeyHaptic();

  aboutToAppear(): void {
    const context: common.Context = this.getUIContext().getHostContext() as common.Context;
    Settings.init(context);
    this.keySound.prepare(context);
    this.keyPressSoundLevel = Settings.getKeyPressSoundLevel();
    this.keySoundOn = Settings.getKeyPressSoundEnable();
    this.vibrationOn = Settings.getKeyPressVibrationEnable();
    this.vibrationLevel = Settings.getKeyPressVibrationLevel();
    this.keyBubbleOn = Settings.getKeyBubble();
    this.spaceSwipeMoveCursor = Settings.getSpaceSwipeMoveCursor();
    this.swipeMoveCursorSpeed = Settings.getSwipeMoveCursorSpeed();
    const index: number = this.fontSizes.indexOf(Settings.getCandidateFontSize());
    this.fontSizeIndex = index >= 0 ? index : this.fontSizes.indexOf(Settings.DEFAULT_CANDIDATE_FONT_SIZE);
  }

  build() {
    Column() {
      PageHeader({ title: '键盘设置', onBack: () => this.getUIContext().getRouter().back() })

      Scroll() {
        Column() {
          this.volumeBlock()
          this.vibrationBlock()
          this.bubbleBlock()
          this.fontSizeBlock()
          this.cursorBlock()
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

  private onKeySoundOn(isOn: boolean): void {
    this.keySoundOn = isOn;
    Settings.setKeyPressSoundEnable(isOn);
    if (isOn) {
      this.keySound.play(KeySoundEffect.Standard);
    }
  }

  private onKeyBubbleOn(isOn: boolean): void {
    this.keyBubbleOn = isOn;
    Settings.setKeyBubble(isOn);
  }

  private onSpaceSwipeMoveCursor(isOn: boolean): void {
    this.spaceSwipeMoveCursor = isOn;
    Settings.setSpaceSwipeMoveCursor(isOn);
  }

  private onSwipeMoveCursorSpeed(value: number, mode: SliderChangeMode): void {
    const speed: number = this.clamp(Math.round(value), Settings.SWIPE_MOVE_CURSOR_SPEED_MIN,
      Settings.SWIPE_MOVE_CURSOR_SPEED_MAX);
    this.swipeMoveCursorSpeed = speed;
    if (mode === SliderChangeMode.End || mode === SliderChangeMode.Click) {
      Settings.setSwipeMoveCursorSpeed(speed);
    }
  }

  // 拖动过程中只更新界面，松手后再落盘并试听，避免频繁写文件
  private onVolumeChange(value: number, mode: SliderChangeMode): void {
    const level: number = this.clamp(Math.round(value), Settings.KEY_PRESS_SOUND_LEVEL_MIN,
      Settings.KEY_PRESS_SOUND_LEVEL_MAX);
    this.keyPressSoundLevel = level;
    if (mode === SliderChangeMode.End || mode === SliderChangeMode.Click) {
      Settings.setKeyPressSoundLevel(level);
      this.keySound.play(KeySoundEffect.Standard);
    }
  }

  private onVibrationOn(isOn: boolean): void {
    this.vibrationOn = isOn;
    Settings.setKeyPressVibrationEnable(isOn);
    if (isOn) {
      this.keyHaptic.play();
    }
  }

  private onVibrationChange(value: number, mode: SliderChangeMode): void {
    const level: number = this.clamp(Math.round(value), Settings.KEY_PRESS_VIBRATION_LEVEL_MIN,
      Settings.KEY_PRESS_VIBRATION_LEVEL_MAX);
    this.vibrationLevel = level;
    if (mode === SliderChangeMode.End || mode === SliderChangeMode.Click) {
      Settings.setKeyPressVibrationLevel(level);
      this.keyHaptic.play();
    }
  }

  private onFontSizeChange(value: number, mode: SliderChangeMode): void {
    const index: number = this.clamp(Math.round(value), 0, this.fontSizes.length - 1);
    this.fontSizeIndex = index;
    if (mode === SliderChangeMode.End || mode === SliderChangeMode.Click) {
      Settings.setCandidateFontSize(this.fontSizes[index]);
    }
  }

  private clamp(value: number, min: number, max: number): number {
    return Math.max(min, Math.min(max, value));
  }

  @Builder
  volumeBlock() {
    Column() {
      Row() {
        Text('按键音量')
          .fontSize(16)
          .fontColor(TITLE_COLOR)
        Blank()
        Toggle({ type: ToggleType.Switch, isOn: this.keySoundOn })
          .selectedColor(ACCENT_COLOR)
          .onChange((isOn: boolean) => this.onKeySoundOn(isOn))
      }
      .width('100%')
      .height(54)
      .padding({ left: 16, right: 16 })

      this.rowDivider()

      Column() {
        Row({ space: 8 }) {
          Text('小').fontSize(12).fontColor(DETAIL_COLOR)
          Slider({
            value: this.keyPressSoundLevel,
            min: Settings.KEY_PRESS_SOUND_LEVEL_MIN,
            max: Settings.KEY_PRESS_SOUND_LEVEL_MAX,
            step: 1
          })
            .layoutWeight(1)
            .selectedColor(ACCENT_COLOR)
            .trackColor(TRACK_COLOR)
            .enabled(this.keySoundOn)
            .opacity(this.keySoundOn ? 1 : 0.4)
            .onChange((value: number, mode: SliderChangeMode) => this.onVolumeChange(value, mode))
          Text('大').fontSize(12).fontColor(DETAIL_COLOR)
        }
        .width('100%')
        .height(56)
        .padding({ left: 14, right: 14 })
        .backgroundColor(FIELD_BG)
        .borderRadius(5)
      }
      .width('100%')
      .padding({ left: 16, right: 16, bottom: 14 })
    }
    .width('100%')
    .backgroundColor(CARD_BG)
    .margin({ top: 10 })
  }

  @Builder
  vibrationBlock() {
    Column() {
      Row() {
        Text('按键振动')
          .fontSize(16)
          .fontColor(TITLE_COLOR)
        Blank()
        Toggle({ type: ToggleType.Switch, isOn: this.vibrationOn })
          .selectedColor(ACCENT_COLOR)
          .onChange((isOn: boolean) => this.onVibrationOn(isOn))
      }
      .width('100%')
      .height(54)
      .padding({ left: 16, right: 16 })

      this.rowDivider()

      Column() {
        Column() {
          Slider({
            value: this.vibrationLevel,
            min: Settings.KEY_PRESS_VIBRATION_LEVEL_MIN,
            max: Settings.KEY_PRESS_VIBRATION_LEVEL_MAX,
            step: 1
          })
            .width('100%')
            .selectedColor(ACCENT_COLOR)
            .trackColor(TRACK_COLOR)
            .enabled(this.vibrationOn)
            .opacity(this.vibrationOn ? 1 : 0.4)
            .onChange((value: number, mode: SliderChangeMode) => this.onVibrationChange(value, mode))
          Row() {
            ForEach(this.vibrationTitles, (title: string) => {
              Text(title).fontSize(12).fontColor(DETAIL_COLOR)
            }, (title: string) => title)
          }
          .width('100%')
          .justifyContent(FlexAlign.SpaceBetween)
          .margin({ top: 2 })
          .opacity(this.vibrationOn ? 1 : 0.4)
        }
        .width('100%')
        .padding({ left: 14, right: 14, top: 6, bottom: 10 })
        .backgroundColor(FIELD_BG)
        .borderRadius(5)
      }
      .width('100%')
      .padding({ left: 16, right: 16, bottom: 14 })
    }
    .width('100%')
    .backgroundColor(CARD_BG)
    .margin({ top: 10 })
  }

  @Builder
  bubbleBlock() {
    Column() {
      Row() {
        Text('按键气泡')
          .fontSize(16)
          .fontColor(TITLE_COLOR)
        Blank()
        Toggle({ type: ToggleType.Switch, isOn: this.keyBubbleOn })
          .selectedColor(ACCENT_COLOR)
          .onChange((isOn: boolean) => this.onKeyBubbleOn(isOn))
      }
      .width('100%')
      .height(54)
      .padding({ left: 16, right: 16 })
    }
    .width('100%')
    .backgroundColor(CARD_BG)
    .margin({ top: 10 })
  }

  @Builder
  fontSizeBlock() {
    Column() {
      Row() {
        Text('候选词大小')
          .fontSize(16)
          .fontColor(TITLE_COLOR)
        Blank()
        Text(this.fontSizeTitles[this.fontSizeIndex])
          .fontSize(14)
          .fontColor(DETAIL_COLOR)
      }
      .width('100%')
      .height(54)
      .padding({ left: 16, right: 16 })

      this.rowDivider()

      Column() {
        Row({ space: 8 }) {
          Text('小').fontSize(12).fontColor(DETAIL_COLOR)
          Slider({
            value: this.fontSizeIndex,
            min: 0,
            max: this.fontSizes.length - 1,
            step: 1
          })
            .layoutWeight(1)
            .selectedColor(ACCENT_COLOR)
            .trackColor(TRACK_COLOR)
            .onChange((value: number, mode: SliderChangeMode) => this.onFontSizeChange(value, mode))
          Text('大').fontSize(12).fontColor(DETAIL_COLOR)
        }
        .width('100%')
        .height(56)
        .padding({ left: 14, right: 14 })
        .backgroundColor(FIELD_BG)
        .borderRadius(5)
      }
      .width('100%')
      .padding({ left: 16, right: 16, bottom: 6 })

      // 用「语燕」预览当前候选词字号
      Text('语燕')
        .fontSize(this.fontSizes[this.fontSizeIndex])
        .fontColor(TITLE_COLOR)
        .width('100%')
        .height(56)
        .textAlign(TextAlign.Center)
    }
    .width('100%')
    .backgroundColor(CARD_BG)
    .margin({ top: 10 })
  }

  @Builder
  cursorBlock() {
    Column() {
      Row() {
        Text('滑动空格键移动光标')
          .fontSize(16)
          .fontColor(TITLE_COLOR)
        Blank()
        Toggle({ type: ToggleType.Switch, isOn: this.spaceSwipeMoveCursor })
          .selectedColor(ACCENT_COLOR)
          .onChange((isOn: boolean) => this.onSpaceSwipeMoveCursor(isOn))
      }
      .width('100%')
      .height(54)
      .padding({ left: 16, right: 16 })

      this.rowDivider()

      Row() {
        Text('触发移动光标所需距离')
          .fontSize(16)
          .fontColor(TITLE_COLOR)
        Blank()
        Text(`${this.swipeMoveCursorSpeed}`)
          .fontSize(14)
          .fontColor(DETAIL_COLOR)
      }
      .width('100%')
      .height(48)
      .padding({ left: 16, right: 16 })
      .opacity(this.spaceSwipeMoveCursor ? 1 : 0.4)

      Row({ space: 8 }) {
        Text('小').fontSize(12).fontColor(DETAIL_COLOR)
        Slider({
          value: this.swipeMoveCursorSpeed,
          min: Settings.SWIPE_MOVE_CURSOR_SPEED_MIN,
          max: Settings.SWIPE_MOVE_CURSOR_SPEED_MAX,
          step: 1
        })
          .layoutWeight(1)
          .selectedColor(ACCENT_COLOR)
          .trackColor(TRACK_COLOR)
          .enabled(this.spaceSwipeMoveCursor)
          .opacity(this.spaceSwipeMoveCursor ? 1 : 0.4)
          .onChange((value: number, mode: SliderChangeMode) => this.onSwipeMoveCursorSpeed(value, mode))
        Text('大').fontSize(12).fontColor(DETAIL_COLOR)
      }
      .width('100%')
      .height(44)
      .padding({ left: 16, right: 16 })
    }
    .width('100%')
    .backgroundColor(CARD_BG)
    .margin({ top: 10 })
  }

  @Builder
  rowDivider() {
    Divider()
      .strokeWidth(0.5)
      .color(DIVIDER_COLOR)
      .margin({ left: 16 })
  }
}
