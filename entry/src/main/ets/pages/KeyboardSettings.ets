import { common } from '@kit.AbilityKit';
import { PageHeader } from '../components/PageHeader';
import { Settings } from '../core/Settings';

const PAGE_BG: string = '#F5F5F5';
const CARD_BG: string = '#FFFFFF';
const TITLE_COLOR: string = '#131415';
const SECTION_COLOR: string = '#888888';
const DIVIDER_COLOR: string = '#E5E5E5';
const TRACK_COLOR: string = '#E8E8E8';
const SWITCH_COLOR: string = '#2891FF';

// 键盘设置，条目对齐 iOS YYIKeyboardSetting：按键音量、候选词大小；另加按键气泡开关
@Entry
@Component
struct KeyboardSettings {
  @State keyVolumeOn: boolean = false;
  @State keyVolume: number = Settings.DEFAULT_KEY_VOLUME;
  @State keyBubbleOn: boolean = true;
  @State fontSizeIndex: number = 2;

  private fontSizes: number[] = Settings.CANDIDATE_FONT_SIZES;
  private fontSizeTitles: string[] = ['小', '偏小', '标准', '偏大', '大'];

  aboutToAppear(): void {
    Settings.init(this.getUIContext().getHostContext() as common.Context);
    this.keyVolumeOn = Settings.isKeyVolumeOn();
    this.keyVolume = Settings.getKeyVolume();
    this.keyBubbleOn = Settings.getKeyBubble();
    const index: number = this.fontSizes.indexOf(Settings.getCandidateFontSize());
    this.fontSizeIndex = index >= 0 ? index : this.fontSizes.indexOf(Settings.DEFAULT_CANDIDATE_FONT_SIZE);
  }

  build() {
    Column() {
      PageHeader({ title: '键盘设置', onBack: () => this.getUIContext().getRouter().back() })

      Scroll() {
        Column() {
          this.volumeBlock()
          this.bubbleBlock()
          this.fontSizeBlock()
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

  private onKeyVolumeOn(isOn: boolean): void {
    this.keyVolumeOn = isOn;
    Settings.setKeyVolumeOn(isOn);
  }

  private onKeyBubbleOn(isOn: boolean): void {
    this.keyBubbleOn = isOn;
    Settings.setKeyBubble(isOn);
  }

  // 拖动过程中只更新界面，松手后再落盘，避免频繁写文件
  private onVolumeChange(value: number, mode: SliderChangeMode): void {
    this.keyVolume = value;
    if (mode === SliderChangeMode.End || mode === SliderChangeMode.Click) {
      Settings.setKeyVolume(value);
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
        Toggle({ type: ToggleType.Switch, isOn: this.keyVolumeOn })
          .selectedColor(SWITCH_COLOR)
          .onChange((isOn: boolean) => this.onKeyVolumeOn(isOn))
      }
      .width('100%')
      .height(54)
      .padding({ left: 16, right: 16 })

      this.rowDivider()

      Row({ space: 8 }) {
        Text('小').fontSize(12).fontColor(SECTION_COLOR)
        Slider({ value: this.keyVolume, min: 0, max: 1, step: 0.01 })
          .layoutWeight(1)
          .selectedColor(SWITCH_COLOR)
          .trackColor(TRACK_COLOR)
          .enabled(this.keyVolumeOn)
          .opacity(this.keyVolumeOn ? 1 : 0.4)
          .onChange((value: number, mode: SliderChangeMode) => this.onVolumeChange(value, mode))
        Text('大').fontSize(12).fontColor(SECTION_COLOR)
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
  bubbleBlock() {
    Column() {
      Row() {
        Text('按键气泡')
          .fontSize(16)
          .fontColor(TITLE_COLOR)
        Blank()
        Toggle({ type: ToggleType.Switch, isOn: this.keyBubbleOn })
          .selectedColor(SWITCH_COLOR)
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
          .fontColor(SECTION_COLOR)
      }
      .width('100%')
      .height(54)
      .padding({ left: 16, right: 16 })

      this.rowDivider()

      Row({ space: 8 }) {
        Text('小').fontSize(12).fontColor(SECTION_COLOR)
        Slider({
          value: this.fontSizeIndex,
          min: 0,
          max: this.fontSizes.length - 1,
          step: 1
        })
          .layoutWeight(1)
          .selectedColor(SWITCH_COLOR)
          .trackColor(TRACK_COLOR)
          .onChange((value: number, mode: SliderChangeMode) => this.onFontSizeChange(value, mode))
        Text('大').fontSize(12).fontColor(SECTION_COLOR)
      }
      .width('100%')
      .height(44)
      .padding({ left: 16, right: 16 })

      // 与 iOS 一致：用「语燕」预览当前候选词字号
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
  rowDivider() {
    Divider()
      .strokeWidth(0.5)
      .color(DIVIDER_COLOR)
      .margin({ left: 16 })
  }
}
