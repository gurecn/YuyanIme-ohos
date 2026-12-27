import { common } from '@kit.AbilityKit';
import { picker } from '@kit.CoreFileKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { PageHeader } from '../components/PageHeader';
import {
  BackupCheckRow, BackupDivider, BackupFooter, BackupLoading, errorText, selectedModules, showAlert,
  showFullExperienceRequired, toggledSelection
} from '../components/BackupPage';
import { Settings } from '../core/Settings';
import {
  UserDataBackup, BackupInfo, BackupImportResult, BackupModuleCount
} from '../core/UserDataBackup';
import {
  ACCENT_COLOR, ARROW_COLOR, CARD_BG, DANGER_COLOR, DETAIL_COLOR, MUTED_COLOR, PAGE_BG, TITLE_COLOR
} from '../core/AppTheme';

const DOMAIN: number = 0x3200;
const TAG: string = 'YYIRime';

// 导入用户数据：选择 v2 zip 后勾选模块与导入方式，合并或覆盖写回本机
@Entry
@Component
struct ImportUserData {
  @State hasImport: boolean = false;
  @State availableIds: string[] = [];
  @State availableCounts: number[] = [];
  @State selected: boolean[] = [];
  @State overwrite: boolean = false;
  @State busy: boolean = false;
  @State loadingText: string = '';
  @State backupDetail: string = '';
  @State fullExperience: boolean = false;

  private tempZip: string = '';
  private didAutoPresent: boolean = false;

  aboutToAppear(): void {
    Settings.init(this.getUIContext().getHostContext() as common.Context);
    this.refreshFullExperience();
  }

  onPageShow(): void {
    this.refreshFullExperience();
    this.applySelectionGate();
    if (!this.didAutoPresent) {
      this.didAutoPresent = true;
      this.pickFile();
    }
  }

  aboutToDisappear(): void {
    this.releaseImport();
  }

  private context(): common.UIAbilityContext {
    return this.getUIContext().getHostContext() as common.UIAbilityContext;
  }

  private refreshFullExperience(): void {
    this.fullExperience = UserDataBackup.isFullExperience(this.context());
  }

  private applySelectionGate(): void {
    const next: boolean[] = [];
    for (let i = 0; i < this.availableIds.length; i++) {
      const allowed: boolean = this.isAllowed(this.availableIds[i]);
      next.push(i < this.selected.length && this.selected[i] && allowed);
    }
    this.selected = next;
  }

  private isAllowed(id: string): boolean {
    return this.fullExperience || !UserDataBackup.requiresFullExperience(id);
  }

  private rowDetail(id: string, count: number): string {
    const detail: string = `${UserDataBackup.moduleDetail(id)} · ${count} 项`;
    return this.isAllowed(id) ? detail : `${detail} · 需开启完整体验模式`;
  }

  private toggle(index: number): void {
    if (this.busy) {
      return;
    }
    const id: string = this.availableIds[index];
    if (!this.isAllowed(id)) {
      showFullExperienceRequired(this.getUIContext(), this.context());
      return;
    }
    this.selected = toggledSelection(this.selected, index);
  }

  private async pickFile(): Promise<void> {
    if (this.busy) {
      return;
    }
    let uris: string[] = [];
    try {
      const documentPicker = new picker.DocumentViewPicker(this.context());
      const options = new picker.DocumentSelectOptions();
      options.maxSelectNumber = 1;
      options.fileSuffixFilters = ['备份文件|.zip'];
      uris = await documentPicker.select(options);
    } catch (error) {
      showAlert(this.getUIContext(), '无法读取备份', errorText(error));
      return;
    }
    if (uris.length === 0) {
      return;
    }
    const tempPath: string = `${this.context().cacheDir}/yuyan_backup_select_${Date.now()}.zip`;
    this.busy = true;
    this.loadingText = '正在读取备份…';
    try {
      UserDataBackup.copyFile(uris[0], tempPath);
      const info: BackupInfo = await UserDataBackup.inspect(this.context(), tempPath);
      this.adopt(info, uris[0], tempPath);
    } catch (error) {
      hilog.error(DOMAIN, TAG, 'inspect backup failed: %{public}s', `${error}`);
      UserDataBackup.cleanup(tempPath);
      showAlert(this.getUIContext(), '无法读取备份', errorText(error));
    } finally {
      this.busy = false;
      this.loadingText = '';
    }
  }

