import {
  ACCENT_COLOR, CARD_BG, DETAIL_COLOR, DIVIDER_COLOR, FIELD_BG, TITLE_COLOR, TRACK_COLOR
} from '../core/AppTheme';

// 设置页公共组件：与 docs/specs/settings-layout.md 的度量与控件规格保持一致

@Component
export struct SettingsSectionTitle {
  title: string = '';

  build() {
    Text(this.title)
      .fontSize(13)
      .fontColor(DETAIL_COLOR)
      .width('100%')
      .padding({ left: 28, right: 28, top: 18, bottom: 8 })
  }
}

@Component
export struct SettingsCard {
  @BuilderParam content: () => void = this.empty;

  @Builder
  empty() {
  }

  build() {
    Row() {
      Column() {
        this.content()
      }
      .width('100%')
      .backgroundColor(CARD_BG)
      .borderRadius(12)
      .clip(true)
    }
    .width('100%')
    .padding({ left: 12, right: 12 })
  }
}

@Component
export struct SettingsDivider {
  build() {
    Row() {
      Row()
        .width('100%')
        .height(0.5)
        .backgroundColor(DIVIDER_COLOR)
    }
    .width('100%')
    .padding({ left: 16, right: 16 })
  }
}

@Component
export struct SettingsSwitchRow {
  title: string = '';
  subtitle: string = '';
  @Prop @Watch('onIsOnChange') isOn: boolean = false;
  @Prop rowEnabled: boolean = true;
  // 依赖被拒绝时由页面递增该值，强制把开关拨回真实状态
  @Prop @Watch('onSyncSignal') syncSignal: number = 0;
  resetDefault: boolean = true;
  onToggle: (isOn: boolean) => void = () => {
  };
  onReset: () => void = () => {
  };
  // 禁用态下仍允许点击整行给出原因提示（如权限门禁）
  onDisabledTap: () => void = () => {
  };
  @State checked: boolean = false;

  aboutToAppear(): void {
    this.checked = this.isOn;
  }

  onIsOnChange(): void {
    this.checked = this.isOn;
  }

  onSyncSignal(): void {
    this.checked = this.isOn;
  }

  private showResetDialog(): void {
    this.getUIContext().showAlertDialog({
      title: this.title,
      message: '是否恢复默认设置？',
      autoCancel: true,
      alignment: DialogAlignment.Center,
      primaryButton: {
        value: '取消',
        action: () => {
        }
      },
      secondaryButton: {
        value: '重置',
        fontColor: ACCENT_COLOR,
        action: () => {
          this.onReset();
        }
      }
    });
  }

