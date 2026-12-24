import { common } from '@kit.AbilityKit';
import { PageHeader } from '../components/PageHeader';
import {
  SettingsCard, SettingsChipsRow, SettingsDivider, SettingsPreviewBox, SettingsSectionTitle, SettingsSliderRow,
  SettingsSwitchRow
} from '../components/SettingsUI';
import { CandidatePreview } from '../components/previews/CandidatePreview';
import { InputAssistPreview } from '../components/previews/InputAssistPreview';
import { KeyPressPreview } from '../components/previews/KeyPressPreview';
import { Lx17LayoutPreview } from '../components/previews/Lx17LayoutPreview';
import { Settings } from '../core/Settings';
import { PAGE_BG } from '../core/AppTheme';

// 键盘设置：候选词大小、按键气泡与长按灵敏度、空格滑动移光标、乱序17拼音选择；按键音效与振动在独立的「按键效果」页
@Entry
@Component
struct KeyboardSettings {
  @State keyBubbleOn: boolean = false;
  @State longPressTimeout: number = Settings.DEFAULT_LONG_PRESS_TIMEOUT;
  @State fontSizeIndex: number = 2;
  @State spaceSwipeMoveCursor: boolean = true;
  @State swipeMoveCursorSpeed: number = Settings.DEFAULT_SWIPE_MOVE_CURSOR_SPEED;
  @State lx17WithLeftPrefix: boolean = true;
  @State keyPressScenario: string = 'all';
  @State activePreview: string = '';
  @State previewTick: number = 0;

  private fontSizes: number[] = Settings.CANDIDATE_FONT_SIZES;
  private fontSizeTitles: string[] = ['小', '偏小', '标准', '偏大', '大'];

  aboutToAppear(): void {
    const context: common.Context = this.getUIContext().getHostContext() as common.Context;
    Settings.init(context);
    this.keyBubbleOn = Settings.getKeyBubble();
    this.longPressTimeout = Settings.getLongPressTimeout();
    this.spaceSwipeMoveCursor = Settings.getSpaceSwipeMoveCursor();
    this.swipeMoveCursorSpeed = Settings.getSwipeMoveCursorSpeed();
    this.lx17WithLeftPrefix = Settings.getLx17WithLeftPrefix();
    const index: number = this.fontSizes.indexOf(Settings.getCandidateFontSize());
    this.fontSizeIndex = index >= 0 ? index : this.fontSizes.indexOf(Settings.DEFAULT_CANDIDATE_FONT_SIZE);
  }

  onPageHide(): void {
    this.activePreview = '';
  }

  // 同页预览互斥：只播放当前小分类的预览
  private activatePreview(id: string): void {
    this.activePreview = id;
    this.previewTick++;
  }

  private onFontSizeChange(index: number): void {
    const next: number = this.clamp(index, 0, this.fontSizes.length - 1);
    this.fontSizeIndex = next;
    Settings.setCandidateFontSize(this.fontSizes[next]);
    this.activatePreview('candidate');
  }

  private onKeyBubbleOn(isOn: boolean): void {
    this.keyBubbleOn = isOn;
    Settings.setKeyBubble(isOn);
    this.keyPressScenario = 'tap';
    this.activatePreview('key');
  }

  private onLongPressPreviewStart(): void {
    this.keyPressScenario = 'long';
    this.activatePreview('key');
  }

  private onLongPressPreview(value: number): void {
    this.longPressTimeout = this.clamp(Math.round(value), Settings.LONG_PRESS_TIMEOUT_MIN,
      Settings.LONG_PRESS_TIMEOUT_MAX);
  }

  // 拖动过程中只更新界面预览，松手后再落盘
  private onLongPressCommit(value: number): void {
    const timeout: number = this.clamp(Math.round(value), Settings.LONG_PRESS_TIMEOUT_MIN,
      Settings.LONG_PRESS_TIMEOUT_MAX);
    this.longPressTimeout = timeout;
    Settings.setLongPressTimeout(timeout);
  }

  private onLongPressReset(): void {
    this.onLongPressCommit(Settings.DEFAULT_LONG_PRESS_TIMEOUT);
    this.keyPressScenario = 'long';
    this.activatePreview('key');
  }

  private onLx17LeftPrefix(isOn: boolean): void {
    this.lx17WithLeftPrefix = isOn;
    Settings.setLx17WithLeftPrefix(isOn);
    this.activatePreview('layout');
  }

  private onSpaceSwipeMoveCursor(isOn: boolean): void {
    this.spaceSwipeMoveCursor = isOn;
    Settings.setSpaceSwipeMoveCursor(isOn);
    this.activatePreview('assist');
  }

  private onSwipeMoveCursorPreview(value: number): void {
    this.swipeMoveCursorSpeed = this.clamp(Math.round(value), Settings.SWIPE_MOVE_CURSOR_SPEED_MIN,
      Settings.SWIPE_MOVE_CURSOR_SPEED_MAX);
  }

  // 拖动过程中只更新界面预览，松手后再落盘
  private onSwipeMoveCursorCommit(value: number): void {
    const speed: number = this.clamp(Math.round(value), Settings.SWIPE_MOVE_CURSOR_SPEED_MIN,
      Settings.SWIPE_MOVE_CURSOR_SPEED_MAX);
    this.swipeMoveCursorSpeed = speed;
    Settings.setSwipeMoveCursorSpeed(speed);
  }