  private adopt(info: BackupInfo, uri: string, tempPath: string): void {
    this.releaseImport();
    this.refreshFullExperience();
    this.tempZip = tempPath;
    this.backupDetail = `${this.fileNameOf(uri)} · ${info.metadata.packageName} ${info.metadata.versionName}`;
    const defaults: string[] = UserDataBackup.defaultModules(this.fullExperience);
    const ids: string[] = [];
    const counts: number[] = [];
    const selected: boolean[] = [];
    for (const item of info.counts) {
      ids.push(item.id);
      counts.push(item.count);
      selected.push(defaults.indexOf(item.id) >= 0);
    }
    this.availableIds = ids;
    this.availableCounts = counts;
    this.selected = selected;
    this.overwrite = false;
    this.hasImport = true;
  }

  private onImport(): void {
    if (this.busy) {
      return;
    }
    this.refreshFullExperience();
    this.applySelectionGate();
    if (!this.hasImport) {
      this.pickFile();
      return;
    }
    if (selectedModules(this.availableIds, this.selected).length === 0) {
      showAlert(this.getUIContext(), '请至少选择一项', '请勾选要导入的数据模块。');
      return;
    }
    if (this.overwrite) {
      this.getUIContext().showAlertDialog({
        title: '确认覆盖导入',
        message: '覆盖导入会先清空本机所选模块的原有数据，再写入备份内容，是否继续？',
        autoCancel: true,
        alignment: DialogAlignment.Center,
        primaryButton: {
          value: '取消',
          action: () => {
          }
        },
        secondaryButton: {
          value: '覆盖导入',
          fontColor: DANGER_COLOR,
          action: () => {
            this.performImport();
          }
        }
      });
      return;
    }
    this.performImport();
  }

  private async performImport(): Promise<void> {
    if (this.busy || this.tempZip.length === 0) {
      return;
    }
    const modules: string[] = selectedModules(this.availableIds, this.selected);
    this.busy = true;
    this.loadingText = UserDataBackup.needsEnginePause(modules) ? '正在暂停键盘输入法…' : '正在导入…';
    try {
      const result: BackupImportResult = await UserDataBackup.importFromCache(
        this.context(), this.tempZip, modules, this.overwrite, (text: string) => {
          this.loadingText = text;
        });
      this.releaseImport();
      showAlert(this.getUIContext(), '导入完成', this.successMessage(result.applied), () => {
        this.getUIContext().getRouter().back();
      });
    } catch (error) {
      hilog.error(DOMAIN, TAG, 'import backup failed: %{public}s', `${error}`);
      showAlert(this.getUIContext(), '导入失败', errorText(error));
    } finally {
      this.busy = false;
      this.loadingText = '';
    }
  }

  private successMessage(applied: BackupModuleCount[]): string {
    const parts: string[] = [];
    for (const item of applied) {
      parts.push(`${UserDataBackup.moduleLabel(item.id)} ${item.count} 项`);
    }
    return `已导入：${parts.join('、')}。\n所选数据已立即生效。`;
  }

  private releaseImport(): void {
    if (this.tempZip.length > 0) {
      UserDataBackup.cleanup(this.tempZip);
      this.tempZip = '';
    }
    this.hasImport = false;
    this.backupDetail = '';
    this.availableIds = [];
    this.availableCounts = [];
    this.selected = [];
    this.overwrite = false;
  }

  private fileNameOf(uri: string): string {
    const index: number = uri.lastIndexOf('/');
    const name: string = index >= 0 ? uri.substring(index + 1) : uri;
    try {
      return decodeURIComponent(name);
    } catch (error) {
      return name;
    }
  }

  private footerText(): string {
    const base: string = '设置、键盘布局、常用语与自造词在导入后立即生效。\n'
      + '常用语与自造词由键盘进程持有，导入时会先临时收起输入法引擎，完成后自动恢复。';
    if (this.fullExperience) {
      return base;
    }
    return '当前为「基础模式」，常用语、自造词与剪贴板历史暂不可用，点击灰显项可前往系统设置开启「完整体验模式」。\n'
      + base;
  }