  build() {
    Row() {
      Column({ space: 2 }) {
        Text(this.title)
          .fontSize(16)
          .fontColor(TITLE_COLOR)
        if (this.subtitle.length > 0) {
          Text(this.subtitle)
            .fontSize(13)
            .fontColor(DETAIL_COLOR)
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      Toggle({ type: ToggleType.Switch, isOn: this.checked })
        .selectedColor(ACCENT_COLOR)
        .hitTestBehavior(this.rowEnabled ? HitTestMode.Default : HitTestMode.None)
        .margin({ left: 8 })
        .onChange((value: boolean) => {
          if (!this.rowEnabled) {
            return;
          }
          this.checked = value;
          this.onToggle(value);
        })
    }
    .width('100%')
    .constraintSize({ minHeight: 56 })
    .padding({ left: 16, right: 16, top: 12, bottom: 12 })
    .opacity(this.rowEnabled ? 1 : 0.45)
    .onClick(() => {
      if (!this.rowEnabled) {
        this.onDisabledTap();
      }
    })
    .gesture(LongPressGesture()
      .onAction(() => {
        if (this.rowEnabled && this.resetDefault) {
          this.showResetDialog();
        }
      }))
  }
}

@Component
export struct SettingsSliderRow {
  title: string = '';
  subtitle: string = '';
  unit: string = '';
  min: number = 0;
  max: number = 100;
  step: number = 1;
  // 小于 0 表示不提供恢复默认入口
  defaultValue: number = -1;
  tickLabels: string[] = [];
  @Prop @Watch('onValueChange') value: number = 0;
  @Prop rowEnabled: boolean = true;
  onPreviewStart: () => void = () => {
  };
  onPreviewValue: (value: number) => void = () => {
  };
  onCommit: (value: number) => void = () => {
  };
  onReset: () => void = () => {
  };
  @State current: number = 0;

  aboutToAppear(): void {
    this.current = this.clampValue(Math.round(this.value));
  }

  onValueChange(): void {
    this.current = this.clampValue(Math.round(this.value));
  }

  private clampValue(value: number): number {
    const clamped: number = Math.max(this.min, Math.min(this.max, value));
    if (this.step <= 1) {
      return clamped;
    }
    const snapped: number = Math.round((clamped - this.min) / this.step) * this.step + this.min;
    return Math.max(this.min, Math.min(this.max, snapped));
  }

  private handleChange(value: number, mode: SliderChangeMode): void {
    if (!this.rowEnabled) {
      return;
    }
    const next: number = this.clampValue(Math.round(value));
    this.current = next;
    if (mode === SliderChangeMode.Begin || mode === SliderChangeMode.Click) {
      this.onPreviewStart();
      this.onPreviewValue(next);
      if (mode === SliderChangeMode.Click) {
        this.onCommit(next);
      }
      return;
    }
    if (mode === SliderChangeMode.Moving) {
      this.onPreviewValue(next);
      return;
    }
    this.onPreviewValue(next);
    this.onCommit(next);
  }

  build() {
    Column() {
      Row() {
        Text(this.title)
          .fontSize(16)
          .fontColor(TITLE_COLOR)
        Blank()
        Text(`${this.current}${this.unit}`)
          .fontSize(14)
          .fontColor(DETAIL_COLOR)
          .margin({ left: 8 })
        if (this.defaultValue >= 0 && this.current !== this.defaultValue) {
          Text('重置')
            .fontSize(12)
            .fontColor(ACCENT_COLOR)
            .padding({ left: 8, right: 2, top: 2, bottom: 2 })
            .hitTestBehavior(this.rowEnabled ? HitTestMode.Default : HitTestMode.None)
            .onClick(() => {
              if (this.rowEnabled) {
                this.current = this.defaultValue;
                this.onReset();
              }
            })
        }
      }
      .width('100%')

      Slider({
        value: this.current,
        min: this.min,
        max: this.max,
        step: this.step,
        style: SliderStyle.OutSet
      })
        .width('100%')
        .selectedColor(ACCENT_COLOR)
        .trackColor(TRACK_COLOR)
        .margin({ top: 6 })
        .hitTestBehavior(this.rowEnabled ? HitTestMode.Default : HitTestMode.None)
        .onChange((value: number, mode: SliderChangeMode) => this.handleChange(value, mode))

      if (this.tickLabels.length > 0) {
        Row() {
          ForEach(this.tickLabels, (label: string) => {
            Text(label)
              .fontSize(12)
              .fontColor(DETAIL_COLOR)
          }, (label: string, index: number) => `${index}_${label}`)
        }
        .width('100%')
        .justifyContent(FlexAlign.SpaceBetween)
        .margin({ top: 2 })
      }
    }
    .width('100%')
    .constraintSize({ minHeight: 56 })
    .padding({ left: 16, right: 16, top: 12, bottom: 10 })
    .opacity(this.rowEnabled ? 1 : 0.45)
  }
}

@Component
export struct SettingsChipsRow {
  title: string = '';
  subtitle: string = '';
  labels: string[] = [];
  @Prop selectedIndex: number = 0;
  @Prop rowEnabled: boolean = true;
  onChange: (index: number) => void = () => {
  };

  build() {
    Column() {
      Column({ space: 2 }) {
        Text(this.title)
          .fontSize(16)
          .fontColor(TITLE_COLOR)
        if (this.subtitle.length > 0) {
          Text(this.subtitle)
            .fontSize(13)
            .fontColor(DETAIL_COLOR)
        }
      }
      .alignItems(HorizontalAlign.Start)
      .width('100%')

      Row({ space: 5 }) {
        ForEach(this.labels, (label: string, index: number) => {
          Text(label)
            .fontSize(13)
            .fontColor(index === this.selectedIndex ? '#FFFFFF' : TITLE_COLOR)
            .textAlign(TextAlign.Center)
            .maxLines(1)
            .padding({ left: 4, right: 4, top: 8, bottom: 8 })
            .layoutWeight(1)
            .backgroundColor(index === this.selectedIndex ? ACCENT_COLOR : FIELD_BG)
            .borderRadius(18)
            .hitTestBehavior(this.rowEnabled ? HitTestMode.Default : HitTestMode.None)
            .onClick(() => {
              if (this.rowEnabled && index !== this.selectedIndex) {
                this.onChange(index);
              }
            })
        }, (label: string, index: number) => `${index}_${label}`)
      }
      .width('100%')
      .margin({ top: 10 })
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 12, bottom: 12 })
    .opacity(this.rowEnabled ? 1 : 0.45)
  }
}

@Component
export struct SettingsChoiceRow {
  title: string = '';
  subtitle: string = '';
  value: string = '';
  @Prop rowEnabled: boolean = true;
  menu: MenuElement[] = [];

