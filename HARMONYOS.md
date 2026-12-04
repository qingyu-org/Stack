# 鸿蒙（HarmonyOS / OpenHarmony）打包探索

> 状态：实验性。鸿蒙包不参与正式发布，也不会影响 Android / iOS / Windows 的构建。
>
> 已验证：工作流可以产出 **unsigned HAP**（debug，约 218 MB，包含 arm64-v8a 与
> x86_64 引擎和 `kernel_blob.bin`）。配置 AppGallery 签名 Secrets 后，同一工作流会
> 额外产出 `entry-default-signed.hap`。尚未在真机/模拟器安装运行。

Flutter 官方尚未支持鸿蒙。当前可行路线是使用 OpenHarmony SIG 维护的 Flutter 分支，
配合 HarmonyOS Command Line Tools（hvigor / ohpm / SDK）构建 HAP。

## 工作流

`.github/workflows/harmonyos.yml` 只能手动触发：

1. 打开 GitHub Actions → **HarmonyOS HAP (experimental)** → **Run workflow**。
2. `flutter_ref` 默认 `oh-3.44.9-release`（Flutter 3.44.9 + OHOS 适配，Dart 3.12）。
3. `build_mode` 可选 `debug` / `release`。
4. 构建完成后下载 `harmonyos-<mode>-hap` 工件。

工作流会：

- 安装 JDK 21 与 HarmonyOS Command Line Tools 26.0.0；
- 克隆 OpenHarmony Flutter SDK，并为浅克隆补一个本地版本 tag；
- 为 `modal_bottom_sheet`、`xterm` 补 `TargetPlatform.ohos` 分支（仅构建期）；
- 用 `flutter create --platforms ohos` 生成 `ohos/` 工程；
- 执行 `flutter build hap`，再由 `hvigorw assembleHap` 打包；
- 上传 HAP 与构建日志，并校验 HAP 确实存在。

## 版本配套

| 组件 | 版本 |
| --- | --- |
| Flutter (OHOS fork) | 3.44.9+ohos-1.0.0 |
| Dart | 3.12.x |
| HarmonyOS Command Line Tools | 26.0.0.821 |
| compileSdkVersion | 26.0.0 |
| compatibleSdkVersion | 5.0.5(17) |

## 签名：能复用安卓签名吗？

**不能直接复用。** 鸿蒙的安装校验使用三件套：

- `.p12` 密钥库（鸿蒙使用 PKCS#12；安卓的 JKS 不能直接用于 DevEco 的 CSR 流程）
- AppGallery Connect 签发的 `.cer` 数字证书
- AppGallery Connect 签发的 `.p7b` Profile（Debug Profile 里还要登记设备 UDID）

安卓 keystore 里的密钥对在密码学上可以转换成 PKCS#12，但证书和 Profile 仍然必须是
鸿蒙体系签发的；跨平台复用同一把应用签名密钥也不推荐。如果确实想复用密钥对，可以
把 JKS 转成 PKCS#12，再用它生成 CSR 到 AGC 申请鸿蒙证书；但安卓的 `.cer`/`.jks`
本身不能直接作为鸿蒙签名材料。最省事的做法是为鸿蒙单独生成一把 ECC P-256 的 `.p12`。

**只在模拟器上跑**：不需要签名，工作流产出的 unsigned HAP 可以直接安装。
**真机 / 上架**：需要华为开发者账号，在 AGC 完成：

1. 创建鸿蒙应用，`bundleName` 必须与 HAP 一致：当前为
   `com.qingyu.stack.mono_dash`（来自 `ohos/entry/src/main/module.json5`）；
2. 生成 `.p12` 和 `.csr`，在 AGC 申请调试或发布证书 `.cer`；
3. 申请 Debug/Release Profile `.p7b`（Debug 要先把设备 UDID 加进去）；
4. 把 `.p12`、`.cer`、`.p7b` 分别 base64 后写入 Actions Secrets。

工作流识别的 Secrets：

