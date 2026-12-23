import 'dart:async';
import 'dart:convert';

import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';
import 'package:web_socket_channel/web_socket_channel.dart';
import 'package:xterm/xterm.dart';

import '../../../../core/localization/l10n_x.dart';
import '../../../../core/localization/locale_controller.dart';
import '../../../../core/network/baota_auth.dart';
import '../../../../core/network/baota_client_provider.dart';
import '../../../../core/network/web_socket_connector.dart';
import '../../../../core/storage/storage_service.dart';
import '../../../common/components/frosted_scaffold.dart';
import '../../../common/components/terminal/terminal_shortcut_toolbar.dart';

/// 宝塔“Web 终端”入口。
///
/// 直接连接宝塔面板自身的 `/webssh` 终端通道，并使用已保存的宝塔 API
/// 密钥完成鉴权，因此走的是面板终端（面板本机快速终端），不依赖用户
/// 在应用里另外配置 SSH 密码。
class BaotaTerminalPage extends ConsumerStatefulWidget {
  const BaotaTerminalPage({super.key, required this.serverId});

  final int serverId;

  @override
  ConsumerState<BaotaTerminalPage> createState() => _BaotaTerminalPageState();
}

enum _TerminalStatus { connecting, connected, disconnected }

class _BaotaTerminalPageState extends ConsumerState<BaotaTerminalPage> {
  final Terminal _terminal = Terminal(maxLines: 10000);
  final TerminalController _terminalController = TerminalController();
  final FocusNode _terminalFocusNode = FocusNode();

  WebSocketChannel? _channel;
  StreamSubscription<dynamic>? _subscription;
  _TerminalStatus _status = _TerminalStatus.connecting;
  String _error = '';
  bool _hasOutput = false;

  @override
  void initState() {
    super.initState();
    _terminal.onOutput = _handleInput;
    _terminal.onResize = (width, height, pixelWidth, pixelHeight) {
      _sendResize(width, height);
    };
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _connect();
    });
  }

  @override
  void dispose() {
    _subscription?.cancel();
    _channel?.sink.close();
    _terminalController.dispose();
    _terminalFocusNode.dispose();
    super.dispose();
  }

  void _handleInput(String data) {
    final channel = _channel;
    if (channel == null || _status != _TerminalStatus.connected) return;
    try {
      channel.sink.add(data);
    } catch (_) {
      // 连接刚好断开时忽略按键输入。
    }
  }

  void _sendResize(int cols, int rows) {
    final channel = _channel;
    if (channel == null || _status != _TerminalStatus.connected) return;
    if (cols <= 0 || rows <= 0) return;
    // 面板端通过字符串匹配 `"resize":1` 判断窗口变更，格式必须紧凑。
    try {
      channel.sink.add('{"cols":$cols,"rows":$rows,"resize":1}');
    } catch (_) {
      // 连接刚好断开时忽略尺寸更新。
    }
  }

  Future<void> _connect() async {
    final l10n = ref.read(appLocalizationsProvider);
    setState(() {
      _status = _TerminalStatus.connecting;
      _error = '';
      _hasOutput = false;
    });

    WebSocketChannel? channel;
    try {
      final storage = ref.read(storageServiceProvider);
      final server = await storage.getServer(widget.serverId);
      if (server == null) {
        throw StateError(l10n.terminal_serverInfoFailed);
      }
      final client = await ref.read(baotaClientProvider(widget.serverId).future);
      final apiKey = client.apiKey.trim();
      if (apiKey.isEmpty) {
        throw StateError(l10n.servers_apiKeyRequired);
      }

      final base = Uri.parse(client.raw.options.baseUrl);
      final wsScheme = base.scheme == 'https' ? 'wss' : 'ws';
      final wsUrl = base.replace(
        scheme: wsScheme,
        path: '/webssh',
        queryParameters: BaotaAuth.signedFields(apiKey),
      );
      final headers = <String, dynamic>{
        for (final entry in client.raw.options.headers.entries)
          entry.key: entry.value,
      };

      channel = connectAppWebSocket(
        wsUrl,
        headers: headers,
        allowInsecureConnections: server.baotaAllowInsecureConnections,
      );
      _channel = channel;
      await channel.ready.timeout(const Duration(seconds: 15));
      if (!mounted) {
        await channel.sink.close();
        return;
      }

      _subscription = channel.stream.listen(
        _handleMessage,
        onError: (Object error) => _handleDisconnected('$error'),
        onDone: () => _handleDisconnected(''),
      );
      // 请求面板自动打开本机终端（127.0.0.1），与网页版 /xterm 行为一致。
      channel.sink.add(jsonEncode({'host': '127.0.0.1'}));
      setState(() => _status = _TerminalStatus.connected);
      _sendResize(_terminal.viewWidth, _terminal.viewHeight);
    } catch (error) {
      await channel?.sink.close();
      if (channel == _channel) _channel = null;
      if (!mounted) return;
      final message = error is StateError ? error.message.toString() : '$error';
      setState(() {
        _status = _TerminalStatus.disconnected;
        _error = message;
      });
      _terminal.write('\r\n${l10n.terminal_initializationFailed(message)}\r\n');
    }
  }

  void _handleMessage(dynamic data) {
    final text = switch (data) {
      String value => value,
      List<int> bytes => utf8.decode(bytes, allowMalformed: true),
      _ => data?.toString() ?? '',
    };
    if (text.isEmpty) return;

    final errorMessage = _terminalErrorMessage(text);
    if (errorMessage != null) {
      _channel?.sink.close();
      if (mounted) {
        setState(() {
          _status = _TerminalStatus.disconnected;
          _error = errorMessage;
        });
      }
      _terminal.write('\r\n$errorMessage\r\n');
      return;
    }

    _terminal.write(text);
    if (!_hasOutput) {
      _hasOutput = true;
      if (mounted) _terminalFocusNode.requestFocus();
    }
  }

  String? _terminalErrorMessage(String text) {
    final trimmed = text.trim();
    if (trimmed == 'token error') {
      return ref.read(appLocalizationsProvider).terminal_connectionError;
    }
    if (trimmed.contains('密钥校验失败')) return trimmed;
    if (trimmed.startsWith('BT-Terminal Error:')) {
      return trimmed.substring('BT-Terminal Error:'.length).trim();
    }
    if (trimmed.startsWith('<!DOCTYPE') ||
        trimmed.startsWith('<html') ||
        trimmed.contains('请登录面板')) {
      return ref.read(appLocalizationsProvider).terminal_connectionError;
    }
    return null;
  }

  void _handleDisconnected(String error) {
    if (!mounted) return;
    if (_status == _TerminalStatus.disconnected && _error.isNotEmpty) return;
    setState(() {
      _status = _TerminalStatus.disconnected;
      _error = error;
    });
  }

  Future<void> _reconnect() async {
    final oldSubscription = _subscription;
    _subscription = null;
    await oldSubscription?.cancel();
    final oldChannel = _channel;
    _channel = null;
    await oldChannel?.sink.close();
    _terminal.write('\r\n\x1b[2J\x1b[H');
    await _connect();
  }

  Future<void> _copy() async {
    final selection = _terminalController.selection;
    final text = selection != null
        ? _terminal.buffer.getText(selection)
        : _terminal.buffer.getText();
    await Clipboard.setData(ClipboardData(text: text));
  }

  Future<void> _paste() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text;
    if (text == null || text.isEmpty) return;
    _terminal.paste(text);
  }

  void _sendKey(
    TerminalKey key, {
    bool ctrl = false,
    bool alt = false,
    bool shift = false,
  }) {
    _terminalFocusNode.requestFocus();
    _terminal.keyInput(key, ctrl: ctrl, alt: alt, shift: shift);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final isDark = CupertinoTheme.brightnessOf(context) == Brightness.dark;

    return FrostedScaffold(
      title: l10n.baota_webTerminal,
      body: Padding(
        padding: EdgeInsets.only(
          top: FrostedScaffold.contentTopPadding(context) + 4,
        ),
        child: Column(
          children: [
            if (_status != _TerminalStatus.connected)
              _TerminalStatusBar(
                status: _status,
                error: _error,
                onRetry: _reconnect,
              ),
            Expanded(
              child: TerminalView(
                _terminal,
                controller: _terminalController,
                focusNode: _terminalFocusNode,
                textScaler: TextScaler.noScaling,
                padding: const EdgeInsets.fromLTRB(6, 4, 6, 4),
                textStyle: const TerminalStyle(
                  fontSize: 12,
                  fontFamily: 'Menlo',
                  fontFamilyFallback: ['monospace'],
                ),
                deleteDetection: true,
                theme: isDark
                    ? TerminalThemes.defaultTheme
                    : _brightTerminalTheme,
              ),
            ),
            TerminalShortcutToolbar(
              enabled: _status == _TerminalStatus.connected,
              includeBottomSafeArea: false,
              onKey: _sendKey,
              onCopy: _copy,
              onPaste: _paste,
            ),
          ],
        ),
      ),
    );
  }
}

