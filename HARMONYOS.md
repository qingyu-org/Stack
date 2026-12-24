# 鸿蒙（HarmonyOS / OpenHarmony）打包探索

> 状态：实验性。鸿蒙包已接入 Release 工作流，会作为可选产物随 Android 一起发布；
> HAP 构建失败时 Release 仍会发布 Android 包，并在日志中给出警告。
>
> 已验证：工作流可以产出 **unsigned HAP**（debug，约 218 MB，包含 arm64-v8a 与
> x86_64 引擎和 `kernel_blob.bin`）。核心插件（偏好设置、目录、安全存储、文件选择、
> URL、分享、应用信息、生物识别）已接入 OHOS 实现并通过编译。配置 AppGallery 签名
> Secrets 后，同一工作流会额外产出 `entry-default-signed.hap`。尚未在真机/模拟器
> 安装运行。

Flutter 官方尚未支持鸿蒙。当前可行路线是使用 OpenHarmony SIG 维护的 Flutter 分支，
配合 HarmonyOS Command Line Tools（hvigor / ohpm / SDK）构建 HAP。

## 工作流

`.github/workflows/harmonyos.yml` 既可以被 Release 工作流复用，也可以手动触发：

1. 打 `v*` 标签（或手动运行 Release）时，Release 会调用本工作流构建 `release` HAP。
2. 也可以在 Actions → **HarmonyOS HAP** → **Run workflow** 手动构建。
3. `flutter_ref` 默认 `oh-3.44.9-release`（Flutter 3.44.9 + OHOS 适配，Dart 3.12）。
4. `build_mode` 可选 `debug` / `release`。
5. 构建完成后下载 `harmonyos-<mode>-hap` 工件；材料齐全时同时包含
   `RuiPanel-<version>-ohos-signed.hap`，未配置签名时则是
   `RuiPanel-<version>-ohos-unsigned.hap`（当前版本为 `1.3.0-beta.14`）。

工作流会：

- 安装 JDK 21 与 HarmonyOS Command Line Tools 26.0.0；
- 克隆 OpenHarmony Flutter SDK，并为浅克隆补一个本地版本 tag；按 `flutter_ref`
  对应 commit 缓存 Flutter SDK（含 Dart SDK 与工具快照），命中缓存时跳过克隆和初始化；
- 为 `modal_bottom_sheet`、`xterm` 补 `TargetPlatform.ohos` 分支（仅构建期）；
- 用 `flutter create --platforms ohos` 生成 `ohos/` 工程；
- 用 `scripts/harmonyos/brand_ohos.py` 写入 `RuiPanel` 名称、品牌图标、
  `cc.boring_lab.monodash` bundleName 与 pubspec 版本；HAP 的 `versionCode`
  使用 `1000000 + pubspec build number`（当前 `1.3.0-beta.14+46` 对应 `1000046`），
  保证覆盖安装时递增；
- 用 OHOS 专用 fork 覆盖 `file_picker`、`flutter_secure_storage`（仅构建期）；
- 写入 `INTERNET` 与 `ACCESS_BIOMETRIC` 权限；
- 执行一次 `flutter build hap --no-codesign` 产出 unsigned HAP（避免重复执行 hvigor 打包）；
- 上传 HAP 与构建日志，并校验 HAP 确实存在。

## 功能打通状态

| 能力 | OHOS 实现 |
| --- | --- |
| 面板网络请求 / WebSocket | `dio`、`web_socket_channel`（纯 Dart）+ `INTERNET` 权限 |
| 本地设置 / 列表状态 | `shared_preferences_ohos` |
| 应用文档目录 / 缓存目录 | `path_provider_ohos` |
| API Key / SSH 凭据 | `flutter_secure_storage` OHOS fork；插件不可用时回退到 SharedPreferences |
| 文件选择 / 上传 / 证书导入 | `file_picker` OHOS fork |
| 打开外部链接 | `url_launcher_ohos` |
| 系统分享 | `share_plus_ohos` |
| 应用版本 / User-Agent | `package_info_plus_harmonyos` |
| 生物识别 / 应用锁 | `local_auth_ohos` + `ACCESS_BIOMETRIC` |
| 应用内 WebView | OHOS 无实现，MySQL 管理页改为打开系统浏览器；宝塔 Web 终端通过面板 `/webssh` 在应用内置终端中打开 |
| 动态 App 图标 | 仅 iOS 启用，OHOS 不调用 |

这些实现目前只完成了编译验证；网络、文件、安全存储、生物识别等需要在模拟器或真机上
实际点一遍，才算真正打通。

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
   `cc.boring_lab.monodash`（与 Android applicationId 一致）；
2. 生成 `.p12` 和 `.csr`，在 AGC 申请调试或发布证书 `.cer`；
3. 申请 Debug/Release Profile `.p7b`（Debug 要先把设备 UDID 加进去）；
4. 把 `.p12`、`.cer`、`.p7b` 分别 base64 后写入 Actions Secrets。

### 从零生成签名材料（CLI）

