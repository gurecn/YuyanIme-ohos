import { AbilityConstant, UIAbility, Want } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { window } from '@kit.ArkUI';

const DOMAIN: number = 0x3200;
const TAG: string = 'YYIRime';
const FOREGROUND_TICK_KEY: string = 'appForegroundTick';

export default class EntryAbility extends UIAbility {
  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
  }

  // 每次回到前台（含从系统设置返回）递增一次，供首页重新判断输入法引导状态
  onForeground(): void {
    const tick: number = AppStorage.get<number>(FOREGROUND_TICK_KEY) ?? 0;
    AppStorage.setOrCreate(FOREGROUND_TICK_KEY, tick + 1);
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    windowStage.loadContent('pages/Index', (error: BusinessError) => {
      if (error.code !== 0) {
        hilog.error(DOMAIN, TAG, 'load index failed: %{public}s', error.message);
      }
    });
  }
}
