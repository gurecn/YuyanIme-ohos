import { inputMethod } from '@kit.IMEKit';
import { common, Want } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { SecurityState } from './SecurityState';

const DOMAIN: number = 0x3200;
const TAG: string = 'YYIRime';

// 引导页状态与 iOS YYIKeyboardGuideVC 对应：未启用 → 启用引导；已启用未激活 → 切换引导；
// 已启用且已切换但扩展创建面板失败 → 开启完整体验引导；其余不显示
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

  static async mode(context: common.Context): Promise<GuideMode> {
    if (!ImeGuide.isEnabled()) {
      return GuideMode.ENABLE;
    }
    if (!ImeGuide.isCurrent()) {
      return GuideMode.ACTIVATE;
    }
    // 能力探测：已选中本输入法但扩展创建 / 显示面板失败时，才引导开启完整体验模式。
    // 不查 getInputMethodState()（@since 15，API 12–14 抛错会被当成非基础模式而 fail open）
    return SecurityState.panelFailed(context) ? GuideMode.FULL_REQUIRED : GuideMode.HIDDEN;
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
  static openSettings(context: common.Context): void {
    const want: Want = {
      bundleName: 'com.huawei.hmos.settings',
      abilityName: 'com.huawei.hmos.settings.MainAbility',
      uri: 'set_input'
    };
    const ability: common.UIAbilityContext = context as common.UIAbilityContext;
    ability.startAbility(want).catch((error: BusinessError) => {
      hilog.error(DOMAIN, TAG, 'open ime settings failed: %{public}s', error.message);
      ImeGuide.openSystemConfigAbility(context);
    });
  }

  // 非华为设备兜底：打开系统输入法配置能力
  private static openSystemConfigAbility(context: common.Context): void {
    try {
      const element = inputMethod.getSystemInputMethodConfigAbility();
      const want: Want = {
        bundleName: element.bundleName,
        abilityName: element.abilityName
      };
      const ability: common.UIAbilityContext = context as common.UIAbilityContext;
      ability.startAbility(want).catch((error: BusinessError) => {
        hilog.error(DOMAIN, TAG, 'open ime config ability failed: %{public}s', error.message);
      });
    } catch (error) {
      hilog.error(DOMAIN, TAG, 'open ime config ability error: %{public}s', `${error}`);
    }
  }
}
