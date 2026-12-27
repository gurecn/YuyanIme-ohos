import { common } from '@kit.AbilityKit';
import { picker } from '@kit.CoreFileKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { PageHeader } from '../components/PageHeader';
import {
  BackupCheckRow, BackupDivider, BackupFooter, BackupLoading, errorText, selectedModules, showAlert,
  showFullExperienceRequired, showToast, toggledSelection
} from '../components/BackupPage';
import { Settings } from '../core/Settings';
import { UserDataBackup, BackupExportResult } from '../core/UserDataBackup';
import { CARD_BG, PAGE_BG } from '../core/AppTheme';

const DOMAIN: number = 0x3200;
const TAG: string = 'YYIRime';

// 导出用户数据：勾选模块后打包成 v2 zip，再交给系统文件选择器保存
@Entry
@Component
struct ExportUserData {
  @State selected: boolean[] = [];
  @State busy: boolean = false;
  @State busyText: string = '正在打包…';
  @State fullExperience: boolean = false;

  private readonly moduleIds: string[] = UserDataBackup.allModules();
  private tempZip: string = '';

  aboutToAppear(): void {
    Settings.init(this.getUIContext().getHostContext() as common.Context);
    this.syncFullExperience(true);
  }

  onPageShow(): void {
    this.syncFullExperience(false);
  }

  aboutToDisappear(): void {
    this.cleanupTemp();
  }

  private syncFullExperience(resetDefaults: boolean): void {
    const full: boolean = UserDataBackup.isFullExperience(this.context());
    this.fullExperience = full;
    const next: boolean[] = [];
    if (resetDefaults) {
      const defaults: string[] = UserDataBackup.defaultModules(full);
      for (const id of this.moduleIds) {
        next.push(defaults.indexOf(id) >= 0);
      }
    } else {
      for (let i = 0; i < this.moduleIds.length; i++) {
        const allowed: boolean = full || !UserDataBackup.requiresFullExperience(this.moduleIds[i]);
        next.push(i < this.selected.length && this.selected[i] && allowed);
      }
    }
    this.selected = next;
  }

  private context(): common.UIAbilityContext {
    return this.getUIContext().getHostContext() as common.UIAbilityContext;
  }

  private isAllowed(id: string): boolean {
    return this.fullExperience || !UserDataBackup.requiresFullExperience(id);
  }

  private rowDetail(id: string): string {
    const detail: string = UserDataBackup.moduleDetail(id);
    return this.isAllowed(id) ? detail : `${detail} · 需开启完整体验模式`;
  }

  private toggle(index: number): void {
    if (this.busy) {
      return;
    }
    const id: string = this.moduleIds[index];
    if (!this.isAllowed(id)) {
      showFullExperienceRequired(this.getUIContext(), this.context());
      return;
    }
    this.selected = toggledSelection(this.selected, index);
  }

  private async onExport(): Promise<void> {
    if (this.busy) {
      return;
    }
    const modules: string[] = selectedModules(this.moduleIds, this.selected);
    if (modules.length === 0) {
      showAlert(this.getUIContext(), '请至少选择一项');
      return;
    }
    this.busy = true;
    this.busyText = UserDataBackup.needsEnginePause(modules) ? '正在暂停键盘输入法…' : '正在打包…';
    try {
      const result: BackupExportResult = await UserDataBackup.exportToCache(this.context(), modules,
        (text: string) => {
          this.busyText = text;
        });
      this.tempZip = result.zipPath;
      const documentPicker = new picker.DocumentViewPicker(this.context());
      const options = new picker.DocumentSaveOptions();
      options.newFileNames = [result.fileName];
      options.fileSuffixChoices = ['备份文件|.zip'];
      const uris: string[] = await documentPicker.save(options);
      if (uris.length === 0) {
        return;
      }
      UserDataBackup.copyFile(result.zipPath, uris[0]);
      showToast(this.getUIContext(), '导出成功');
    } catch (error) {
      hilog.error(DOMAIN, TAG, 'export user data failed: %{public}s', `${error}`);
      showAlert(this.getUIContext(), '导出失败', errorText(error));
    } finally {
      this.cleanupTemp();
      this.busy = false;
    }
  }

  private cleanupTemp(): void {
    if (this.tempZip.length > 0) {
      UserDataBackup.cleanup(this.tempZip);
      this.tempZip = '';
    }
  }

  private footerText(): string {
    const base: string = '系统词库、opencc 与应用资源不会打包进备份。\n'
      + '常用语与自造词由键盘进程持有，导出时会先临时收起输入法引擎，完成后自动恢复。';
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
          title: '导出用户数据',
          actionText: '导出',
          actionEnabled: !this.busy,
          onAction: () => {
            this.onExport();
          },
          onBack: () => this.getUIContext().getRouter().back()
        })

        Scroll() {
          Column() {
            Column() {
              ForEach(this.moduleIds, (id: string, index: number) => {
                BackupCheckRow({
                  title: UserDataBackup.moduleLabel(id),
                  detail: this.rowDetail(id),
                  selected: this.selected[index],
                  disabled: !this.isAllowed(id),
                  onTap: () => {
                    this.toggle(index);
                  }
                })
                if (index < this.moduleIds.length - 1) {
                  BackupDivider()
                }
              }, (id: string) => id)
            }
            .width('100%')
            .backgroundColor(CARD_BG)
            .margin({ top: 10 })

            BackupFooter({
              text: this.footerText(),
              bottom: 24
            })
          }
          .width('100%')
        }
        .layoutWeight(1)
        .scrollBar(BarState.Off)
        .align(Alignment.Top)
      }
      .width('100%')
      .height('100%')

      if (this.busy) {
        BackupLoading({ text: this.busyText })
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(PAGE_BG)
  }
}