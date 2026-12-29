import { common } from '@kit.AbilityKit';
import { PageHeader } from '../components/PageHeader';
import {
  SettingsCard, SettingsChoiceRow, SettingsDivider, SettingsPreviewBox, SettingsSectionTitle, SettingsSwitchRow
} from '../components/SettingsUI';
import { ChineseInputPreview } from '../components/previews/ChineseInputPreview';
import { DoublePinyinPreview } from '../components/previews/DoublePinyinPreview';
import { EmojiInputPreview } from '../components/previews/EmojiInputPreview';
import { EnglishInputPreview } from '../components/previews/EnglishInputPreview';
import { Settings } from '../core/Settings';
import { PAGE_BG } from '../core/AppTheme';

// 输入设置：中文（繁体输出、中文联想、中文联想显示时间、空格选择联想）、双拼（方案、按键提示）、
// 英文（拼写模式、英文单词自动追加空格）、表情（Emoji）
@Entry
@Component
struct InputSettings {
  @State traditional: boolean = false;
  @State extendedCharset: boolean = false;
  @State chineseThink: boolean = true;
  @State associationDate: boolean = true;
  @State spaceThink: boolean = false;
  @State doubleSchema: string = Settings.DEFAULT_DOUBLE_SCHEMA;
  @State doubleMnemonic: boolean = false;
  @State spellMode: boolean = true;
  @State spaceAuto: boolean = false;
  @State showEmoji: boolean = true;
  @State activePreview: string = '';
  @State previewTick: number = 0;

  aboutToAppear(): void {
    Settings.init(this.getUIContext().getHostContext() as common.Context);
    this.traditional = Settings.getTraditional();
    this.extendedCharset = Settings.getExtendedCharset();
    this.chineseThink = Settings.getChineseThink();
    this.associationDate = Settings.getAssociationDate();
    this.spaceThink = Settings.getSpaceThink();
    this.doubleSchema = Settings.getDoublePinyinSchema();
    this.doubleMnemonic = Settings.getDoublePinyinMnemonic();
    this.spellMode = Settings.getSpellMode();
    this.spaceAuto = Settings.getAbcSpaceAuto();
    this.showEmoji = Settings.getShowEmoji();
  }

  onPageHide(): void {
    this.activePreview = '';
  }

  // 同页预览互斥：只播放当前小分类的预览，其余归位到静止帧
  private activatePreview(id: string): void {
    this.activePreview = id;
    this.previewTick++;
  }

  // 双拼方案的候选项
  private schemaMenu(): MenuElement[] {
    return Settings.DOUBLE_SCHEMAS.map((schema: string): MenuElement => {
      return {
        value: Settings.doublePinyinDisplayName(schema),
        action: () => this.onDoubleSchema(schema)
      };
    });
  }

  private onTraditional(isOn: boolean): void {
    this.traditional = isOn;
    Settings.setTraditional(isOn);
    this.activatePreview('zh');
  }

  private onExtendedCharset(isOn: boolean): void {
    this.extendedCharset = isOn;
    Settings.setExtendedCharset(isOn);
  }

  private onChineseThink(isOn: boolean): void {
    this.chineseThink = isOn;
    Settings.setChineseThink(isOn);
    // 关闭中文联想后，空格选择联想无从生效，一并关闭
    if (!isOn && this.spaceThink) {
      this.spaceThink = false;
      Settings.setSpaceThink(false);
    }
    this.activatePreview('zh');
  }

  private onSpaceThink(isOn: boolean): void {
    if (!this.chineseThink) {
      return;
    }
    this.spaceThink = isOn;
    Settings.setSpaceThink(isOn);
    this.activatePreview('zh');
  }

  private onAssociationDate(isOn: boolean): void {
    this.associationDate = isOn;
    Settings.setAssociationDate(isOn);
    this.activatePreview('zh');
  }

  private onDoubleSchema(schema: string): void {
    this.doubleSchema = schema;
    Settings.setDoublePinyinSchema(schema);
    this.activatePreview('dp');
  }

  private onDoubleMnemonic(isOn: boolean): void {
    this.doubleMnemonic = isOn;
    Settings.setDoublePinyinMnemonic(isOn);
    this.activatePreview('dp');
  }

  private onSpellMode(isOn: boolean): void {
    this.spellMode = isOn;
    Settings.setSpellMode(isOn);
    this.activatePreview('en');
  }

  private onSpaceAuto(isOn: boolean): void {
    if (!this.spellMode) {
      return;
    }
    this.spaceAuto = isOn;
    Settings.setAbcSpaceAuto(isOn);
    this.activatePreview('en');
  }

  private onShowEmoji(isOn: boolean): void {
    this.showEmoji = isOn;
    Settings.setShowEmoji(isOn);
    this.activatePreview('emoji');
  }

