# 鸿蒙（HarmonyOS / OpenHarmony）打包探索

> 状态：实验性。鸿蒙包不参与正式发布，也不会影响 Android / iOS / Windows 的构建。
>
> 已验证：工作流可以产出 **unsigned HAP**（debug，约 218 MB，包含 arm64-v8a 与
> x86_64 引擎和 `kernel_blob.bin`）。尚未签名，也未在真机/模拟器安装运行。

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

## 已知限制

- **签名**：`hvigor` 在未配置签名时会报错退出，但仍产出
  `entry-default-unsigned.hap`。安装到真机或上架 AppGallery 需要华为开发者账号、
  应用证书与 Profile，签名材料不能提交到仓库，应放在 Actions Secrets。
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