  private onSwipeMoveCursorReset(): void {
    this.onSwipeMoveCursorCommit(Settings.DEFAULT_SWIPE_MOVE_CURSOR_SPEED);
    this.activatePreview('assist');
  }

  private clamp(value: number, min: number, max: number): number {
    return Math.max(min, Math.min(max, value));
  }

  build() {
    Column() {
      PageHeader({ title: '键盘设置', onBack: () => this.getUIContext().getRouter().back() })

      Scroll() {
        Column() {
          SettingsSectionTitle({ title: '候选词' })
          SettingsCard() {
            SettingsPreviewBox() {
              CandidatePreview({
                active: this.activePreview === 'candidate',
                trigger: this.previewTick,
                candidateSizeDp: this.fontSizes[this.fontSizeIndex],
                onRequestPlay: () => this.activatePreview('candidate')
              })
            }
            SettingsDivider()
            SettingsChipsRow({
              title: '候选词大小',
              labels: this.fontSizeTitles,
              selectedIndex: this.fontSizeIndex,
              onChange: (index: number) => this.onFontSizeChange(index)
            })
          }

          SettingsSectionTitle({ title: '按键' })
          SettingsCard() {
            SettingsPreviewBox() {
              KeyPressPreview({
                active: this.activePreview === 'key',
                trigger: this.previewTick,
                balloonShow: this.keyBubbleOn,
                scenario: this.keyPressScenario,
                longPressTimeout: this.longPressTimeout,
                onRequestPlay: () => this.activatePreview('key')
              })
            }
            SettingsDivider()
            SettingsSwitchRow({
              title: '按键气泡',
              isOn: this.keyBubbleOn,
              onToggle: (isOn: boolean) => this.onKeyBubbleOn(isOn),
              onReset: () => this.onKeyBubbleOn(Settings.DEFAULT_KEY_BUBBLE)
            })
            SettingsDivider()
            SettingsSliderRow({
              title: '按键长按灵敏度',
              unit: ' 毫秒',
              min: Settings.LONG_PRESS_TIMEOUT_MIN,
              max: Settings.LONG_PRESS_TIMEOUT_MAX,
              step: 50,
              defaultValue: Settings.DEFAULT_LONG_PRESS_TIMEOUT,
              value: this.longPressTimeout,
              onPreviewStart: () => this.onLongPressPreviewStart(),
              onPreviewValue: (value: number) => this.onLongPressPreview(value),
              onCommit: (value: number) => this.onLongPressCommit(value),
              onReset: () => this.onLongPressReset()
            })
          }

          SettingsSectionTitle({ title: '输入辅助' })
          SettingsCard() {
            SettingsPreviewBox() {
              InputAssistPreview({
                active: this.activePreview === 'assist',
                trigger: this.previewTick,
                spaceSwipeEnabled: this.spaceSwipeMoveCursor,
                swipeSpeed: this.swipeMoveCursorSpeed,
                onRequestPlay: () => this.activatePreview('assist')
              })
            }
            SettingsDivider()
            SettingsSwitchRow({
              title: '滑动空格键移动光标',
              isOn: this.spaceSwipeMoveCursor,
              onToggle: (isOn: boolean) => this.onSpaceSwipeMoveCursor(isOn),
              onReset: () => this.onSpaceSwipeMoveCursor(Settings.DEFAULT_SPACE_SWIPE_MOVE_CURSOR)
            })
            SettingsDivider()
            SettingsSliderRow({
              title: '触发移动光标所需距离',
              unit: ' vp',
              min: Settings.SWIPE_MOVE_CURSOR_SPEED_MIN,
              max: Settings.SWIPE_MOVE_CURSOR_SPEED_MAX,
              step: 1,
              defaultValue: Settings.DEFAULT_SWIPE_MOVE_CURSOR_SPEED,
              value: this.swipeMoveCursorSpeed,
              rowEnabled: this.spaceSwipeMoveCursor,
              onPreviewStart: () => this.activatePreview('assist'),
              onPreviewValue: (value: number) => this.onSwipeMoveCursorPreview(value),
              onCommit: (value: number) => this.onSwipeMoveCursorCommit(value),
              onReset: () => this.onSwipeMoveCursorReset()
            })
          }

          SettingsSectionTitle({ title: '键盘布局' })
          SettingsCard() {
            SettingsPreviewBox() {
              Lx17LayoutPreview({
                active: this.activePreview === 'layout',
                trigger: this.previewTick,
                leftPrefix: this.lx17WithLeftPrefix,
                onRequestPlay: () => this.activatePreview('layout')
              })
            }
            SettingsDivider()
            SettingsSwitchRow({
              title: '乱序17键盘显示拼音选择',
              isOn: this.lx17WithLeftPrefix,
              onToggle: (isOn: boolean) => this.onLx17LeftPrefix(isOn),
              onReset: () => this.onLx17LeftPrefix(Settings.DEFAULT_LX17_LEFT_PREFIX)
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
