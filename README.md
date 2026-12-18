# 语燕输入法 · HarmonyOS

语燕输入法，取“雨燕”灵巧、敏捷之意，坚持“纯净、安全、轻快”，只为输入而存在。产品无广告、无冗余功能，基于 [Rime 引擎](https://github.com/rime/librime) 构建，完全离线运行，安装后按引导启用即可使用。支持九宫格、全键、双拼等输入方式，内置共享词库，提供候选联想、常用语、剪贴板历史与三档无痕模式；各端具体支持的输入方式与功能以本文功能说明及官网为准。

语燕输入法坚持最小必要权限原则：不申请网络、存储、位置、辅助功能等权限，仅使用输入法工作所需的系统能力，具体以各端隐私政策为准。输入过程不发起网络请求，不采集、不上传任何输入内容；用户词频等数据仅保存在本机，敏感场景可开启无痕模式。只为输入而存在，更纯净、更安全、更高效。

- 官网与完整介绍：<https://www.emzz.cn/>
- 隐私政策：<https://www.emzz.cn/privacypolicy.html>（仓库内镜像：[privacypolicy.md](./privacypolicy.md)）

## 三端一览

三端各自成仓，共用同一套 Rime 引擎与词库，均为 **clone 即可构建**：

| 平台 | 包名 | 形态 | 仓库 |
|---|---|---|---|
| Android | `com.yuyan.pinyin` | 输入法服务 | [gurecn/YuyanIme-android](https://github.com/gurecn/YuyanIme-android) |
| iOS | `com.yuyan.pinyin` | 主 App + 自定义键盘扩展 | [gurecn/YuyanIme-iOS](https://github.com/gurecn/YuyanIme-iOS) |
| HarmonyOS | `com.yuyan.pinyin.hm` | `EntryAbility` + `inputMethod` 扩展 | [gurecn/YuyanIme-ohos](https://github.com/gurecn/YuyanIme-ohos)（本仓库） |

## 安装

应用市场：<https://appgallery.huawei.com/app/detail?id=com.yuyan.pinyin.hm>（已上架，应用内搜索「语燕输入法」同样可达）。

自行构建：按下文「编译构建」产出 HAP 安装调试——注意调试 profile 与 `bundleName`、设备 UDID 绑定，换包名或换设备需重新申请。

安装后到 **设置 → 系统 → 语言和输入法 → 输入法管理** 勾选「语燕输入法」，键盘应出现九宫格与全键盘两个子类型。

## 功能概览

已落地：
全拼（九宫格 / 全键）、双拼（小鹤、智能 ABC、自然码、紫光、微软、搜狗、乱序 17）、五笔画、智能英文；
深色主题自动切换；
候选联想与用户词频调频；
常用语；
剪贴板历史（需同意隐私政策并授权读取剪贴板）；
无痕模式三档（正常 / 隐私 / 无痕）；
键盘尺寸与位置调节、空格滑动移动光标；
按键音效、振动与候选字号五档；
用户数据导出 / 导入。

相比另外两端**尚未提供**：
手写识别；主题与皮肤（仅随系统自动切换深浅色，Android 提供主题选择与自定义主题）。

三端功能差异的逐项对照见官网。

## 目录结构

```
YuyanIme-ohos/
├── AppScope/                     bundleName、版本、应用级资源
├── entry/                        唯一模块（apiType: stageMode）
│   ├── src/main/ets/
│   │   ├── core/RimeEngine.ets        NAPI 封装
│   │   ├── ime/YuyanImeExtension.ets  输入法扩展主体
│   │   ├── keyboard/                  按键布局与候选呈现
│   │   ├── pages/                     首页、键盘预览、关于
│   │   └── components/                KeyboardGuide、PageHeader
│   ├── src/main/cpp/types/libyuyanrime/  NAPI 声明（仅声明，无源码）
│   ├── libs/arm64-v8a/libyuyanrime.so    引擎预编译产物
│   └── src/main/resources/rawfile/rime/  词库产物（build/*.bin + opencc/）
├── docs/signing.md               签名格式与报错对照
└── build-profile.json5           产品与构建模式
```

分层：ArkTS 侧 `core/RimeEngine.ets` 调 NAPI 库 `libyuyanrime.so`，`ime/YuyanImeExtension.ets` 把它接到系统输入法框架，`keyboard/` 只负责呈现。

词库与 `.so` 都是**直接 commit 进仓库的二进制**（14 个 `build/*.bin` + 6 个 `opencc/` 映射 + 1 个 `.so`），克隆即可构建，不需要先自行编译引擎。

## 工程事实

| 项 | 值 | 出处 |
|---|---|---|
| Bundle Name | `com.yuyan.pinyin.hm` | `AppScope/app.json5` |
| 设备形态 | `phone` / `tablet` / `2in1` | `entry/src/main/module.json5` |
| compatibleSdk | `5.0.0(12)`，`runtimeOS: HarmonyOS` | `build-profile.json5` |
| 输入法扩展 | `YuyanImeExtension`，`type: inputMethod` | `entry/src/main/module.json5` |
| 申请权限 | `ohos.permission.READ_PASTEBOARD`（`when: inuse`）、`ohos.permission.VIBRATE`（按键振动） | `entry/src/main/module.json5` |
| 产品 / 构建模式 | `default`→debug 签名、`release`→release 签名； | `build-profile.json5` |

## 编译构建

需要 DevEco Studio 26.0.1 及以上（HarmonyOS SDK 随 IDE 安装在 `Contents/sdk`）。

**用 IDE**：打开工程根目录，选 `entry` 模块直接 Run——走 `default` 产品，对应 debug 签名方案。

**用命令行**：仓库里没有 `hvigorw` 包装脚本，要用 DevEco 自带的那份：

```sh
export DEVECO_HOME=/Applications/DevEco-Studio.app/Contents
export PATH="$DEVECO_HOME/tools/node/bin:$DEVECO_HOME/tools/ohpm/bin:$PATH"
export DEVECO_SDK_HOME="$DEVECO_HOME/sdk"

ohpm install
"$DEVECO_HOME/tools/hvigor/bin/hvigorw" \
  --mode module -p product=default -p buildMode=debug assembleHap --no-daemon
```

工程自身没有第三方 har 依赖（根 `oh-package.json5` 的 `dependencies` 为空），唯一的依赖 `libyuyanrime.so` 指向的只是类型声明目录。

## 签名

签名材料配置在 `.sign/sign-config.json5`（含 keystore、证书、profile 与 DevEco 的解密材料 `material/`），该目录已在 `.gitignore` 中，**不入库**。

- 没有 `.sign/` 时构建依然成功，只产出 `entry-default-unsigned.hap`，克隆仓库不会卡住；
- 新成员首次调试需自行在 AppGallery Connect 申请证书与 profile，再在 DevEco 的 `File → Project Structure → Project → Signing Configs` 里配出名为 `debug` / `release` 的方案，**不要互相拷贝 `material/`**；
- 完整格式说明、优先级规则与报错对照表见 **[docs/signing.md](./docs/signing.md)**。

## 许可证与授权声明

本仓库源码依据 [BSD-3-Clause License](./LICENSE) **永久免费开源**，可自由使用、研究、修改、再分发（含闭源商业项目，无需公开你的源码），采用**双授权模式**；完整条款见 [Android 仓库 README 的同名章节](https://github.com/gurecn/YuyanIme-android#许可证与授权声明)。要点：

- `entry/libs/*/libyuyanrime.so` 是**预编译闭源产物，不适用 BSD-3-Clause**，且带运行时授权校验——**擅自更换 Bundle Name 会导致输入功能无法初始化**。
- 需要用于自己的应用（更换包名、商用分发），请通过下面的联系方式获取商业授权版本。
- 本仓库包含来自 [librime](https://github.com/rime/librime) 的修改代码，其上游版权声明见 [NOTICE](./NOTICE)。

## 鸣谢

感谢以下优秀的开源社区贡献：

- [RIME](http://rime.im)
- [雾凇拼音](https://github.com/iDvel/rime-ice)
- [白霜拼音](https://github.com/gaboolic/rime-frost)

## 反馈与联系

遇到问题欢迎提 [issue](https://github.com/gurecn/YuyanIme-ohos/issues)、应用内反馈或邮件：<gurecn@163.com>。  
更多资源：<https://github.com/gurecn>

## Star History

[![Star History Chart](https://api.star-history.com/svg?repos=gurecn/YuyanIme-ohos&type=Date)](https://star-history.com/#gurecn/YuyanIme-ohos&Date)