| Secret | 内容 |
| --- | --- |
| `HARMONYOS_KEYSTORE_BASE64` | `.p12` 的 base64 |
| `HARMONYOS_CERT_BASE64` | `.cer` 的 base64 |
| `HARMONYOS_PROFILE_BASE64` | `.p7b` 的 base64 |
| `HARMONYOS_KEY_ALIAS` | 密钥别名 |
| `HARMONYOS_KEYSTORE_PASSWORD` | 密钥库口令 |
| `HARMONYOS_KEY_PASSWORD` | 密钥口令（留空则复用密钥库口令） |

配置后工作流会调用 SDK 自带的 `hap-sign-tool.jar`，在 unsigned HAP 旁生成
`entry-default-signed.hap`；未配置时只产出 unsigned HAP。签名材料不要提交到仓库。

本地签名可以直接用 `hap-sign-tool.jar`，或使用仓库内的包装脚本：

```bash
HARMONYOS_KEYSTORE_PASSWORD='...' HARMONYOS_KEY_PASSWORD='...' \
  scripts/harmonyos/sign_hap.sh \
  entry-default-unsigned.hap harmony.p12 harmony.cer harmony.p7b debugKey
```

脚本通过 `HAP_SIGN_TOOL` 或 `DEVECO_SDK_HOME`/`OHOS_SDK_HOME` 定位签名工具，
口令只从环境变量读取，不会写入命令行历史或仓库。

base64 命令示例：

```bash
# Linux / macOS
base64 -w0 harmony.p12 > harmony.p12.b64
```

```powershell
# Windows PowerShell
[Convert]::ToBase64String([IO.File]::ReadAllBytes("harmony.p12")) | Set-Clipboard
```

## 安装到模拟器

模拟器不要求签名，可以直接安装 unsigned HAP（假设 `hdc` 已连接）：

```bash
hdc file send entry-default-unsigned.hap /data/local/tmp/entry-default-unsigned.hap
hdc shell bm install -p /data/local/tmp/entry-default-unsigned.hap
hdc shell aa start -a EntryAbility -b com.qingyu.stack.mono_dash -m entry
```

真机安装必须使用 AGC 签名后的 `entry-default-signed.hap`，且设备 UDID 在 Profile 中。

## 已知限制

- **签名**：`hvigor` 在未配置签名时会报错退出，但仍产出
  `entry-default-unsigned.hap`。配置 AGC 签名 Secrets 后，工作流用
  `hap-sign-tool.jar` 生成 `entry-default-signed.hap`；模拟器安装不需要签名，
  真机安装需要 Profile 中包含设备 UDID。
- **插件**：只有声明了 `ohos` 实现的插件才会被注册。当前依赖中的
  `flutter_inappwebview`、`flutter_secure_storage`、`file_picker`、`share_plus`、
  `local_auth`、`package_info_plus`、`dynamic_app_icon_flutter_plus` 等需要逐一核对
  OHOS 支持；缺失实现的插件会在运行时报 `MissingPluginException`。构建成功不代表
  这些能力可用。
- **第三方 Dart 包**：`modal_bottom_sheet` 与 `xterm` 的 `TargetPlatform` switch 缺少
  OHOS 分支，工作流在 pub cache 中临时打补丁；长期方案是使用带 OHOS 适配的分支或
  等待上游支持。
- **工程目录**：`ohos/` 目前由 CI 现场生成，仓库里没有提交。若要长期维护鸿蒙工程
  （图标、权限、签名配置），应在本机用 OHOS Flutter SDK 生成后提交。
- **未验证**：尚未在鸿蒙模拟器或真机上安装运行；网络、文件、WebView、安全存储等
  核心能力都还没有在 OHOS 上验证。

## 后续建议

1. 为缺失 OHOS 实现的插件寻找社区适配版本或替换方案。
2. 配置签名 Secrets，在真机上验证网络、文件、WebView、安全存储等核心能力。
3. 把 `ohos/` 工程与权限、图标配置纳入仓库。
4. 稳定后再考虑把鸿蒙 HAP 纳入正式发布流程。
