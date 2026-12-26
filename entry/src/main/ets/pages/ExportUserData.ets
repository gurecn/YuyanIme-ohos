import { common } from '@kit.AbilityKit';
import { picker } from '@kit.CoreFileKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { PageHeader } from '../components/PageHeader';
import {
  BackupCheckRow, BackupDivider, BackupFooter, BackupLoading, errorText, selectedModules, showAlert,
  showToast, toggledSelection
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

  private readonly moduleIds: string[] = UserDataBackup.allModules();
  private tempZip: string = '';

  aboutToAppear(): void {
    Settings.init(this.getUIContext().getHostContext() as common.Context);
    const defaults: string[] = UserDataBackup.defaultModules();
    const selected: boolean[] = [];
    for (const id of this.moduleIds) {
      selected.push(defaults.indexOf(id) >= 0);
    }
    this.selected = selected;
  }

  aboutToDisappear(): void {
    this.cleanupTemp();
  }

  private context(): common.UIAbilityContext {
    return this.getUIContext().getHostContext() as common.UIAbilityContext;
  }

  private toggle(index: number): void {
    if (!this.busy) {
      this.selected = toggledSelection(this.selected, index);
    }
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
                  detail: UserDataBackup.moduleDetail(id),
                  selected: this.selected[index],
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
              text: '系统词库、opencc 与应用资源不会打包进备份。\n'
                + '常用语与自造词由键盘进程持有，导出时会先临时收起输入法引擎，完成后自动恢复。',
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