  build() {
    Stack() {
      Column() {
        PageHeader({
          title: '导入用户数据',
          actionText: this.hasImport ? '导入' : '选择文件',
          actionEnabled: !this.busy,
          onAction: () => {
            this.onImport();
          },
          onBack: () => this.getUIContext().getRouter().back()
        })

        if (this.hasImport) {
          Scroll() {
            Column() {
              this.sectionTitle('选择要导入的模块')
              Column() {
                ForEach(this.availableIds, (id: string, index: number) => {
                  BackupCheckRow({
                    title: UserDataBackup.moduleLabel(id),
                    detail: this.rowDetail(id, this.availableCounts[index]),
                    selected: this.selected[index],
                    disabled: !this.isAllowed(id),
                    onTap: () => {
                      this.toggle(index);
                    }
                  })
                  if (index < this.availableIds.length - 1) {
                    BackupDivider()
                  }
                }, (id: string) => id)
              }
              .width('100%')
              .backgroundColor(CARD_BG)

              BackupFooter({ text: this.footerText() })

              this.sectionTitle('导入方式')
              Column() {
                BackupCheckRow({
                  title: '合并导入',
                  detail: '保留本机数据，只补充备份中的条目',
                  selected: !this.overwrite,
                  onTap: () => {
                    this.overwrite = false;
                  }
                })
                BackupDivider()
                BackupCheckRow({
                  title: '覆盖导入',
                  detail: '清空本机所选模块的原有数据后写入备份',
                  selected: this.overwrite,
                  onTap: () => {
                    this.overwrite = true;
                  }
                })
              }
              .width('100%')
              .backgroundColor(CARD_BG)

              BackupFooter({
                text: this.overwrite
                  ? '覆盖：清空本机所选模块的原有数据后写入备份。'
                  : '合并：保留本机数据，只补充备份中的条目。'
              })

              this.sectionTitle('备份文件')
              Column() {
                Row() {
                  Column({ space: 3 }) {
                    Text('重新选择备份文件')
                      .fontSize(16)
                      .fontColor(TITLE_COLOR)
                    Text(this.backupDetail)
                      .fontSize(12)
                      .fontColor(DETAIL_COLOR)
                      .maxLines(2)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                  }
                  .alignItems(HorizontalAlign.Start)
                  .layoutWeight(1)

                  Text('›')
                    .fontSize(20)
                    .fontColor(ARROW_COLOR)
                    .margin({ left: 8 })
                }
                .width('100%')
                .constraintSize({ minHeight: 60 })
                .padding({ left: 16, right: 12, top: 10, bottom: 10 })
                .onClick(() => {
                  this.pickFile();
                })
              }
              .width('100%')
              .backgroundColor(CARD_BG)
              .margin({ bottom: 24 })
            }
            .width('100%')
          }
          .layoutWeight(1)
          .scrollBar(BarState.Off)
          .align(Alignment.Top)
        } else {
          Column({ space: 10 }) {
            Text('选择备份文件')
              .fontSize(16)
              .fontWeight(FontWeight.Medium)
              .fontColor(TITLE_COLOR)
              .textAlign(TextAlign.Center)
            Text('请选择由语燕导出的 .zip 备份文件，\n导入前可选择模块与合并 / 覆盖方式。')
              .fontSize(13)
              .fontColor(DETAIL_COLOR)
              .lineHeight(20)
              .textAlign(TextAlign.Center)
            Button('选择备份文件')
              .fontSize(15)
              .fontColor(ACCENT_COLOR)
              .height(44)
              .constraintSize({ minWidth: 160 })
              .backgroundColor(CARD_BG)
              .margin({ top: 14 })
              .enabled(!this.busy)
              .onClick(() => {
                this.pickFile();
              })
          }
          .width('100%')
          .layoutWeight(1)
          .justifyContent(FlexAlign.Center)
          .padding({ left: 24, right: 24 })
        }
      }
      .width('100%')
      .height('100%')

      if (this.busy) {
        BackupLoading({ text: this.loadingText })
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(PAGE_BG)
  }

  @Builder
  sectionTitle(title: string) {
    Text(title)
      .fontSize(12)
      .fontColor(MUTED_COLOR)
      .width('100%')
      .padding({ left: 16, top: 20, bottom: 8 })
  }
}