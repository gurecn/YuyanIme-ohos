import { common } from '@kit.AbilityKit';
import { PageHeader } from '../components/PageHeader';
import { Settings } from '../core/Settings';

const PAGE_BG: string = '#F5F5F5';
const CARD_BG: string = '#FFFFFF';
const TITLE_COLOR: string = '#131415';
const DISABLED_COLOR: string = '#B8B8B8';
const SECTION_COLOR: string = '#888888';
const DIVIDER_COLOR: string = '#E5E5E5';
const ARROW_COLOR: string = '#C7C7CC';
const SWITCH_COLOR: string = '#2891FF';

// 输入设置，条目对齐 iOS YYIInputSettingVC：繁体输出、中文联想、空格选择联想、双拼方案与提示、自动首字母大写、候选词 Emoji
@Entry
@Component
struct InputSettings {
  @State traditional: boolean = false;
  @State chineseThink: boolean = true;
  @State spaceThink: boolean = false;
  @State doubleSchema: string = Settings.DEFAULT_DOUBLE_SCHEMA;
  @State doubleMnemonic: boolean = true;
  @State autoShift: boolean = false;
  @State showEmoji: boolean = true;

  aboutToAppear(): void {
    Settings.init(this.getUIContext().getHostContext() as common.Context);
    this.traditional = Settings.getTraditional();
    this.chineseThink = Settings.getChineseThink();
    this.spaceThink = Settings.getSpaceThink();
    this.doubleSchema = Settings.getDoublePinyinSchema();
    this.doubleMnemonic = Settings.getDoublePinyinMnemonic();
    this.autoShift = Settings.getAutoShift();
    this.showEmoji = Settings.getShowEmoji();
  }

  // 双拼方案的候选项，顺序与 iOS 一致
  private schemaMenu(): MenuElement[] {
    return Settings.DOUBLE_SCHEMAS.map((schema: string): MenuElement => {
      return {
        value: Settings.doublePinyinDisplayName(schema),
        action: () => this.onDoubleSchema(schema)
      };
    });
  }

  private onChineseThink(isOn: boolean): void {
    this.chineseThink = isOn;
    Settings.setChineseThink(isOn);
    // 与 iOS 一致：关闭中文联想后，空格选择联想无从生效，一并关闭
    if (!isOn && this.spaceThink) {
      this.spaceThink = false;
      Settings.setSpaceThink(false);
    }
  }

  private onSpaceThink(isOn: boolean): void {
    if (!this.chineseThink) {
      return;
    }
    this.spaceThink = isOn;
    Settings.setSpaceThink(isOn);
  }

  build() {
    Column() {
      PageHeader({ title: '输入设置', onBack: () => this.getUIContext().getRouter().back() })

      Scroll() {
        Column() {
          this.sectionTitle('中文')
          Column() {
            this.switchRow('繁体输出', this.traditional, true,
              (isOn: boolean) => this.onTraditional(isOn))
            this.rowDivider()
            this.switchRow('中文联想', this.chineseThink, true,
              (isOn: boolean) => this.onChineseThink(isOn))
            this.rowDivider()
            this.switchRow('空格选择联想', this.spaceThink, this.chineseThink,
              (isOn: boolean) => this.onSpaceThink(isOn))
          }
          .width('100%')
          .backgroundColor(CARD_BG)

          this.sectionTitle('双拼')
          Column() {
            this.doubleSchemaRow()
            this.rowDivider()
            this.switchRow('双拼按键提示', this.doubleMnemonic, true,
              (isOn: boolean) => this.onDoubleMnemonic(isOn))
          }
          .width('100%')
          .backgroundColor(CARD_BG)

          this.sectionTitle('英文')
          Column() {
            this.switchRow('自动首字母大写', this.autoShift, true,
              (isOn: boolean) => this.onAutoShift(isOn))
          }
          .width('100%')
          .backgroundColor(CARD_BG)

          this.sectionTitle('表情')
          Column() {
            this.switchRow('候选词中显示Emoji表情', this.showEmoji, true,
              (isOn: boolean) => this.onShowEmoji(isOn))
          }
          .width('100%')
          .backgroundColor(CARD_BG)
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

  private onAutoShift(isOn: boolean): void {
    this.autoShift = isOn;
    Settings.setAutoShift(isOn);
  }

  private onDoubleSchema(schema: string): void {
    this.doubleSchema = schema;
    Settings.setDoublePinyinSchema(schema);
  }

  private onDoubleMnemonic(isOn: boolean): void {
    this.doubleMnemonic = isOn;
    Settings.setDoublePinyinMnemonic(isOn);
  }

  private onShowEmoji(isOn: boolean): void {
    this.showEmoji = isOn;
    Settings.setShowEmoji(isOn);
  }

  private onTraditional(isOn: boolean): void {
    this.traditional = isOn;
    Settings.setTraditional(isOn);
  }

  @Builder
  sectionTitle(title: string) {
    Text(title)
      .fontSize(12)
      .fontColor(SECTION_COLOR)
      .width('100%')
      .padding({ left: 16, top: 16, bottom: 8 })
  }

  // iOS 用动作面板选方案，这里用 bindMenu 弹同一份清单
  @Builder
  doubleSchemaRow() {
    Row() {
      Text('双拼方案')
        .fontSize(16)
        .fontColor(TITLE_COLOR)
      Blank()
      Text(Settings.doublePinyinDisplayName(this.doubleSchema))
        .fontSize(15)
        .fontColor(SECTION_COLOR)
      Text('›')
        .fontSize(20)
        .fontColor(ARROW_COLOR)
        .margin({ left: 6 })
    }
    .width('100%')
    .height(54)
    .padding({ left: 16, right: 16 })
    .bindMenu(this.schemaMenu())
  }

  @Builder
  switchRow(title: string, isOn: boolean, enabled: boolean, onChange: (isOn: boolean) => void) {
    Row() {
      Text(title)
        .fontSize(16)
        .fontColor(enabled ? TITLE_COLOR : DISABLED_COLOR)
      Blank()
      Toggle({ type: ToggleType.Switch, isOn: isOn })
        .selectedColor(SWITCH_COLOR)
        .enabled(enabled)
        .onChange((value: boolean) => onChange(value))
    }
    .width('100%')
    .height(54)
    .padding({ left: 16, right: 16 })
  }

  @Builder
  rowDivider() {
    Divider()
      .strokeWidth(0.5)
      .color(DIVIDER_COLOR)
      .margin({ left: 16 })
  }
}