前置：JDK 17+ 的 `keytool`、华为开发者账号，以及 AGC 中 `bundleName` 为
`cc.boring_lab.monodash` 的鸿蒙应用。工作流固定使用 `SHA256withECDSA`，因此密钥必须是
ECC（P-256），不能用 RSA。

```bash
# 1. 生成 PKCS#12 密钥库（别名、口令自行替换）
keytool -genkeypair \
  -alias featherstack \
  -keyalg EC -groupname secp256r1 -sigalg SHA256withECDSA \
  -validity 9125 \
  -dname "CN=RuiPanel, O=qingyu, C=CN" \
  -keystore harmony.p12 -storetype PKCS12 \
  -storepass '你的密钥库口令' -keypass '你的密钥口令'

# 2. 用同一别名生成 CSR
keytool -certreq \
  -alias featherstack \
  -keystore harmony.p12 -storetype PKCS12 \
  -storepass '你的密钥库口令' -keypass '你的密钥口令' \
  -sigalg SHA256withECDSA \
  -file harmony.csr
```

然后在 AGC 完成签发：

1. **证书**：上传 `harmony.csr`，选择调试或发布证书，下载 `.cer`；
2. **Profile**：选择刚创建的应用与证书；调试 Profile 先加入测试设备的 UDID，
   发布 Profile 不需要；下载 `.p7b`；
3. 确认 `keytool -list -v -keystore harmony.p12 -storetype PKCS12` 中的别名与
   `HARMONYOS_KEY_ALIAS` 完全一致。

DevEco Studio 的「自动生成签名」也能得到同一套材料（默认别名通常是 `debugKey`），
适合先在本机真机调试；CI 发布建议用上面的 CLI 流程自己保管口令。

工作流识别的 Secrets（仓库 Settings → Secrets and variables → Actions）：

| Secret | 内容 |
| --- | --- |
| `HARMONYOS_KEYSTORE_BASE64` | `.p12` 的 base64 |
| `HARMONYOS_CERT_BASE64` | `.cer` 的 base64 |
| `HARMONYOS_PROFILE_BASE64` | `.p7b` 的 base64 |
| `HARMONYOS_KEY_ALIAS` | 密钥别名 |
| `HARMONYOS_KEYSTORE_PASSWORD` | 密钥库口令 |
| `HARMONYOS_KEY_PASSWORD` | 密钥口令（留空则复用密钥库口令） |

配置齐全后工作流会调用 SDK 自带的 `hap-sign-tool.jar`，生成
`entry-default-signed.hap` 并打包为签名 HAP；变量不存在或不全时输出
GitHub Actions warning，跳过签名，继续产出 unsigned HAP。签名材料不要提交到仓库。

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
hdc shell aa start -a EntryAbility -b cc.boring_lab.monodash -m entry
```

真机安装必须使用 AGC 签名后的 `entry-default-signed.hap`，且设备 UDID 在 Profile 中。

## 已知限制

- **签名**：`hvigor` 在未配置签名时会报错退出，但仍产出
  `entry-default-unsigned.hap`。配置 AGC 签名 Secrets 后，工作流用
  `hap-sign-tool.jar` 生成 `entry-default-signed.hap`；模拟器安装不需要签名，
  真机安装需要 Profile 中包含设备 UDID。
- **插件**：核心插件已接入 OHOS 实现，但 `flutter_inappwebview` 仍没有 OHOS 版本，
  MySQL 管理页在 OHOS 上改为打开系统浏览器；宝塔 Web 终端通过面板自身的
  `/webssh` 通道在应用内置 xterm 终端中打开（使用已保存的宝塔 API 密钥鉴权，
  不依赖 SSH 密码）；`dynamic_app_icon_flutter_plus` 仅 iOS 使用。若其他插件在运行时
  抛出 `MissingPluginException`，会走代码里的降级路径。
- **安全存储**：OHOS 使用 `flutter_secure_storage` fork；如果插件注册失败，
  `StorageService` 会回退到 SharedPreferences，并在调试日志中明确提示（API Key 此时
  不是加密存储）。
- **第三方 Dart 包**：`modal_bottom_sheet` 与 `xterm` 的 `TargetPlatform` switch 缺少
  OHOS 分支，工作流在 pub cache 中临时打补丁；长期方案是使用带 OHOS 适配的分支或
  等待上游支持。
- **工程目录**：`ohos/` 目前由 CI 现场生成，仓库里没有提交。若要长期维护鸿蒙工程
  （图标、权限、签名配置），应在本机用 OHOS Flutter SDK 生成后提交。
- **未验证**：尚未在鸿蒙模拟器或真机上安装运行；网络、文件、安全存储、生物识别等
  核心能力都还没有在 OHOS 上实际验证。

## 后续建议

1. 在模拟器上安装 unsigned HAP，先确认能启动、能添加面板、能请求数据。
2. 配置签名 Secrets，在真机上验证文件选择、安全存储、生物识别和 SSH 终端。
3. 把 `ohos/` 工程与权限、图标配置纳入仓库。
4. 稳定后再考虑把鸿蒙 HAP 纳入正式发布流程。
