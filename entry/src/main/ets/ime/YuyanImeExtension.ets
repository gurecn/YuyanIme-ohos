import { InputMethodExtensionAbility, inputMethodEngine, inputMethod, InputMethodSubtype } from '@kit.IMEKit';
import { Want } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { RimeEngine } from '../core/RimeEngine';
import { Settings } from '../core/Settings';
import { EngineControl } from '../core/EngineControl';
import { PrivacyManager } from '../core/PrivacyMode';
import { SecurityState } from '../core/SecurityState';
import { KeyboardGeometry } from '../keyboard/KeyboardGeometry';

const DOMAIN: number = 0x3200;
const TAG: string = 'YYIRime';

export default class YuyanImeExtension extends InputMethodExtensionAbility {
  private panel: inputMethodEngine.Panel | undefined = undefined;
  private panelReady: boolean = false;
  private panelCreating: boolean = false;
  private inputActive: boolean = false;
  private ability: inputMethodEngine.InputMethodAbility = inputMethodEngine.getInputMethodAbility();
  private inputStartHandler: (controller: inputMethodEngine.KeyboardController,
    client: inputMethodEngine.InputClient) => void = () => {};
  private inputStopHandler: () => void = () => {};
  private subtypeHandler: (subtype: InputMethodSubtype) => void = () => {};
  private securityModeHandler: (mode: inputMethodEngine.SecurityMode) => void = () => {};

  onCreate(want: Want): void {
    Settings.init(this.context);
    // 宿主应用导入导出常用语与用户词库时要靠这里的轮询把引擎收起来再放开
    EngineControl.start(this.context);
    hilog.info(DOMAIN, TAG, 'ime extension onCreate');
    this.refreshSecurityMode();

    this.inputStartHandler = (controller: inputMethodEngine.KeyboardController,
      client: inputMethodEngine.InputClient) => {
      hilog.info(DOMAIN, TAG, 'inputStart, show panel');
      this.inputActive = true;
      // 每次输入会话复查安全模式，用户在系统设置里切换完整体验后能立即生效
      this.refreshSecurityMode();
      // 键盘进程常驻：应用侧改档后，新档位要在这里才能生效；待清理令牌会触发一次引擎重建。
      // 宿主导入导出期间有暂停请求时不启动引擎，避免等下一次轮询的窗口里把锁又抢回去
      const action: Promise<void> = EngineControl.hasActiveRequest(this.context)
        ? PrivacyManager.pauseEngine()
        : PrivacyManager.enforce(this.context);
      action.catch((error: Error) => {
        hilog.error(DOMAIN, TAG, 'enforce privacy failed: %{public}s', error.message);
      });
      // 面板页可能晚于 inputStart 创建而错过事件，把客户端与控制器放进 AppStorage 供面板兜底读取
      AppStorage.setOrCreate('imeClient', client);
      AppStorage.setOrCreate('imeController', controller);
      this.ensurePanel();
      // 常驻面板每次输入会话都按当前保存的几何与屏幕方向重新应用
      this.resizePanel();
      this.showPanel();
    };
    this.inputStopHandler = () => {
      hilog.info(DOMAIN, TAG, 'inputStop, hide panel');
      this.inputActive = false;
      AppStorage.delete('imeClient');
      AppStorage.delete('imeController');
      this.hidePanel();
    };
    // 系统切换子类型（语燕全键/语燕九键）时同步键盘布局
    this.subtypeHandler = (subtype: InputMethodSubtype) => {
      this.applySubtype(subtype);
    };
    // 用户在系统设置里切换完整体验模式时实时同步，不必等下一次输入会话
    this.securityModeHandler = (mode: inputMethodEngine.SecurityMode) => {
      this.recordSecurityMode(mode);
    };
    this.ability.on('inputStart', this.inputStartHandler);
    this.ability.on('inputStop', this.inputStopHandler);
    this.ability.on('setSubtype', this.subtypeHandler);
    this.ability.on('securityModeChange', this.securityModeHandler);
    this.logSubtypes();

    // 引擎初始化会加载词典与会话，放到面板创建之后调度；
    // 首次词库拷贝与 native 启动都在后台线程执行，不阻塞扩展启动和键盘弹出
    setTimeout(() => {
      try {
        // 有待清理令牌时先删用户词库再启动，避免旧词频被加载回来；
        // 宿主导入导出期间有暂停请求时同样不启动引擎
        hilog.info(DOMAIN, TAG, 'prepare engine start root=%{public}s', RimeEngine.appDir(this.context));
        const action: Promise<void> = EngineControl.hasActiveRequest(this.context)
          ? PrivacyManager.pauseEngine()
          : PrivacyManager.startEngine(this.context);
        action.then(() => {
          hilog.info(DOMAIN, TAG, 'engine ready=%{public}s', `${RimeEngine.isPrepared()}`);
        }).catch((error: Error) => {
          hilog.error(DOMAIN, TAG, 'engine prepare failed: %{public}s', error.message);
        });
      } catch (error) {
        hilog.error(DOMAIN, TAG, 'engine prepare failed: %{public}s', `${error}`);
      }
    }, 0);
  }

