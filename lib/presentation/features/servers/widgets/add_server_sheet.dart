import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../../../../core/localization/l10n_x.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/server_host_normalizer.dart';
import '../../../../core/widgets/app_toggle_switch.dart';
import '../../../../data/repositories_impl/server_repository_impl.dart';
import '../../../../data/services/ssh/ssh_connection.dart';
import '../../../../data/services/ssh/ssh_connection_manager.dart';
import '../../../../domain/entities/panel_probe_result.dart';
import '../../../../domain/entities/panel_type.dart';
import '../../../../domain/entities/server.dart';
import '../../../../domain/entities/server_connection_config.dart';
import '../../../../domain/entities/ssh_credentials.dart';
import '../../../common/app_toast.dart';
import '../../../common/components/action_sheet_launcher.dart';
import '../../../common/components/action_sheet_scaffold.dart';
import '../../../common/components/cupertino_grouped_form.dart';
import '../providers/servers_provider.dart';
import '../providers/ssh_servers_provider.dart';
import 'panel_type_picker_sheet.dart';

/// 添加 / 编辑服务器弹窗。
///
/// 一台服务器只生成一张卡片，但可以同时启用 SSH、宝塔面板与 1Panel 中的
/// 任意 1～3 种连接方式。名称和主机地址是公共字段，各协议的端口、HTTPS、
/// 认证信息放在各自的分组框里。
class AddServerSheet extends ConsumerStatefulWidget {
  const AddServerSheet({super.key, this.server, this.initialPanelType});

  final Server? server;

  /// 仅用于兼容旧调用/测试；新建服务器时由用户手动打开分组开关。
  final PanelType? initialPanelType;

  static Future<void> show(
    BuildContext context, {
    PanelType? panelType,
  }) {
    return showActionSheet(
      context: context,
      expand: false,
      builder: (context) => AddServerSheet(initialPanelType: panelType),
    );
  }

  static Future<void> edit(BuildContext context, Server server) {
    return showActionSheet(
      context: context,
      expand: false,
      builder: (context) => AddServerSheet(server: server),
    );
  }

  @override
  ConsumerState<AddServerSheet> createState() => _AddServerSheetState();
}

class _AddServerSheetState extends ConsumerState<AddServerSheet> {
  final _nameController = TextEditingController();
  final _hostController = TextEditingController();

  // SSH
  final _sshPortController = TextEditingController(text: '22');
  final _sshUserController = TextEditingController(text: 'root');
  final _sshPasswordController = TextEditingController();
  final _sshPrivateKeyController = TextEditingController();
  final _sshPassphraseController = TextEditingController();
  bool _sshEnabled = false;
  bool _sshWasEnabled = false;
  bool _obscureSshPassword = true;
  bool _resetSshHostKey = false;
  SshAuthType _sshAuthType = SshAuthType.password;
  SshAuthType _initialSshAuthType = SshAuthType.password;
  SshCredentials? _existingSshCredentials;
  bool _sshCredentialsLoading = false;

  // 1Panel
  final _onePanelPortController = TextEditingController(text: '10000');
  final _onePanelApiKeyController = TextEditingController();
  bool _onePanelEnabled = false;
  bool _onePanelWasEnabled = false;
  bool _onePanelIsHttps = false;
  bool _onePanelAllowInsecureConnections = false;
  bool _obscureOnePanelApiKey = true;
  bool _onePanelApiKeyLoading = false;
  PanelEditionOverride _onePanelEditionOverride = PanelEditionOverride.auto;

  // 宝塔
  final _baotaPortController = TextEditingController(text: '8888');
  final _baotaApiKeyController = TextEditingController();
  bool _baotaEnabled = false;
  bool _baotaWasEnabled = false;
  bool _baotaIsHttps = false;
  bool _baotaAllowInsecureConnections = false;
  bool _obscureBaotaApiKey = true;
  bool _baotaApiKeyLoading = false;
  PanelEditionOverride _baotaEditionOverride = PanelEditionOverride.auto;

  final _nameFocusNode = FocusNode();
  final _hostFocusNode = FocusNode();

  CancelToken? _connectionCancelToken;
  bool _isLoading = false;
  PanelType _selectedProtocol = PanelType.bareMetal;

  String _existingOnePanelApiKey = '';
  String _existingBaotaApiKey = '';

  bool get _isEditing => widget.server != null;

  PanelType? get _soleEnabledType {
    if (!_sshEnabled && !_onePanelEnabled && _baotaEnabled) {
      return PanelType.baota;
    }
    if (!_sshEnabled && _onePanelEnabled && !_baotaEnabled) {
      return PanelType.onePanel;
    }
    if (_sshEnabled && !_onePanelEnabled && !_baotaEnabled) {
      return PanelType.bareMetal;
    }
    return null;
  }

  bool get _hasPreviousHostKey =>
      widget.server != null && widget.server!.sshHostKey.trim().isNotEmpty;