  build() {
    Row() {
      Column({ space: 2 }) {
        Text(this.title)
          .fontSize(16)
          .fontColor(TITLE_COLOR)
        if (this.subtitle.length > 0) {
          Text(this.subtitle)
            .fontSize(13)
            .fontColor(DETAIL_COLOR)
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      Text(this.value)
        .fontSize(14)
        .fontColor(DETAIL_COLOR)
        .maxLines(1)
        .margin({ left: 8 })
      Text('›')
        .fontSize(20)
        .fontColor(DETAIL_COLOR)
        .margin({ left: 4 })
    }
    .width('100%')
    .constraintSize({ minHeight: 56 })
    .padding({ left: 16, right: 12, top: 12, bottom: 12 })
    .opacity(this.rowEnabled ? 1 : 0.45)
    .enabled(this.rowEnabled)
    .bindMenu(this.menu)
  }
}

@Component
export struct SettingsNavRow {
  title: string = '';
  subtitle: string = '';
  value: string = '';
  onTap: () => void = () => {
  };

  build() {
    Row() {
      Column({ space: 2 }) {
        Text(this.title)
          .fontSize(16)
          .fontColor(TITLE_COLOR)
        if (this.subtitle.length > 0) {
          Text(this.subtitle)
            .fontSize(13)
            .fontColor(DETAIL_COLOR)
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      if (this.value.length > 0) {
        Text(this.value)
          .fontSize(14)
          .fontColor(DETAIL_COLOR)
          .maxLines(1)
          .margin({ left: 8 })
      }
      Text('›')
        .fontSize(20)
        .fontColor(DETAIL_COLOR)
        .margin({ left: 4 })
    }
    .width('100%')
    .constraintSize({ minHeight: 56 })
    .padding({ left: 16, right: 12, top: 12, bottom: 12 })
    .onClick(() => this.onTap())
  }
}

@Component
export struct SettingsFootnote {
  text: string = '';
  leftPadding: number = 28;

  build() {
    Text(this.text)
      .fontSize(12)
      .fontColor(DETAIL_COLOR)
      .lineHeight(18)
      .width('100%')
      .padding({ left: this.leftPadding, right: this.leftPadding, top: 10 })
  }
}

@Component
export struct SettingsPreviewBox {
  @BuilderParam content: () => void = this.empty;

  @Builder
  empty() {
  }

  build() {
    Column() {
      this.content()
    }
    .width('100%')
    .padding(12)
  }
}

@Component
export struct SettingsAppHeader {
  name: string = '';
  version: string = '';

  build() {
    Column() {
      Image($r('app.media.logo'))
        .width(76)
        .height(76)
        .borderRadius(18)
        .objectFit(ImageFit.Contain)
      Text(this.name)
        .fontSize(18)
        .fontWeight(FontWeight.Medium)
        .fontColor(TITLE_COLOR)
        .margin({ top: 8 })
      Text(this.version)
        .fontSize(13)
        .fontColor(DETAIL_COLOR)
        .margin({ top: 4 })
    }
    .width('100%')
    .padding({ top: 28, bottom: 6 })
  }
}
