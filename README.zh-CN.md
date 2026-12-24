# RuiPanel

语言：[English](README.md) | 简体中文

**RuiPanel**（原名 **羽栈** / **FeatherStack**，全名 **清羽运维栈**）是一个开源的
1Panel、宝塔/aaPanel 第三方移动端管理客户端。

你可以连接自己拥有或有权管理的面板服务器，并在手机上通过更聚焦的原生界面完成日常运维操作。

> RuiPanel 是独立的第三方客户端，由 qingyu 维护，不是 1Panel 或宝塔官方产品，也不隶属于、
> 不代表、不受 1Panel 或宝塔认可或赞助。

## 功能特性

- 监控 CPU、内存、磁盘、网络流量、负载、运行时间和主机信息
- 管理网站、域名、HTTPS 证书、日志和网站配置
- 浏览、上传、下载、编辑、移动、压缩、解压、分享和删除服务器文件
- 管理数据库、容器、镜像、Compose 项目和应用更新
- 查看系统日志、登录日志、操作日志、SSH 日志、网站日志、容器日志和任务日志
- 打开终端会话，并管理 SSH 相关设置
- 管理备份、快照、计划任务、防火墙规则、进程、运行环境和工具箱任务
- 无限制添加 1Panel、宝塔/aaPanel 与 SSH 服务器，并通过移动端优先的界面快速切换
- **1Panel 专业版多机管理**：添加专业版面板后自动识别授权并拉取子节点，
  以“面板组”卡片展示；所有请求通过 1Panel 的 `CurrentNode` 请求头路由到
  当前节点
- **专业版只读看板**：WAF、网站监控、运维报表、网站防篡改、资源同步
  （面板开放对应接口时显示）
- 在面板编辑页可手动覆盖“自动检测 / 社区版 / 专业版”
- **宝塔/aaPanel 支持**：使用官方 Panel API 签名鉴权，提供专属连接测试、
  系统概览、站点、数据库、Docker 容器和计划任务。面板版本不支持或权限不足时
  明确提示，而不是显示为零值
- **容器升级与强制拉取**：只有显式开启“强制拉取”才会重新拉取同一标签的镜像；
  执行前预览受影响的容器并提示重建风险，任务进度与失败原因继续使用任务日志展示
- **更新检测**：启动时检查 GitHub Releases（包含预发行版），发现新版本后弹窗
  引导前往下载页；也可在设置中手动检查

## 开源

RuiPanel 作为开源项目开发。你可以在本仓库查看源码、关注开发进度、提交 Issue 或参与贡献。

- 源代码：<https://github.com/qingyu-org/Stack>
- 历史上游仓库：<https://github.com/nowubh/Mono-Dash>（仅作致谢，不是当前源码入口）

## 致谢

RuiPanel 基于 **Mono Dash** 二次开发。Mono Dash 是一个开源的 1Panel 第三方客户端，
感谢原作者与所有贡献者。本项目保留上游提交历史，并继续以 GPL-3.0 许可开源。
“Mono Dash”名称及相关标识归其各自权利人所有。

## 无限制服务器

本分支移除了上游的“单台服务器”限制与应用内购买流程。无需账号、激活码或
购买授权即可添加任意数量的服务器，并使用专业版功能入口。能否真正调用
1Panel 专业版接口，仍取决于所连接面板自身的授权与权限。

## 隐私与数据

RuiPanel 会将服务器连接设置保存在你的设备本地，并直接连接你配置的 1Panel 或宝塔服务器。RuiPanel 不运营用于收集你的面板服务器数据的后端服务。

请阅读完整政策：

- [Privacy Policy](PRIVACY.md) | [隐私政策](PRIVACY.zh-CN.md)
- [Terms of Use](TERMS.md) | [使用条款](TERMS.zh-CN.md)

## 重要说明

请仅将 RuiPanel 用于你拥有、管理或已获授权访问的服务器。服务器管理操作可能影响网站、数据库、容器、文件、备份、防火墙规则、计划任务和其他生产资源。请谨慎确认删除、修改、重启等高风险操作，并为重要数据保留独立备份。

RuiPanel 依赖 1Panel 与宝塔 API，不保证兼容所有面板版本、插件、服务器配置或部署环境。宝塔 Panel API 可能随版本变化，面板未开放的能力会明确显示为不支持。

## 开发

本仓库包含 Flutter 客户端源码。

### 环境要求

- Flutter SDK，Dart 版本需兼容 `^3.11.1`
- 构建 iOS 版本需要 Xcode
- 构建 Android 版本需要 Android Studio 和 Android SDK

### 本地运行

```bash
flutter pub get
flutter run
```

### 检查

```bash
flutter analyze
flutter test
```

## 项目链接

- 仓库：<https://github.com/qingyu-org/Stack>
- 隐私政策：<https://github.com/qingyu-org/Stack/blob/main/PRIVACY.md>
- 使用条款：<https://github.com/qingyu-org/Stack/blob/main/TERMS.md>
- 1Panel：<https://github.com/1Panel-dev/1Panel>
- 宝塔面板 API：<https://docs.bt.cn/user-guide/config/common/panel-api/>

## 许可证

本项目使用 GNU General Public License v3.0 许可证。详见 [LICENSE](LICENSE)。