  @override
  void initState() {
    super.initState();
    final server = widget.server;
    if (server == null) {
      final initial = widget.initialPanelType;
      if (initial == PanelType.bareMetal) {
        _sshEnabled = true;
        _selectedProtocol = PanelType.bareMetal;
      } else if (initial == PanelType.baota) {
        _baotaEnabled = true;
        _selectedProtocol = PanelType.baota;
      } else if (initial == PanelType.onePanel) {
        _onePanelEnabled = true;
        _selectedProtocol = PanelType.onePanel;
      }
      _sshWasEnabled = _sshEnabled;
      _onePanelWasEnabled = _onePanelEnabled;
      _baotaWasEnabled = _baotaEnabled;
      return;
    }
    _nameController.text = server.name ?? '';
    _hostController.text = server.host;
    _sshEnabled = server.sshEnabled;
    _onePanelEnabled = server.onePanelEnabled;
    _baotaEnabled = server.baotaEnabled;
    _sshWasEnabled = _sshEnabled;
    _onePanelWasEnabled = _onePanelEnabled;
    _baotaWasEnabled = _baotaEnabled;
    if (server.sshEnabled) {
      _selectedProtocol = PanelType.bareMetal;
    } else if (server.baotaEnabled) {
      _selectedProtocol = PanelType.baota;
    } else if (server.onePanelEnabled) {
      _selectedProtocol = PanelType.onePanel;
    }
    _sshPortController.text = server.sshPort.toString();
    _sshUserController.text = server.sshUsername;
    _sshAuthType = server.sshAuthType;
    _initialSshAuthType = server.sshAuthType;
    _onePanelPortController.text = server.onePanelPort.toString();
    _onePanelIsHttps = server.onePanelIsHttps;
    _onePanelAllowInsecureConnections =
        server.onePanelAllowInsecureConnections;
    _onePanelEditionOverride = server.onePanelEditionOverride;
    _baotaPortController.text = server.baotaPort.toString();
    _baotaIsHttps = server.baotaIsHttps;
    _baotaAllowInsecureConnections = server.baotaAllowInsecureConnections;
    _baotaEditionOverride = server.baotaEditionOverride;
    _loadStoredSecrets(server);
  }

