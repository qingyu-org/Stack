import 'package:flutter/cupertino.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../../../../data/dto/baota/baota_parsing.dart';

/// 宝塔环境页中的一个服务/运行时。
class BaotaEnvService {
  const BaotaEnvService({
    required this.name,
    required this.version,
    required this.running,
    required this.service,
    required this.kind,
    required this.icon,
    required this.color,
    this.phpDigits,
  });

  final String name;
  final String version;
  final bool running;

  /// `ServiceAdmin` 使用的服务名，例如 `nginx`、`mysqld`、`php-fpm-82`。
  final String service;

  /// `nginx` / `apache` / `mysql` / `redis` / `php` / `memcached` / `ftp`。
  final String kind;
  final IconData icon;
  final Color color;

  /// PHP 版本目录，例如 `82`；用于拼接 php.ini 与 FPM 日志路径。
  final String? phpDigits;

  static List<BaotaEnvService> parseAll(Map<String, dynamic> config) {
    final services = <BaotaEnvService>[];
    final web = _map(config['web']);
    if (web.isNotEmpty) {
      final type = '${web['type'] ?? 'web'}'.toLowerCase();
      final isNginx = type.contains('nginx');
      final isApache = type.contains('apache') || type == 'httpd';
      services.add(
        BaotaEnvService(
          name: isNginx
              ? 'Nginx'
              : isApache
              ? 'Apache'
              : type.toUpperCase(),
          version: '${web['version'] ?? ''}',
          running: baotaBool(web['status']) ?? false,
          service: isNginx ? 'nginx' : (isApache ? 'httpd' : type),
          kind: isNginx ? 'nginx' : (isApache ? 'apache' : type),
          icon: TablerIcons.world_www,
          color: CupertinoColors.systemGreen,
        ),
      );
    }

    final php = config['php'];
    if (php is List) {
      for (final item in php.whereType<Map>()) {
        final map = Map<String, dynamic>.from(item);
        final version = '${map['version'] ?? ''}'.trim();
        final digits = version.replaceAll('.', '');
        if (digits.isEmpty) continue;
        final displayVersion = RegExp(r'^\d{2}$').hasMatch(version)
            ? '${version[0]}.${version[1]}'
            : version;
        services.add(
          BaotaEnvService(
            name: 'PHP',
            version: displayVersion,
            running: baotaBool(map['status']) ?? false,
            service: 'php-fpm-$digits',
            kind: 'php',
            icon: TablerIcons.brand_php,
            color: CupertinoColors.systemIndigo,
            phpDigits: digits,
          ),
        );
      }
    }

    void addDatabase(String key, String label, IconData icon, Color color) {
      final map = _map(config[key]);
      if (baotaBool(map['setup']) != true) return;
      services.add(
        BaotaEnvService(
          name: label,
          version: '${map['version'] ?? ''}',
          running: baotaBool(map['status']) ?? false,
          service: key == 'mysql' ? 'mysqld' : key,
          kind: key == 'pure-ftpd' ? 'ftp' : key,
          icon: icon,
          color: color,
        ),
      );
    }

    addDatabase(
      'mysql',
      'MySQL',
      TablerIcons.database,
      CupertinoColors.systemBlue,
    );
    addDatabase(
      'redis',
      'Redis',
      TablerIcons.stack_2,
      CupertinoColors.systemRed,
    );
    addDatabase(
      'memcached',
      'Memcached',
      TablerIcons.bolt,
      CupertinoColors.systemOrange,
    );
    addDatabase(
      'pure-ftpd',
      'Pure-FTPd',
      TablerIcons.folder_share,
      CupertinoColors.systemTeal,
    );
    return services;
  }

  static Map<String, dynamic> _map(Object? value) {
    return value is Map ? Map<String, dynamic>.from(value) : const {};
  }
}
