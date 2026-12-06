# 签名配置说明

## 1. 配置方式

真实签名材料只留在本地，仓库里不出现任何密码与密文。签名相关内容统一放在 `.sign/` 一个目录：

- `.sign/sign-config.json5`：DevEco Studio 26.0.1 引入的独立签名文件，保存 debug / release 两套方案；
- `.sign/`：同时存放 keystore、证书、profile 与 DevEco 的解密材料 `material/`；
- 以上均**不入库**；
- `build-profile.json5`：入库，`app.signingConfigs` 固定为空数组，产品只写 `signingConfig` 方案名；
- `hvigorfile.ts`：保持默认，不做任何读取或注入。

```json5
// build-profile.json5（入库）
"signingConfigs": [],
"products": [
  { "name": "default", "signingConfig": "debug", ... },   // 调试
  { "name": "release", "signingConfig": "release", ... }  // 发布
]
```

版本要求：**DevEco Studio 26.0.1 及以上**（实测 26.0.1.450 / hvigor 6.26.22 生效）。
26.0.0 及更早版本的构建体系里没有 `sign-config.json5` 的读取逻辑，放了也会被静默忽略，
表现为日志出现 `Will skip sign 'hos_hap'`、只产出 `entry-default-unsigned.hap`。

## 2. 文件格式与优先级

`.sign/sign-config.json5` 的根节点直接是 `signingConfigs`，**不要套 `app`**：

```json5
{
  "signingConfigs": [
    {
      "name": "debug",
      "type": "HarmonyOS",
      "material": {
        "storeFile": "./.sign/devdroid.p12",
        "storePassword": "0000001B...",   // DevEco 生成的密文
        "keyAlias": "ime",
        "keyPassword": "0000001B...",     // DevEco 生成的密文
        "signAlg": "SHA256withECDSA",
        "profile": "./.sign/devdroid-debugDebug.p7b",
        "certpath": "./.sign/devdroid-debug.cer"
      }
    },
    { "name": "release", "type": "HarmonyOS", "material": { ... } }
  ]
}
```

- 校验用的 JSON Schema：`DevEco Studio.app/Contents/tools/hvigor/hvigor-ohos-plugin/res/schemas/ohos-sign-config-schema.json`；
- 文件名与位置写死在 hvigor 常量里（`CommonConst.SIGN_CONFIG_JSON5 = ".sign/sign-config.json5"`），不能改名或换目录；
- `name` 只允许数字和字母，长度 1–64；`material` 的 7 个字段全部必填；
- 优先级 **sign-config.json5 > build-profile.json5**，按方案名查找、命中即返回，两个文件不做数组合并；
  同名同时存在时 hvigor 提示 `The configuration in sign-config.json5 takes precedence.`

密码字段必须是 DevEco 写回的密文（以 `000000` 开头的 86 位十六进制），不能填明文。
hvigor 会无条件对这两个字段做 AES 解密，明文会报
`00303116 The length of the storePassword or keyPassword field ... is less than 32`。

## 3. 目录结构

```
项目根/
├── build-profile.json5       # 入库：空的 signingConfigs + 产品方案名
├── hvigorfile.ts             # 入库：默认配置
└── .sign/                    # 不入库：签名配置与全部材料
    ├── sign-config.json5     # debug / release 两套方案（含密文）
    ├── devdroid.p12          # keystore，两套方案共用
    ├── devdroid-debug.cer
    ├── devdroid-debugDebug.p7b
    ├── devdroid-release.cer
    ├── devdroid-releaseRelease.p7b
    ├── devdroid-ohos-csr.csr # 申请证书用的 CSR
    └── material/             # DevEco 解密材料，与密文配套
```

`material/` 是必需项：hvigor 固定从 `storeFile` 所在目录查找 `material/`，
缺失时会报 `ENOENT: no such file or directory, stat '.sign/material'`。
debug 与 release 共用同一个 `.p12` 与别名，只有 `.cer` / `.p7b` 不同。

## 4. 构建与验证

```bash
export DEVECO_SDK_HOME=/Applications/DevEco-Studio.app/Contents/sdk

# 调试包：product=default → 方案 debug
hvigorw --mode module -p module=entry@default -p product=default -p buildMode=debug assembleHap --no-daemon

# 发布包：product=release → 方案 release
hvigorw --mode module -p module=entry@default -p product=release -p buildMode=release assembleHap --no-daemon
```

判定签名是否生效：构建日志出现 `Finished :entry:default@SignHap`（耗时上百毫秒而非几毫秒），
且产物目录同时有 `entry-default-signed.hap`。输出路径按构建模式分目录：
`entry/build/default/outputs/default/`（debug）与 `entry/build/release/outputs/default/`（release）。
IDE 里直接 Run 走的是 `default` 产品，即调试签名。

## 5. 新增或更换签名

1. DevEco Studio 打开 `File` → `Project Structure` → `Project` → `Signing Configs`，
   方案名填 `debug` / `release`，与 `build-profile.json5` 中产品的 `signingConfig` 保持一致；
2. 26.0.1 起 DevEco 会把新的签名信息写入 `.sign/sign-config.json5`；若它写进了
   `build-profile.json5`，把 `material` 整段搬到 `.sign/sign-config.json5` 的同名方案下，
   再把 `build-profile.json5` 的 `signingConfigs` 恢复为空数组；
3. 确认 `bundleName` 与 profile（`.p7b`）中的 `bundle-name` 一致，变更包名需重新申请 profile；
4. 重新执行第 4 节命令，`SignHap` 通过即配置正确。

签名材料变化时整个 `.sign/` 连同密文一起替换，不要只换其中一部分：密文与 `material/`
必须来自同一台机器同一次生成，否则报 `KEY_PASSWORD_VALID_FAILED`。

## 6. 常见问题

| 现象 | 原因 | 处理 |
|---|---|---|
| `Will skip sign 'hos_hap'` | DevEco 低于 26.0.1，或方案名与产品 `signingConfig` 不一致 | 升级 IDE / 对齐方案名 |
| `00303116 ... less than 32` | 密码字段填了明文 | 用 DevEco 生成的密文替换 |
| `ENOENT ... .sign/material` | 缺少解密材料 | `material/` 必须和 `.p12` 同在 `.sign/` 下 |
| `KEY_PASSWORD_VALID_FAILED` | 密文与 `material/` 不配套 | 替换为配套的证书、密文与材料 |
| `BUNDLE_NAME_DOES_NOT_MATCH` | 包名与 profile 不一致 | 重新申请与 `bundleName` 匹配的 profile |
| `sign-config.json5` 完全不生效 | 根节点误写成 `app.signingConfigs` | 根节点直接用 `signingConfigs` |

## 7. 安全边界

- `.sign/` 整体不入库，私钥、profile、解密材料与密文只在本地或受控渠道分发；
- 缺少 `.sign/sign-config.json5` 时构建依然成功，只产出未签名包，克隆仓库不会卡住；
- 新成员首次调试需自行申请证书并生成本地 `.sign/sign-config.json5`，不要互相拷贝 `material/`；
- 成员变动或证书疑似泄漏时，重新生成 `.p12` / profile，并在 DevEco 里重做签名配置。