  Future<void> _loadStoredSecrets(Server server) async {
    setState(() {
      _sshCredentialsLoading = server.sshEnabled;
      _onePanelApiKeyLoading = server.onePanelEnabled;
      _baotaApiKeyLoading = server.baotaEnabled;
    });
    try {
      final repository = ref.read(serverRepositoryProvider);
      if (server.onePanelEnabled) {
        final key = await repository.getPanelApiKey(
          server.id,
          PanelType.onePanel,
        );
        if (!mounted) return;
        _existingOnePanelApiKey = key ?? '';
        if (_onePanelApiKeyController.text.isEmpty) {
          _onePanelApiKeyController.text = _existingOnePanelApiKey;
        }
      }
      if (server.baotaEnabled) {
        final key = await repository.getPanelApiKey(
          server.id,
          PanelType.baota,
        );
        if (!mounted) return;
        _existingBaotaApiKey = key ?? '';
        if (_baotaApiKeyController.text.isEmpty) {
          _baotaApiKeyController.text = _existingBaotaApiKey;
        }
      }
      if (server.sshEnabled) {
        final credentials = await repository.getSshCredentials(server.id);
        if (!mounted) return;
        _existingSshCredentials = credentials;
      }
    } catch (error) {
      if (mounted) {
        showAppErrorToast(
          context.l10n.servers_apiKeyReadFailed,
          description: '$error',
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _sshCredentialsLoading = false;
          _onePanelApiKeyLoading = false;
          _baotaApiKeyLoading = false;
        });
      }
    }
  }

  @override
  void dispose() {
    _connectionCancelToken?.cancel('Sheet disposed');
    _nameController.dispose();
    _hostController.dispose();
    _sshPortController.dispose();
    _sshUserController.dispose();
    _sshPasswordController.dispose();
    _sshPrivateKeyController.dispose();
    _sshPassphraseController.dispose();
    _onePanelPortController.dispose();
    _onePanelApiKeyController.dispose();
    _baotaPortController.dispose();
    _baotaApiKeyController.dispose();
    _nameFocusNode.dispose();
    _hostFocusNode.dispose();
    super.dispose();
  }

  void _cancel() {
    _connectionCancelToken?.cancel('User cancelled connection test');
    if (_isLoading) return;
    Navigator.of(context).pop();
  }

  Future<void> _importPrivateKey() async {
    try {
      final files = await FilePicker.pickFiles(type: FileType.any);
      if (files.isEmpty) return;
      final bytes = await files.first.readAsBytes();
      final text = utf8.decode(bytes, allowMalformed: true).trim();
      if (!mounted) return;
      _sshPrivateKeyController.text = text;
      setState(() => _sshAuthType = SshAuthType.privateKey);
      showAppSuccessToast(context.l10n.ssh_keyImported);
    } catch (error) {
      if (mounted) {
        showAppErrorToast(
          context.l10n.ssh_keyImportFailed,
          description: '$error',
        );
      }
    }
  }

  (ServerAddressInput, String?) _parseHostInput() {
    final raw = _hostController.text.trim();
    var hostInput = raw;
    String? inlineUser;
    if (_sshEnabled) {
      var sshRaw = raw.replaceFirst(RegExp(r'^ssh://', caseSensitive: false), '');
      final at = sshRaw.lastIndexOf('@');
      if (at > 0) {
        inlineUser = sshRaw.substring(0, at).trim();
        sshRaw = sshRaw.substring(at + 1);
      }
      hostInput = sshRaw;
    }
    return (parseServerAddressInput(hostInput), inlineUser);
  }

  int? _resolvePort(String text, int fallback) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return fallback;
    return int.tryParse(trimmed);
  }

  SshCredentials _buildSshCredentials() {
    final sameAuthType =
        _isEditing &&
        _sshWasEnabled &&
        _sshAuthType == _initialSshAuthType &&
        _existingSshCredentials != null;
    final password = _sshPasswordController.text.isEmpty && sameAuthType
        ? _existingSshCredentials!.password
        : _sshPasswordController.text;
    final privateKey = _sshPrivateKeyController.text.trim().isEmpty &&
            sameAuthType
        ? _existingSshCredentials!.privateKey
        : _sshPrivateKeyController.text.trim();
    final passphrase = _sshPassphraseController.text.isEmpty && sameAuthType
        ? _existingSshCredentials!.passphrase
        : _sshPassphraseController.text;
    return SshCredentials(
      password: password,
      privateKey: privateKey,
      passphrase: passphrase,
    );
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    final l10n = context.l10n;

    if (!_sshEnabled && !_onePanelEnabled && !_baotaEnabled) {
      showAppErrorToast(l10n.servers_selectAtLeastOneProtocol);
      return;
    }

    final (address, inlineSshUser) = _parseHostInput();
    final host = address.host;
    if (host.isEmpty) {
      showAppErrorToast(l10n.servers_hostRequired);
      return;
    }
    if (address.isPortInvalid) {
      showAppErrorToast(l10n.servers_portInvalid);
      return;
    }
    // 地址里显式写的端口只用于单一连接方式；同时启用多种协议时端口各自独立，
    // 以各分组框里的端口字段为准，避免 SSH 与面板被误用同一个端口。
    final embeddedPort = _soleEnabledType == null ? null : address.port;

    var sshPort = 22;
    var sshUser = 'root';
    SshCredentials? sshCredentials;
    if (_sshEnabled) {
      final resolved =
          embeddedPort ?? _resolvePort(_sshPortController.text, 22);
      if (resolved == null || resolved < 1 || resolved > 65535) {
        showAppErrorToast(l10n.servers_portInvalid);
        return;
      }
      sshPort = resolved;
      sshUser = inlineSshUser?.isNotEmpty == true
          ? inlineSshUser!
          : _sshUserController.text.trim();
      if (sshUser.isEmpty) {
        showAppErrorToast(l10n.ssh_userRequired);
        return;
      }
      sshCredentials = _buildSshCredentials();
      if (_sshAuthType == SshAuthType.password &&
          sshCredentials.password.isEmpty) {
        showAppErrorToast(l10n.ssh_passwordRequired);
        return;
      }
      if (_sshAuthType == SshAuthType.privateKey &&
          sshCredentials.privateKey.isEmpty) {
        showAppErrorToast(l10n.ssh_privateKeyRequired);
        return;
      }
    }

    var onePanelPort = 10000;
    var onePanelIsHttps = false;
    var onePanelApiKey = '';
    if (_onePanelEnabled) {
      final resolved =
          embeddedPort ?? _resolvePort(_onePanelPortController.text, 10000);
      if (resolved == null || resolved < 1 || resolved > 65535) {
        showAppErrorToast(l10n.servers_portInvalid);
        return;
      }
      onePanelPort = resolved;
      onePanelIsHttps = address.isHttps ?? _onePanelIsHttps;
      final typedKey = _onePanelApiKeyController.text;
      onePanelApiKey = typedKey.isEmpty && _isEditing && _onePanelWasEnabled
          ? _existingOnePanelApiKey
          : typedKey;
      if (onePanelApiKey.trim().isEmpty) {
        showAppErrorToast(l10n.servers_apiKeyRequired);
        return;
      }
    }

    var baotaPort = 8888;
    var baotaIsHttps = false;
    var baotaApiKey = '';
    if (_baotaEnabled) {
      final resolved =
          embeddedPort ?? _resolvePort(_baotaPortController.text, 8888);
      if (resolved == null || resolved < 1 || resolved > 65535) {
        showAppErrorToast(l10n.servers_portInvalid);
        return;
      }
      baotaPort = resolved;
      baotaIsHttps = address.isHttps ?? _baotaIsHttps;
      final typedKey = _baotaApiKeyController.text;
      baotaApiKey = typedKey.isEmpty && _isEditing && _baotaWasEnabled
          ? _existingBaotaApiKey
          : typedKey;
      if (baotaApiKey.trim().isEmpty) {
        showAppErrorToast(l10n.servers_apiKeyRequired);
        return;
      }
    }

    final previous = widget.server;
    final sshHostChanged =
        previous == null ||
        !_sshWasEnabled ||
        previous.host != host ||
        previous.sshPort != sshPort;
    final expectedSshHostKey = previous == null || _resetSshHostKey ||
            sshHostChanged
        ? ''
        : previous.sshHostKey;

    final cancelToken = CancelToken();
    _connectionCancelToken = cancelToken;
    setState(() => _isLoading = true);

    SshConnection? probeConnection;
    String? pinnedHostKey;
    try {
      if (_sshEnabled) {
        final probeServer = Server()
          ..host = host
          ..port = sshPort
          ..sshPort = sshPort
          ..panelType = PanelType.bareMetal
          ..sshUsername = sshUser
          ..sshAuthType = _sshAuthType
          ..sshHostKey = expectedSshHostKey;
        probeConnection = await SshConnection.connect(
          server: probeServer,
          credentials: sshCredentials!,
          onPinHostKey: (fingerprint) async {
            pinnedHostKey = fingerprint;
          },
        );
        final result = await probeConnection.run(
          'echo __ft_ssh_ok__',
          timeout: const Duration(seconds: 8),
        );
        if (!result.stdout.contains('__ft_ssh_ok__')) {
          throw SshConnectionException('服务器未返回预期结果', result.stderr.trim());
        }
        if (!mounted) return;
      }

      PanelProbeResult? onePanelProbe;
      if (_onePanelEnabled) {
        final shouldTest =
            !_isEditing ||
            !_onePanelWasEnabled ||
            _onePanelApiKeyController.text.isNotEmpty;
        if (shouldTest) {
          onePanelProbe = await ref
              .read(serversNotifierProvider.notifier)
              .testConnection(
                host: host,
                port: onePanelPort,
                apiKey: onePanelApiKey,
                panelType: PanelType.onePanel,
                isHttps: onePanelIsHttps,
                allowInsecureConnections: _onePanelAllowInsecureConnections,
                cancelToken: cancelToken,
              );
        }
      }
      if (cancelToken.isCancelled) return;

      PanelProbeResult? baotaProbe;
      if (_baotaEnabled) {
        final shouldTest =
            !_isEditing ||
            !_baotaWasEnabled ||
            _baotaApiKeyController.text.isNotEmpty;
        if (shouldTest) {
          baotaProbe = await ref
              .read(serversNotifierProvider.notifier)
              .testConnection(
                host: host,
                port: baotaPort,
                apiKey: baotaApiKey,
                panelType: PanelType.baota,
                isHttps: baotaIsHttps,
                allowInsecureConnections: _baotaAllowInsecureConnections,
                cancelToken: cancelToken,
              );
        }
      }
      if (cancelToken.isCancelled) return;

      final config = ServerConnectionConfig(
        name: _nameController.text.trim(),
        host: host,
        sshEnabled: _sshEnabled,
        sshPort: sshPort,
        sshUsername: sshUser,
        sshAuthType: _sshAuthType,
        sshHostKey: _sshEnabled
            ? (pinnedHostKey ?? expectedSshHostKey)
            : '',
        sshCredentials: sshCredentials,
        onePanelEnabled: _onePanelEnabled,
        onePanelPort: onePanelPort,
        onePanelIsHttps: onePanelIsHttps,
        onePanelAllowInsecureConnections: _onePanelAllowInsecureConnections,
        onePanelApiKey: _onePanelEnabled ? onePanelApiKey : '',
        onePanelProbe: onePanelProbe,
        onePanelEditionOverride: _onePanelEditionOverride,
        baotaEnabled: _baotaEnabled,
        baotaPort: baotaPort,
        baotaIsHttps: baotaIsHttps,
        baotaAllowInsecureConnections: _baotaAllowInsecureConnections,
        baotaApiKey: _baotaEnabled ? baotaApiKey : '',
        baotaProbe: baotaProbe,
        baotaEditionOverride: _baotaEditionOverride,
      );

      final notifier = ref.read(serversNotifierProvider.notifier);
      int? savedId;

      if (_isEditing) {
        savedId = previous!.id;
        await notifier.saveServerWithConnections(
          serverId: savedId,
          config: config,
        );
      } else if (_soleEnabledType == PanelType.onePanel ||
          _soleEnabledType == PanelType.baota) {
        final panelType = _soleEnabledType!;
        final isBaota = panelType == PanelType.baota;
        await notifier.addServer(
          name: config.name,
          host: config.host,
          port: isBaota ? baotaPort : onePanelPort,
          apiKey: isBaota ? baotaApiKey : onePanelApiKey,
          panelType: panelType,
          isHttps: isBaota ? baotaIsHttps : onePanelIsHttps,
          allowInsecureConnections: isBaota
              ? _baotaAllowInsecureConnections
              : _onePanelAllowInsecureConnections,
          probe: isBaota ? baotaProbe : onePanelProbe,
        );
        final servers = ref.read(serversNotifierProvider).valueOrNull;
        if (servers != null) {
          for (final server in servers.reversed) {
            if (server.host == host && server.panelType == panelType) {
              savedId = server.id;
              break;
            }
          }
        }
      } else {
        savedId = await notifier.saveServerWithConnections(
          serverId: null,
          config: config,
        );
      }

      await probeConnection?.close();
      probeConnection = null;
      final savedServerId = savedId;
      if (savedServerId != null) {
        if (_sshEnabled || (previous?.sshEnabled ?? false)) {
          ref.read(sshConnectionManagerProvider).invalidate(savedServerId);
        }
        ref.invalidate(serversNotifierProvider);
        ref.invalidate(serverDashboardSnapshotProvider(savedServerId));
        ref.invalidate(sshDashboardSnapshotProvider(savedServerId));
      } else {
        ref.invalidate(serversNotifierProvider);
      }
      if (!mounted) return;
      showAppSuccessToast(
        _isEditing ? l10n.servers_saved : l10n.servers_added,
      );
      Navigator.of(context).pop();
    } catch (error) {
      if (cancelToken.isCancelled) return;
      if (!mounted) return;
      if (error is SshHostKeyMismatchException) {
        showAppErrorToast(
          l10n.ssh_hostKeyMismatchTitle,
          description: l10n.ssh_hostKeyMismatchMessage,
        );
      } else if (error is SshConnectionException) {
        showAppErrorToast(l10n.ssh_connectFailed, description: '$error');
      } else {
        showAppErrorToast(
          l10n.servers_connectionFailed,
          description: l10n.servers_connectionFailedDescription('$error'),
        );
      }
    } finally {
      await probeConnection?.close();
      if (identical(_connectionCancelToken, cancelToken)) {
        _connectionCancelToken = null;
      }
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _handleHostTextChanged(String value) {
    final address = parseServerAddressInput(value);
    var needsRebuild = false;
    final detectedPort = address.port;
    if (detectedPort != null) {
      final portText = detectedPort.toString();
      if (_sshPortController.text != portText) {
        _sshPortController.text = portText;
      }
      if (_onePanelPortController.text != portText) {
        _onePanelPortController.text = portText;
      }
      if (_baotaPortController.text != portText) {
        _baotaPortController.text = portText;
      }
    }
    final detectedHttps = address.isHttps;
    if (detectedHttps != null) {
      if (_onePanelIsHttps != detectedHttps) {
        _onePanelIsHttps = detectedHttps;
        if (!detectedHttps) _onePanelAllowInsecureConnections = false;
        needsRebuild = true;
      }
      if (_baotaIsHttps != detectedHttps) {
        _baotaIsHttps = detectedHttps;
        if (!detectedHttps) _baotaAllowInsecureConnections = false;
        needsRebuild = true;
      }
    }
    if (needsRebuild) setState(() {});
  }

  void _setAllowInsecure(bool value, PanelType type) {
    if (!value) {
      setState(() {
        if (type == PanelType.baota) {
          _baotaAllowInsecureConnections = false;
        } else {
          _onePanelAllowInsecureConnections = false;
        }
      });
      return;
    }
    showCupertinoDialog<void>(
      context: context,
      builder: (context) => CupertinoAlertDialog(
        title: Text(context.l10n.settings_insecure_confirmTitle),
        content: Text(context.l10n.settings_insecure_confirmContent),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(context.l10n.common_cancel),
          ),
          CupertinoDialogAction(
            isDestructiveAction: true,
            onPressed: () {
              Navigator.of(context).pop();
              setState(() {
                if (type == PanelType.baota) {
                  _baotaAllowInsecureConnections = true;
                } else {
                  _onePanelAllowInsecureConnections = true;
                }
              });
            },
            child: Text(context.l10n.settings_insecure_enable),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final soleType = _soleEnabledType;
    final selectedIsSsh = _selectedProtocol == PanelType.bareMetal;
    final selectedIsBaota = _selectedProtocol == PanelType.baota;
    final selectedEnabled = selectedIsSsh
        ? _sshEnabled
        : selectedIsBaota
        ? _baotaEnabled
        : _onePanelEnabled;
    final selectedToggleKey = ValueKey(
      selectedIsSsh
          ? 'protocol-toggle-ssh'
          : selectedIsBaota
          ? 'protocol-toggle-baota'
          : 'protocol-toggle-1panel',
    );
    final selectedFields = selectedIsSsh
        ? _buildSshFields()
        : selectedIsBaota
        ? _buildBaotaFields()
        : _buildOnePanelFields();
    final selectedExtra = selectedIsSsh || !_isEditing
        ? null
        : _buildEditionExtra(
            selectedIsBaota ? PanelType.baota : PanelType.onePanel,
          );
    final selectedHint = !selectedEnabled
        ? null
        : selectedIsSsh
        ? _sshHint()
        : selectedIsBaota
        ? l10n.servers_baotaApiKeyHint
        : l10n.servers_apiKeyHint;

    return ActionSheetScaffold(
      showHandle: false,
      isAdaptive: true,
      isFloating: true,
      hasHorizontalPadding: true,
      contentPadding: EdgeInsets.zero,
      panelHeader: Padding(
        padding: const EdgeInsets.fromLTRB(8, 16, 8, 8),
        child: Stack(
          alignment: Alignment.center,
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: CupertinoButton(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                onPressed: _cancel,
                child: Text(
                  _isLoading ? l10n.servers_stop : l10n.common_cancel,
                  style: TextStyle(
                    color: _isLoading
                        ? CupertinoColors.systemRed.resolveFrom(context)
                        : AppColors.secondaryLabel(context),
                    fontSize: 16,
                  ),
                ),
              ),
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    _isLoading
                        ? l10n.servers_connecting
                        : (_isEditing
                              ? l10n.servers_editPanel
                              : l10n.servers_addServer),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w600,
                      color: AppColors.label(context),
                      letterSpacing: -0.4,
                    ),
                  ),
                ),
                if (soleType != null) ...[
                  const SizedBox(width: 6),
                  _PanelTypeBadge(type: soleType),
                ],
              ],
            ),
            Align(
              alignment: Alignment.centerRight,
              child: CupertinoButton(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                onPressed: _isLoading ||
                        _sshCredentialsLoading ||
                        _onePanelApiKeyLoading ||
                        _baotaApiKeyLoading
                    ? null
                    : _submit,
                child: _isLoading
                    ? const CupertinoActivityIndicator(radius: 10)
                    : Text(
                        _isEditing ? l10n.common_save : l10n.common_create,
                        style: TextStyle(
                          color: CupertinoColors.activeBlue.resolveFrom(
                            context,
                          ),
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
              ),
            ),
          ],
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppCupertinoSectionHeader(title: l10n.servers_connectionSettings),
          AppCupertinoGroupedBox(
            children: [
              AppCupertinoFormTile(
                label: l10n.servers_name,
                child: _field(
                  fieldKey: const ValueKey('add-server-name-field'),
                  controller: _nameController,
                  placeholder: l10n.servers_namePlaceholder,
                  focusNode: _nameFocusNode,
                  textInputAction: TextInputAction.next,
                  onSubmitted: (_) => _hostFocusNode.requestFocus(),
                ),
              ),
              AppCupertinoFormTile(
                label: l10n.servers_host,
                isLast: true,
                child: _field(
                  fieldKey: const ValueKey('add-server-host-field'),
                  controller: _hostController,
                  placeholder: l10n.servers_hostPlaceholder,
                  focusNode: _hostFocusNode,
                  keyboardType: TextInputType.url,
                  textInputAction: TextInputAction.next,
                  onChanged: _handleHostTextChanged,
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          AppCupertinoSectionHeader(title: l10n.servers_connectionProtocols),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Container(
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                color: AppColors.secondaryBackground(
                  context,
                ).withValues(alpha: 0.58),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: AppColors.separator(context).withValues(alpha: 0.14),
                  width: 0.5,
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: _ProtocolTab(
                      key: const ValueKey('protocol-tab-ssh'),
                      icon: TablerIcons.terminal_2,
                      color: CupertinoColors.systemTeal.resolveFrom(context),
                      title: 'SSH',
                      selected: selectedIsSsh,
                      enabled: _sshEnabled,
                      onTap: _isLoading
                          ? null
                          : () => setState(
                              () => _selectedProtocol = PanelType.bareMetal,
                            ),
                    ),
                  ),
                  Expanded(
                    child: _ProtocolTab(
                      key: const ValueKey('protocol-tab-baota'),
                      icon: TablerIcons.server_cog,
                      color: CupertinoColors.systemGreen.resolveFrom(context),
                      title: l10n.servers_panelType_baota,
                      selected: selectedIsBaota,
                      enabled: _baotaEnabled,
                      onTap: _isLoading
                          ? null
                          : () => setState(
                              () => _selectedProtocol = PanelType.baota,
                            ),
                    ),
                  ),
                  Expanded(
                    child: _ProtocolTab(
                      key: const ValueKey('protocol-tab-1panel'),
                      icon: TablerIcons.layout_dashboard,
                      color: CupertinoColors.activeBlue.resolveFrom(context),
                      title: l10n.servers_panelType_onePanel,
                      selected: !selectedIsSsh && !selectedIsBaota,
                      enabled: _onePanelEnabled,
                      onTap: _isLoading
                          ? null
                          : () => setState(
                              () => _selectedProtocol = PanelType.onePanel,
                            ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          _ProtocolFields(
            key: ValueKey('protocol-fields-${_selectedProtocol.name}'),
            enableLabel: l10n.servers_protocolEnableLabel,
            toggleKey: selectedToggleKey,
            enabled: selectedEnabled,
            onToggle: _isLoading
                ? null
                : (value) => setState(() {
                    if (selectedIsSsh) {
                      _sshEnabled = value;
                    } else if (selectedIsBaota) {
                      _baotaEnabled = value;
                    } else {
                      _onePanelEnabled = value;
                    }
                  }),
            fields: selectedFields,
            extra: selectedExtra,
            hint: selectedHint,
          ),
          const SizedBox(height: 32),
        ],
      ),
    );
  }

  List<Widget> _buildSshFields() {
    final l10n = context.l10n;
    final showReset = _isEditing && _hasPreviousHostKey;
    final fields = <Widget>[
      AppCupertinoFormTile(
        label: l10n.servers_port,
        child: _field(
          fieldKey: const ValueKey('ssh-port-field'),
          controller: _sshPortController,
          placeholder: '22',
          keyboardType: TextInputType.number,
          textInputAction: TextInputAction.next,
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(5),
          ],
        ),
      ),
      AppCupertinoFormTile(
        label: l10n.ssh_user,
        child: _field(
          fieldKey: const ValueKey('ssh-user-field'),
          controller: _sshUserController,
          placeholder: l10n.ssh_userPlaceholder,
          textInputAction: TextInputAction.next,
        ),
      ),
      AppCupertinoFormTile(
        label: l10n.ssh_authMethod,
        child: _authTypeSelector(),
      ),
    ];
    if (_sshAuthType == SshAuthType.password) {
      fields.add(
        AppCupertinoFormTile(
          label: l10n.ssh_password,
          isLast: !showReset,
          child: _field(
            fieldKey: const ValueKey('ssh-password-field'),
            controller: _sshPasswordController,
            placeholder: l10n.ssh_passwordPlaceholder,
            obscureText: _obscureSshPassword,
            textInputAction: TextInputAction.done,
            suffix: CupertinoButton(
              padding: const EdgeInsets.only(right: 8),
              minimumSize: Size.zero,
              onPressed: () =>
                  setState(() => _obscureSshPassword = !_obscureSshPassword),
              child: Icon(
                _obscureSshPassword ? CupertinoIcons.eye : CupertinoIcons.eye_slash,
                size: 18,
                color: AppColors.tertiaryLabel(context),
              ),
            ),
          ),
        ),
      );
    } else {
      fields.add(
        AppCupertinoFormTile(
          label: l10n.ssh_privateKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: CupertinoTextField(
                  key: const ValueKey('ssh-private-key-field'),
                  controller: _sshPrivateKeyController,
                  placeholder: l10n.ssh_privateKeyPlaceholder,
                  maxLines: 5,
                  minLines: 5,
                  padding: const EdgeInsets.all(10),
                  style: TextStyle(
                    fontSize: 12,
                    fontFamily: 'Menlo',
                    color: AppColors.label(context),
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.tertiaryBackground(
                      context,
                    ).withValues(alpha: 0.4),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  autocorrect: false,
                  enableSuggestions: false,
                ),
              ),
              CupertinoButton(
                padding: const EdgeInsets.only(bottom: 10),
                minimumSize: Size.zero,
                onPressed: _isLoading ? null : _importPrivateKey,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      CupertinoIcons.doc_text,
                      size: 15,
                      color: CupertinoColors.activeBlue.resolveFrom(context),
                    ),
                    const SizedBox(width: 5),
                    Text(
                      l10n.ssh_importKey,
                      style: TextStyle(
                        fontSize: 13,
                        color: CupertinoColors.activeBlue.resolveFrom(context),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
      fields.add(
        AppCupertinoFormTile(
          label: l10n.ssh_passphrase,
          isLast: !showReset,
          child: _field(
            fieldKey: const ValueKey('ssh-passphrase-field'),
            controller: _sshPassphraseController,
            placeholder: l10n.ssh_passphrasePlaceholder,
            obscureText: true,
            textInputAction: TextInputAction.done,
          ),
        ),
      );
    }
    if (showReset) {
      fields.add(
        _SwitchTile(
          title: l10n.ssh_hostKeyReset,
          subtitle: l10n.ssh_hostKeyResetHint,
          value: _resetSshHostKey,
          onChanged: _isLoading
              ? null
              : (value) => setState(() => _resetSshHostKey = value),
          isLast: true,
        ),
      );
    }
    return fields;
  }

  String _sshHint() {
    final l10n = context.l10n;
    final parts = <String>[];
    if (_isEditing &&
        _existingSshCredentials != null &&
        _sshAuthType == _initialSshAuthType) {
      parts.add(l10n.ssh_keepSecretHint);
    }
    parts.add(l10n.ssh_hostKeyHint);
    return parts.join('\n\n');
  }

  List<Widget> _buildBaotaFields() {
    final l10n = context.l10n;
    return [
      AppCupertinoFormTile(
        label: l10n.servers_port,
        child: _field(
          fieldKey: const ValueKey('baota-port-field'),
          controller: _baotaPortController,
          placeholder: '8888',
          keyboardType: TextInputType.number,
          textInputAction: TextInputAction.next,
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(5),
          ],
        ),
      ),
      AppCupertinoFormTile(
        label: 'HTTPS',
        isLast: !_baotaIsHttps,
        child: _buildHttpsSwitch(
          value: _baotaIsHttps,
          onChanged: (val) => setState(() {
            _baotaIsHttps = val;
            if (!val) _baotaAllowInsecureConnections = false;
          }),
        ),
      ),
      if (_baotaIsHttps)
        _SwitchTile(
          title: l10n.settings_network_allowInsecureTitle,
          subtitle: l10n.settings_network_allowInsecureSubtitle,
          value: _baotaAllowInsecureConnections,
          onChanged: _isLoading
              ? null
              : (value) => _setAllowInsecure(value, PanelType.baota),
        ),
      AppCupertinoFormTile(
        label: 'API Key',
        isLast: true,
        child: _buildApiKeyField(
          fieldKey: const ValueKey('baota-api-key-field'),
          controller: _baotaApiKeyController,
          obscureText: _obscureBaotaApiKey,
          onToggleObscure: () => setState(
            () => _obscureBaotaApiKey = !_obscureBaotaApiKey,
          ),
          loading: _baotaApiKeyLoading,
        ),
      ),
    ];
  }

  List<Widget> _buildOnePanelFields() {
    final l10n = context.l10n;
    return [
      AppCupertinoFormTile(
        label: l10n.servers_port,
        child: _field(
          fieldKey: const ValueKey('onepanel-port-field'),
          controller: _onePanelPortController,
          placeholder: '10000',
          keyboardType: TextInputType.number,
          textInputAction: TextInputAction.next,
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(5),
          ],
        ),
      ),
      AppCupertinoFormTile(
        label: 'HTTPS',
        isLast: !_onePanelIsHttps,
        child: _buildHttpsSwitch(
          value: _onePanelIsHttps,
          onChanged: (val) => setState(() {
            _onePanelIsHttps = val;
            if (!val) _onePanelAllowInsecureConnections = false;
          }),
        ),
      ),
      if (_onePanelIsHttps)
        _SwitchTile(
          title: l10n.settings_network_allowInsecureTitle,
          subtitle: l10n.settings_network_allowInsecureSubtitle,
          value: _onePanelAllowInsecureConnections,
          onChanged: _isLoading
              ? null
              : (value) => _setAllowInsecure(value, PanelType.onePanel),
        ),
      AppCupertinoFormTile(
        label: 'API Key',
        isLast: true,
        child: _buildApiKeyField(
          fieldKey: const ValueKey('onepanel-api-key-field'),
          controller: _onePanelApiKeyController,
          obscureText: _obscureOnePanelApiKey,
          onToggleObscure: () => setState(
            () => _obscureOnePanelApiKey = !_obscureOnePanelApiKey,
          ),
          loading: _onePanelApiKeyLoading,
        ),
      ),
    ];
  }

  Widget _buildEditionExtra(PanelType type) {
    final l10n = context.l10n;
    final isBaota = type == PanelType.baota;
    final value = isBaota ? _baotaEditionOverride : _onePanelEditionOverride;
    final style = TextStyle(
      fontSize: 12,
      fontWeight: FontWeight.w500,
      color: AppColors.label(context),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(0, 0, 0, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
            child: Text(
              l10n.serverEdition_title,
              style: TextStyle(
                fontSize: 13,
                color: AppColors.secondaryLabel(context),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 12, 6),
            child: CupertinoSlidingSegmentedControl<PanelEditionOverride>(
              groupValue: value,
              onValueChanged: (next) {
                if (_isLoading || next == null) return;
                setState(() {
                  if (isBaota) {
                    _baotaEditionOverride = next;
                  } else {
                    _onePanelEditionOverride = next;
                  }
                });
              },
              children: {
                PanelEditionOverride.auto: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Text(l10n.serverEdition_auto, style: style),
                ),
                PanelEditionOverride.community: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Text(
                    isBaota
                        ? l10n.panel_editionBasic
                        : l10n.serverEdition_community,
                    style: style,
                  ),
                ),
                PanelEditionOverride.pro: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Text(l10n.serverEdition_pro, style: style),
                ),
                if (isBaota)
                  PanelEditionOverride.enterprise: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Text(l10n.panel_editionEnterprise, style: style),
                  ),
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
            child: Text(
              l10n.serverEdition_hint,
              style: TextStyle(
                fontSize: 11.5,
                height: 1.35,
                color: AppColors.tertiaryLabel(context),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHttpsSwitch({
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return SizedBox(
      height: 44,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          CupertinoSwitch(
            value: value,
            activeTrackColor: CupertinoColors.systemBlue.resolveFrom(context),
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }

  Widget _buildApiKeyField({
    required Key fieldKey,
    required TextEditingController controller,
    required bool obscureText,
    required VoidCallback onToggleObscure,
    required bool loading,
  }) {
    return SizedBox(
      height: 44,
      child: Row(
        children: [
          Expanded(
            child: CupertinoTextField(
              key: fieldKey,
              controller: controller,
              placeholder: loading
                  ? context.l10n.servers_reading
                  : context.l10n.servers_required,
              obscureText: obscureText,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => FocusScope.of(context).unfocus(),
              onTapOutside: (_) => FocusScope.of(context).unfocus(),
              padding: const EdgeInsets.symmetric(horizontal: 12),
              textAlignVertical: TextAlignVertical.center,
              style: TextStyle(fontSize: 15, color: AppColors.label(context)),
              decoration: const BoxDecoration(),
              autocorrect: false,
              enableSuggestions: false,
            ),
          ),
          CupertinoButton(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            minimumSize: Size.zero,
            onPressed: loading ? null : onToggleObscure,
            child: Icon(
              obscureText ? CupertinoIcons.eye_slash : CupertinoIcons.eye,
              size: 20,
              color: AppColors.secondaryLabel(context),
            ),
          ),
        ],
      ),
    );
  }

  Widget _field({
    Key? fieldKey,
    required TextEditingController controller,
    required String placeholder,
    bool obscureText = false,
    TextInputType keyboardType = TextInputType.text,
    FocusNode? focusNode,
    TextInputAction? textInputAction,
    ValueChanged<String>? onChanged,
    ValueChanged<String>? onSubmitted,
    List<TextInputFormatter>? inputFormatters,
    Widget? suffix,
  }) {
    return SizedBox(
      height: 44,
      child: CupertinoTextField(
        key: fieldKey,
        controller: controller,
        placeholder: placeholder,
        obscureText: obscureText,
        keyboardType: keyboardType,
        focusNode: focusNode,
        textInputAction: textInputAction,
        inputFormatters: inputFormatters,
        suffix: suffix,
        onChanged: onChanged,
        onSubmitted: onSubmitted,
        onTapOutside: (_) => FocusScope.of(context).unfocus(),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        textAlignVertical: TextAlignVertical.center,
        style: TextStyle(fontSize: 15, color: AppColors.label(context)),
        decoration: const BoxDecoration(),
        autocorrect: false,
        enableSuggestions: !obscureText,
      ),
    );
  }

  Widget _authTypeSelector() {
    final l10n = context.l10n;
    final style = TextStyle(
      fontSize: 12,
      fontWeight: FontWeight.w500,
      color: AppColors.label(context),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(0, 10, 0, 10),
      child: CupertinoSlidingSegmentedControl<SshAuthType>(
        groupValue: _sshAuthType,
        backgroundColor: AppColors.tertiaryBackground(
          context,
        ).withValues(alpha: 0.4),
        children: {
          SshAuthType.password: Padding(
            padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 8),
            child: Text(l10n.ssh_authPassword, style: style),
          ),
          SshAuthType.privateKey: Padding(
            padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 8),
            child: Text(l10n.ssh_authPrivateKey, style: style),
          ),
        },
        onValueChanged: (value) {
          if (_isLoading || value == null) return;
          setState(() => _sshAuthType = value);
        },
      ),
    );
  }
}

class _ProtocolTab extends StatelessWidget {
  const _ProtocolTab({
    super.key,
    required this.icon,
    required this.color,
    required this.title,
    required this.selected,
    required this.enabled,
    required this.onTap,
  });

  final IconData icon;
  final Color color;
  final String title;
  final bool selected;
  final bool enabled;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final statusColor = enabled ? color : AppColors.tertiaryLabel(context);
    final statusLabel = enabled
        ? context.l10n.panelSettings_enabled
        : context.l10n.panelSettings_disabled;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 9),
        decoration: BoxDecoration(
          color: selected
              ? color.withValues(alpha: 0.14)
              : const Color(0x00000000),
          borderRadius: BorderRadius.circular(9),
          border: Border.all(
            color: selected
                ? color.withValues(alpha: 0.35)
                : const Color(0x00000000),
            width: 1,
          ),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 14,
                color: selected ? color : AppColors.secondaryLabel(context),
              ),
              const SizedBox(width: 4),
              Text(
                title,
                maxLines: 1,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: selected
                      ? AppColors.label(context)
                      : AppColors.secondaryLabel(context),
                ),
              ),
              const SizedBox(width: 4),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 4,
                  vertical: 1.5,
                ),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: enabled ? 0.14 : 0.10),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  statusLabel,
                  style: TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w600,
                    height: 1.1,
                    color: statusColor,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ProtocolEnableTile extends StatelessWidget {
  const _ProtocolEnableTile({
    required this.label,
    required this.toggleKey,
    required this.enabled,
    required this.onChanged,
  });

  final String label;
  final Key toggleKey;
  final bool enabled;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 12, 0),
          child: SizedBox(
            height: 48,
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: 15,
                      color: AppColors.label(context),
                    ),
                  ),
                ),
                AppToggleSwitch(
                  key: toggleKey,
                  value: enabled,
                  onChanged: onChanged,
                ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(left: 16),
          child: Container(
            height: 0.5,
            color: AppColors.separator(context).withValues(alpha: 0.1),
          ),
        ),
      ],
    );
  }
}

class _ProtocolFields extends StatelessWidget {
  const _ProtocolFields({
    super.key,
    required this.enableLabel,
    required this.toggleKey,
    required this.enabled,
    required this.onToggle,
    required this.fields,
    this.extra,
    this.hint,
  });

  final String enableLabel;
  final Key toggleKey;
  final bool enabled;
  final ValueChanged<bool>? onToggle;
  final List<Widget> fields;
  final Widget? extra;
  final String? hint;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppCupertinoGroupedBox(
          children: [
            _ProtocolEnableTile(
              label: enableLabel,
              toggleKey: toggleKey,
              enabled: enabled,
              onChanged: onToggle,
            ),
            ...fields,
            if (extra != null) ...[
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Container(
                  height: 0.5,
                  color: AppColors.separator(context).withValues(alpha: 0.1),
                ),
              ),
              extra!,
            ],
          ],
        ),
        if (hint != null && hint!.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 6, 20, 0),
            child: Text(
              hint!,
              style: TextStyle(
                fontSize: 12,
                height: 1.4,
                color: AppColors.tertiaryLabel(context),
              ),
            ),
          ),
      ],
    );
  }
}

