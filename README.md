# FeatherStack

Language: English | [简体中文](README.zh-CN.md)

**FeatherStack** (Chinese: **清羽运维栈**, short name **羽栈**) is an
open-source, third-party mobile management client for
[1Panel](https://github.com/1Panel-dev/1Panel) and
[Baota / aaPanel](https://www.bt.cn/).

Connect to your own panels and manage daily operations from your phone with a
focused, native interface.

> FeatherStack is an independent third-party client maintained by qingyu. It is
> not an official 1Panel or Baota product and is not affiliated with, endorsed
> by, or sponsored by 1Panel or Baota.

## Features

- Monitor CPU, memory, disk, network traffic, load, uptime, and host details
- Manage websites, domains, HTTPS certificates, logs, and website configuration
- Browse, upload, download, edit, move, compress, decompress, share, and delete
  server files
- Work with databases, containers, images, compose projects, and app updates
- View system, login, operation, SSH, website, container, and task logs
- Open terminal sessions and manage SSH-related settings
- Manage backups, snapshots, cron jobs, firewall rules, processes, runtimes, and
  toolbox tasks
- Add unlimited 1Panel, Baota / aaPanel, and SSH servers and switch between them
  from a mobile-first interface
- **1Panel Professional multi-node support**: adding a Pro panel automatically
  detects its license and child nodes, groups them into one card, and routes
  every request to the selected node with 1Panel's `CurrentNode` header
- **Read-only Pro dashboards** for WAF, website monitoring, operations reports,
  tamper protection, and resource sync (shown when the panel exposes the APIs)
- Manual edition override in the panel editor for panels where auto-detection is
  not appropriate
- **Baota / aaPanel support**: signed Panel API authentication with a dedicated
  connection test, system overview, sites, databases, Docker containers, and
  cron jobs. Unsupported panel versions or missing permissions are reported
  explicitly instead of being shown as zero values
- **Container upgrade with forced pull**: refresh the same tag only when you
  explicitly enable it, with a preview of the affected containers, a rebuild
  warning, and the task log kept open for progress and failures
- **Update checks**: on launch, the app checks GitHub Releases (including
  pre-release builds) and offers the release page when a newer version is
  available; check manually from Settings

## Open Source

FeatherStack is developed as an open-source project. You can review the source
code, follow development, report issues, and contribute through this repository.

- Source code: <https://github.com/qingyu-org/Stack>
- Historical upstream: <https://github.com/nowubh/Mono-Dash> (kept as an
  acknowledgement, not the current source repository)

## Acknowledgements

FeatherStack is built on **Mono Dash**, an open-source third-party 1Panel client
created by its original author and contributors. We thank them for their work.
This fork keeps the upstream commit history and remains licensed under GPL-3.0.
The "Mono Dash" name and any upstream marks belong to their respective owners.

## Unlimited Servers

This fork removes the upstream one-server limit and the in-app purchase flow.
All server slots and the Professional feature entries are available without an
account, activation code, or license purchase. Access to 1Panel Professional
APIs still depends on the license and permissions of the panel you connect to.

## Privacy and Data

FeatherStack stores server connection settings on your device and connects directly
to the 1Panel or Baota servers you configure. FeatherStack does not operate a
backend for collecting your panel data.

Read the full policies:

- [Privacy Policy](PRIVACY.md) | [隐私政策](PRIVACY.zh-CN.md)
- [Terms of Use](TERMS.md) | [使用条款](TERMS.zh-CN.md)

## Important Notice

Use FeatherStack only with servers you own, administer, or are authorized to
access. Server management actions can affect websites, databases, containers,
files, backups, firewall rules, scheduled jobs, and other production resources.
Review destructive operations carefully and keep independent backups of
important data.

FeatherStack depends on the 1Panel and Baota APIs and may not be compatible with
every panel version, plugin, server configuration, or deployment environment.
Baota's Panel API can change between versions; features that a panel does not
expose are reported as unsupported.

## Development

This repository contains the Flutter client source code.

### Requirements

- Flutter SDK with Dart compatible with `^3.11.1`
- Xcode for iOS builds
- Android Studio and Android SDK for Android builds

### Run Locally

```bash
flutter pub get
flutter run
```

### Checks

```bash
flutter analyze
flutter test
```

## Project Links

- Repository: <https://github.com/qingyu-org/Stack>
- Privacy Policy: <https://github.com/qingyu-org/Stack/blob/main/PRIVACY.md>
- Terms of Use: <https://github.com/qingyu-org/Stack/blob/main/TERMS.md>
- 1Panel: <https://github.com/1Panel-dev/1Panel>
- Baota Panel API: <https://docs.bt.cn/user-guide/config/common/panel-api/>

## License

This project is licensed under the GNU General Public License v3.0. See
[LICENSE](LICENSE) for details.