  private refreshSecurityMode(): void {
    try {
      this.recordSecurityMode(this.ability.getSecurityMode());
    } catch (error) {
      hilog.error(DOMAIN, TAG, 'get security mode failed: %{public}s', `${error}`);
    }
  }

  private recordSecurityMode(mode: inputMethodEngine.SecurityMode): void {
    const full: boolean = mode === inputMethodEngine.SecurityMode.FULL;
    SecurityState.record(this.context, full);
    hilog.info(DOMAIN, TAG, 'security mode=%{public}d basic=%{public}s',
      mode, `${!full}`);
  }

  private ensurePanel(): void {
    if (this.panel !== undefined || this.panelCreating) {
      return;
    }
    this.panelCreating = true;
    hilog.info(DOMAIN, TAG, 'createPanel start');
    this.ability.createPanel(this.context, {
      type: inputMethodEngine.PanelType.SOFT_KEYBOARD,
      flag: inputMethodEngine.PanelFlag.FLG_FIXED
    }).then((panel: inputMethodEngine.Panel) => {
      this.panel = panel;
      // 常用语编辑需要临时加高面板，键盘页通过 AppStorage 拿到面板做 resize
      AppStorage.setOrCreate('imePanel', panel);
      hilog.info(DOMAIN, TAG, 'createPanel ok, setUiContent');
      return panel.setUiContent('pages/Keyboard');
    }).then(() => {
      this.panelReady = true;
      this.panelCreating = false;
      // 能力探测：面板真的建起来了就清掉失败标记，宿主不再展示完整体验引导
      SecurityState.clearPanelFailed(this.context);
      hilog.info(DOMAIN, TAG, 'panel ready');
      this.resizePanel();
      if (this.inputActive) {
        this.showPanel();
      }
    }).catch((error: Error) => {
      const be = error as BusinessError;
      this.panelCreating = false;
      hilog.error(DOMAIN, TAG, 'create panel failed: code=%{public}d msg=%{public}s',
        be.code, error.message);
      SecurityState.markPanelFailed(this.context, `createPanel: ${be.code} ${error.message}`);
    });
  }

  private applySubtype(subtype: InputMethodSubtype): void {
    const id: string = subtype === undefined || subtype.id === undefined ? '' : subtype.id;
    // 扩展进程常驻，内存里的布局可能落后于另一进程写入的磁盘值，按磁盘最新布局换算
    Settings.init(this.context);
    const layout: number = Settings.layoutOfSubtype(id);
    if (layout < 0) {
      // 系统在输入法刚启动时可能下发 "undefined" 之类没有意义的子类型，不能用来重置布局
      hilog.info(DOMAIN, TAG, 'subtype ignored id=%{public}s', id);
      return;
    }
    hilog.info(DOMAIN, TAG, 'subtype id=%{public}s layout=%{public}d', id, layout);
    AppStorage.setOrCreate('yuyanLayout', layout);
    Settings.setLayout(layout);
  }

  private logSubtypes(): void {
    try {
      inputMethod.getInputMethodSetting().listCurrentInputMethodSubtype()
        .then((subtypes: Array<InputMethodSubtype>) => {
          hilog.info(DOMAIN, TAG, 'ime subtypes=%{public}s', JSON.stringify(subtypes));
        })
        .catch((error: BusinessError) => {
          hilog.error(DOMAIN, TAG, 'list subtypes failed: %{public}s', error.message);
        });
    } catch (error) {
      hilog.error(DOMAIN, TAG, 'list subtypes error: %{public}s', `${error}`);
    }
  }

  private resizePanel(): void {
    const panel = this.panel;
    if (panel === undefined || !this.panelReady) {
      return;
    }
    KeyboardGeometry.applyCurrent(panel, false);
  }

  private showPanel(): void {
    const panel = this.panel;
    if (!this.panelReady || panel === undefined) {
      hilog.info(DOMAIN, TAG, 'panel not ready, skip show');
      return;
    }
    panel.show().then(() => {
      SecurityState.clearPanelFailed(this.context);
    }).catch((error: Error) => {
      hilog.error(DOMAIN, TAG, 'show panel failed: %{public}s', error.message);
      SecurityState.markPanelFailed(this.context, `showPanel: ${error.message}`);
    });
  }

  private hidePanel(): void {
    const panel = this.panel;
    if (panel === undefined) {
      return;
    }
    panel.hide().catch((error: Error) => {
      hilog.error(DOMAIN, TAG, 'hide panel failed: %{public}s', error.message);
    });
  }

  onDestroy(): void {
    this.ability.off('inputStart', this.inputStartHandler);
    this.ability.off('inputStop', this.inputStopHandler);
    this.ability.off('setSubtype', this.subtypeHandler);
    this.ability.off('securityModeChange', this.securityModeHandler);
    const panel = this.panel;
    if (panel !== undefined) {
      this.ability.destroyPanel(panel);
      this.panel = undefined;
      this.panelReady = false;
    }
    // 先停掉协调轮询，避免最后一次 resume 排在 shutdown 之后把引擎又拉起来
    EngineControl.stop();
    PrivacyManager.shutdownEngine().catch((error: Error) => {
      hilog.error(DOMAIN, TAG, 'engine shutdown failed: %{public}s', error.message);
    });
  }
}