class _SwitchTile extends StatelessWidget {
  const _SwitchTile({
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
    this.isLast = false,
  });

  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool>? onChanged;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 12, 8),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 15,
                        color: AppColors.label(context),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 12,
                        height: 1.25,
                        color: AppColors.tertiaryLabel(context),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              CupertinoSwitch(
                value: value,
                activeTrackColor: CupertinoColors.systemBlue.resolveFrom(
                  context,
                ),
                onChanged: onChanged,
              ),
            ],
          ),
        ),
        if (!isLast)
          Padding(
            padding: const EdgeInsets.only(left: 16),
            child: Container(
              height: 0.5,
              color: AppColors.separator(context).withValues(alpha: 0.1),
            ),
          ),
      ],
    );
  }
}

/// 面板类型小标签，显示在弹窗标题右侧。
class _PanelTypeBadge extends StatelessWidget {
  const _PanelTypeBadge({required this.type});

  final PanelType type;

  @override
  Widget build(BuildContext context) {
    final color = type.color(context);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2.5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.11),
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: color.withValues(alpha: 0.14), width: 0.5),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(type.icon, size: 9.5, color: color),
          const SizedBox(width: 3),
          Text(
            type == PanelType.bareMetal ? 'SSH' : type.label(context.l10n),
            style: TextStyle(
              fontSize: 9.5,
              fontWeight: FontWeight.w700,
              height: 1.1,
              letterSpacing: 0.1,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}