class _TerminalStatusBar extends StatelessWidget {
  const _TerminalStatusBar({
    required this.status,
    required this.error,
    required this.onRetry,
  });

  final _TerminalStatus status;
  final String error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final isConnecting = status == _TerminalStatus.connecting;
    final color = isConnecting
        ? CupertinoColors.systemOrange.resolveFrom(context)
        : CupertinoColors.systemRed.resolveFrom(context);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      color: color.withValues(alpha: 0.12),
      child: Row(
        children: [
          if (isConnecting)
            const SizedBox(
              width: 12,
              height: 12,
              child: CupertinoActivityIndicator(radius: 6),
            )
          else
            Icon(TablerIcons.alert_circle, size: 14, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              isConnecting
                  ? l10n.terminal_connecting
                  : (error.isEmpty ? l10n.terminal_disconnected : error),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11.5, color: color),
            ),
          ),
          if (!isConnecting)
            CupertinoButton(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              minimumSize: Size.zero,
              onPressed: onRetry,
              child: Text(
                l10n.ssh_terminal_retry,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: color,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

const _brightTerminalTheme = TerminalTheme(
  cursor: Color(0xFF000000),
  selection: Color(0x44000000),
  foreground: Color(0xFF000000),
  background: Color(0xFFF7F7F9),
  black: Color(0xFF000000),
  red: Color(0xFFCD3131),
  green: Color(0xFF0DBC79),
  yellow: Color(0xFF949400),
  blue: Color(0xFF0451A5),
  magenta: Color(0xFFBC05BC),
  cyan: Color(0xFF0598BC),
  white: Color(0xFF555555),
  brightBlack: Color(0xFF666666),
  brightRed: Color(0xFFCD3131),
  brightGreen: Color(0xFF14CE14),
  brightYellow: Color(0xFFB5BA00),
  brightBlue: Color(0xFF0451A5),
  brightMagenta: Color(0xFFBC05BC),
  brightCyan: Color(0xFF0598BC),
  brightWhite: Color(0xFFA5A5A5),
  searchHitBackground: Color(0xFFFFFF00),
  searchHitBackgroundCurrent: Color(0xFFFF9600),
  searchHitForeground: Color(0xFF000000),
);
