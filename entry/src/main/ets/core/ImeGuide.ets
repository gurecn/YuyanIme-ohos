import { inputMethod } from '@kit.IMEKit';
import { common, Want } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';

const DOMAIN: number = 0x3200;
const TAG: string = 'YYIRime';

// 引导页状态与 iOS YYIKeyboardGuideVC 对应：未启用 → 启用引导；已启用未激活 → 切换引导；
// 已启用且已切换但处于「基础模式」→ 开启完整体验引导；其余不显示
export enum GuideMode {
  HIDDEN = 0,
  ENABLE = 1,
  ACTIVATE = 2,
  FULL_REQUIRED = 3
}

export class ImeGuide {
  // 本应用的 IME 扩展，系统下发的 InputMethodProperty.id 形如 bundleName/abilityName
  static readonly BUNDLE_NAME: string = 'com.yuyan.pinyin.hm';
  static readonly IME_ABILITY: string = 'YuyanImeExtension';

  static async mode(): Promise<GuideMode> {
    if (!ImeGuide.isEnabled()) {
      return GuideMode.ENABLE;
    }
    if (!ImeGuide.isCurrent()) {
      return GuideMode.ACTIVATE;
    }
    // 基础模式下系统不允许输入法创建软键盘窗口，键盘无法弹出，需引导开启完整体验模式
    return (await ImeGuide.isBasicMode()) ? GuideMode.FULL_REQUIRED : GuideMode.HIDDEN;
  }

  // 输入法「基础模式」下无法创建软键盘窗口；主入口与应用同属一个输入法应用，可查询自身安全模式
  private static async isBasicMode(): Promise<boolean> {
    try {
      const state: inputMethod.EnabledState = await inputMethod.getSetting().getInputMethodState();
      return state === inputMethod.EnabledState.BASIC_MODE;
    } catch (error) {
      // 查询失败（旧系统等）时不据此拦截，避免误弹引导
      hilog.error(DOMAIN, TAG, 'read ime security state failed: %{public}s', `${error}`);
      return false;
    }
  }

  private static isOurs(property: inputMethod.InputMethodProperty | undefined): boolean {
    if (property === undefined) {
      return false;
    }
    const id: string = property.id ?? '';
    const name: string = property.name ?? '';
    const prefix: string = `${ImeGuide.BUNDLE_NAME}/`;
    return id === ImeGuide.BUNDLE_NAME
      || id.startsWith(prefix)
      || name === ImeGuide.BUNDLE_NAME
      || name.startsWith(prefix);
  }

  // 是否已在系统「语言和输入法」里启用
  static isEnabled(): boolean {
    try {
      const methods: Array<inputMethod.InputMethodProperty> =
        inputMethod.getSetting().getInputMethodsSync(true);
      // 列表为空说明本次读取异常，不能据此判定为未启用而误弹引导
      if (methods === undefined || methods.length === 0) {
        return true;
      }
      return methods.some((item: inputMethod.InputMethodProperty) => ImeGuide.isOurs(item));
    } catch (error) {
      hilog.error(DOMAIN, TAG, 'read enabled ime failed: %{public}s', `${error}`);
      return true;
    }
  }

  // 是否已被选为当前输入法
  static isCurrent(): boolean {
    try {
      return ImeGuide.isOurs(inputMethod.getCurrentInputMethod());
    } catch (error) {
      hilog.error(DOMAIN, TAG, 'read current ime failed: %{public}s', `${error}`);
      return false;
    }
  }

  // 打开系统「输入法」设置页；getSystemInputMethodConfigAbility 会跳到当前输入法自身的配置页，不能用于启用引导
  static openSettings(context: common.UIAbilityContext): void {
    const want: Want = {
      bundleName: 'com.huawei.hmos.settings',
      abilityName: 'com.huawei.hmos.settings.MainAbility',
      uri: 'set_input'
    };
    context.startAbility(want).catch((error: BusinessError) => {
      hilog.error(DOMAIN, TAG, 'open ime settings failed: %{public}s', error.message);
      ImeGuide.openSystemConfigAbility(context);
    });
  }

  // 非华为设备兜底：打开系统输入法配置能力
  private static openSystemConfigAbility(context: common.UIAbilityContext): void {
    try {
      const element = inputMethod.getSystemInputMethodConfigAbility();
      const want: Want = {
        bundleName: element.bundleName,
        abilityName: element.abilityName
      };
      context.startAbility(want).catch((error: BusinessError) => {
        hilog.error(DOMAIN, TAG, 'open ime config ability failed: %{public}s', error.message);
      });
    } catch (error) {
      hilog.error(DOMAIN, TAG, 'open ime config ability error: %{public}s', `${error}`);
    }
  }
}
