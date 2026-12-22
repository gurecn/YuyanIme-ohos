import { AbilityConstant, UIAbility, Want } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { window } from '@kit.ArkUI';
import { Settings } from '../core/Settings';

const DOMAIN: number = 0x3200;
const TAG: string = 'YYIRime';
const FOREGROUND_TICK_KEY: string = 'appForegroundTick';

export default class EntryAbility extends UIAbility {
  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
  }

  // 每次回到前台（含从系统设置返回）递增一次，供首页重新判断输入法引导状态
  onForeground(): void {
    // 应用进程常驻时内存缓存可能落后于键盘进程写入的磁盘值，回前台先重读
    Settings.init(this.context);
    const tick: number = AppStorage.get<number>(FOREGROUND_TICK_KEY) ?? 0;
    AppStorage.setOrCreate(FOREGROUND_TICK_KEY, tick + 1);
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    Settings.init(this.context);
    // 未表态前只加载同意页；「暂不同意」也可进入应用（受限模式，剪贴板保持关闭），不再重复拦截
    const chosen: boolean = Settings.isPrivacyAgreed() || Settings.isPrivacyDeclined();
    const entryPage: string = chosen ? 'pages/Index' : 'pages/PrivacyConsent';
    windowStage.loadContent(entryPage, (error: BusinessError) => {
      if (error.code !== 0) {
        hilog.error(DOMAIN, TAG, 'load %{public}s failed: %{public}s', entryPage, error.message);
      }
    });
  }
}