  build() {
    Column() {
      PageHeader({ title: '输入设置', onBack: () => this.getUIContext().getRouter().back() })

      Scroll() {
        Column() {
          SettingsSectionTitle({ title: '中文' })
          SettingsCard() {
            SettingsPreviewBox() {
              ChineseInputPreview({
                active: this.activePreview === 'zh',
                trigger: this.previewTick,
                traditional: this.traditional,
                association: this.chineseThink,
                associationDate: this.associationDate,
                onRequestPlay: () => this.activatePreview('zh')
              })
            }
            SettingsDivider()
            SettingsSwitchRow({
              title: '繁体输出',
              isOn: this.traditional,
              onToggle: (isOn: boolean) => this.onTraditional(isOn),
              onReset: () => this.onTraditional(Settings.DEFAULT_TRADITIONAL)
            })
            SettingsDivider()
            SettingsSwitchRow({
              title: '生僻字',
              subtitle: '显示扩展区生僻字',
              isOn: this.extendedCharset,
              onToggle: (isOn: boolean) => this.onExtendedCharset(isOn),
              onReset: () => this.onExtendedCharset(Settings.DEFAULT_EXTENDED_CHARSET)
            })
            SettingsDivider()
            SettingsSwitchRow({
              title: '中文联想',
              isOn: this.chineseThink,
              onToggle: (isOn: boolean) => this.onChineseThink(isOn),
              onReset: () => this.onChineseThink(Settings.DEFAULT_CHINESE_THINK)
            })
            SettingsDivider()
            SettingsSwitchRow({
              title: '中文联想显示时间',
              isOn: this.associationDate,
              onToggle: (isOn: boolean) => this.onAssociationDate(isOn),
              onReset: () => this.onAssociationDate(Settings.DEFAULT_ASSOCIATION_DATE)
            })
            SettingsDivider()
            SettingsSwitchRow({
              title: '空格选择联想',
              isOn: this.spaceThink,
              rowEnabled: this.chineseThink,
              onToggle: (isOn: boolean) => this.onSpaceThink(isOn),
              onReset: () => this.onSpaceThink(Settings.DEFAULT_SPACE_THINK)
            })
          }

          SettingsSectionTitle({ title: '双拼' })
          SettingsCard() {
            SettingsPreviewBox() {
              DoublePinyinPreview({
                active: this.activePreview === 'dp',
                trigger: this.previewTick,
                schema: this.doubleSchema,
                showMnemonic: this.doubleMnemonic,
                onRequestPlay: () => this.activatePreview('dp')
              })
            }
            SettingsDivider()
            SettingsChoiceRow({
              title: '双拼方案',
              value: Settings.doublePinyinDisplayName(this.doubleSchema),
              menu: this.schemaMenu()
            })
            SettingsDivider()
            SettingsSwitchRow({
              title: '双拼按键提示',
              isOn: this.doubleMnemonic,
              onToggle: (isOn: boolean) => this.onDoubleMnemonic(isOn),
              onReset: () => this.onDoubleMnemonic(Settings.DEFAULT_DOUBLE_MNEMONIC)
            })
          }

          SettingsSectionTitle({ title: '英文' })
          SettingsCard() {
            SettingsPreviewBox() {
              EnglishInputPreview({
                active: this.activePreview === 'en',
                trigger: this.previewTick,
                completionEnabled: this.spellMode,
                spaceAuto: this.spaceAuto,
                onRequestPlay: () => this.activatePreview('en')
              })
            }
            SettingsDivider()
            SettingsSwitchRow({
              title: '拼写模式（单词自动补全）',
              isOn: this.spellMode,
              onToggle: (isOn: boolean) => this.onSpellMode(isOn),
              onReset: () => this.onSpellMode(Settings.DEFAULT_SPELL_MODE)
            })
            SettingsDivider()
            SettingsSwitchRow({
              title: '英文单词自动追加空格',
              isOn: this.spaceAuto,
              rowEnabled: this.spellMode,
              onToggle: (isOn: boolean) => this.onSpaceAuto(isOn),
              onReset: () => this.onSpaceAuto(Settings.DEFAULT_SPACE_AUTO)
            })
          }

          SettingsSectionTitle({ title: '表情' })
          SettingsCard() {
            SettingsPreviewBox() {
              EmojiInputPreview({
                active: this.activePreview === 'emoji',
                trigger: this.previewTick,
                showEmoji: this.showEmoji,
                onRequestPlay: () => this.activatePreview('emoji')
              })
            }
            SettingsDivider()
            SettingsSwitchRow({
              title: '候选词中显示Emoji表情',
              isOn: this.showEmoji,
              onToggle: (isOn: boolean) => this.onShowEmoji(isOn),
              onReset: () => this.onShowEmoji(Settings.DEFAULT_SHOW_EMOJI)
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
