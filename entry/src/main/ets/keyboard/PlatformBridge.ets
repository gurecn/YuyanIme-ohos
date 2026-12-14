import { InputMethodExtensionContext, inputMethod, inputMethodEngine, InputMethodSubtype } from '@kit.IMEKit';
import { Want } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { Settings } from '../core/Settings';
import { KeyboardGeometry } from './KeyboardGeometry';

const DOMAIN: number = 0x3200;
const TAG: string = 'YYIRime';

// 输入法扩展侧的系统调用：切换输入法子类型、打开设置页、按编辑态调整面板高度
export class PlatformBridge {
  private contextProvider: () => InputMethodExtensionContext;

  constructor(contextProvider: () => InputMethodExtensionContext) {
    this.contextProvider = contextProvider;
  }

  // 键盘内切换布局同样走系统子类型，保证设置页与键盘看到的是同一份状态
  switchSubtype(layout: number): void {
    const subtype: InputMethodSubtype = {
      name: 'com.yuyan.pinyin.hm',
      id: Settings.subtypeOfLayout(layout),
      locale: 'zh-CN',
      language: 'chinese',
      mode: 'lower'
    };
    inputMethod.switchCurrentInputMethodSubtype(subtype)
      .then((switched: boolean) => {
        hilog.info(DOMAIN, TAG, 'keyboard subtype %{public}s switched=%{public}s', subtype.id, `${switched}`);
      })
      .catch((error: BusinessError) => {
        hilog.error(DOMAIN, TAG, 'keyboard subtype %{public}s failed: %{public}s', subtype.id, error.message);
      });
  }

  // 更多设置：键盘扩展通过 startAbility 打开应用，应用首页即设置页
  openSettings(): void {
    const want: Want = {
      bundleName: 'com.yuyan.pinyin.hm',
      abilityName: 'EntryAbility',
      moduleName: 'entry'
    };
    this.contextProvider().startAbility(want).catch((error: BusinessError) => {
      hilog.error(DOMAIN, TAG, 'open more settings failed: %{public}s', error.message);
    });
  }

  // 编辑态面板比平时多一条编辑条，恢复时按当前几何缩回
  resizePanel(editing: boolean): void {
    const panel: inputMethodEngine.Panel | undefined = AppStorage.get<inputMethodEngine.Panel>('imePanel');
    if (panel === undefined) {
      return;
    }
    KeyboardGeometry.applyCurrent(panel, editing);
  }

  // 键盘调节拖动中实时应用高度，宽度/水平偏移由页面内容区自行缩进；落盘由页面在抬手/重置/退出时负责
  applyHeight(height: number, editing: boolean): void {
    const panel: inputMethodEngine.Panel | undefined = AppStorage.get<inputMethodEngine.Panel>('imePanel');
    if (panel === undefined) {
      return;
    }
    KeyboardGeometry.applyHeight(panel, height, editing);
  }
}
