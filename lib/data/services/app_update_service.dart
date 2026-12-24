import 'package:dio/dio.dart';

/// 语义化版本，保留预发行标识用于比较。
///
/// 支持 `v1.3.0`、`1.3.0-beta.10`、`1.3.0+build` 等 GitHub Release tag。
class AppVersion implements Comparable<AppVersion> {
  const AppVersion({
    required this.major,
    required this.minor,
    required this.patch,
    this.prerelease = const [],
  });

  final int major;
  final int minor;
  final int patch;
  final List<String> prerelease;

  bool get isPrerelease => prerelease.isNotEmpty;

  String get core => '$major.$minor.$patch';

  String get full => isPrerelease ? '$core-${prerelease.join('.')}' : core;

  static final _pattern = RegExp(
    r'^(\d+)(?:\.(\d+))?(?:\.(\d+))?(?:-([0-9A-Za-z.-]+))?$',
  );

  /// 解析失败返回 `null`，调用方应跳过该 tag。
  static AppVersion? tryParse(String raw) {
    var text = raw.trim();
    if (text.startsWith('v') || text.startsWith('V')) {
      text = text.substring(1);
    }
    text = text.split('+').first;
    final match = _pattern.firstMatch(text);
    if (match == null) return null;
    final major = int.tryParse(match.group(1)!);
    if (major == null) return null;
    final prerelease = match.group(4);
    return AppVersion(
      major: major,
      minor: int.tryParse(match.group(2) ?? '') ?? 0,
      patch: int.tryParse(match.group(3) ?? '') ?? 0,
      prerelease: prerelease == null
          ? const []
          : prerelease.split('.').where((item) => item.isNotEmpty).toList(),
    );
  }

  @override
  int compareTo(AppVersion other) {
    if (major != other.major) return major.compareTo(other.major);
    if (minor != other.minor) return minor.compareTo(other.minor);
    if (patch != other.patch) return patch.compareTo(other.patch);

    // 正式版高于同版本的预发行版。
    if (prerelease.isEmpty && other.prerelease.isEmpty) return 0;
    if (prerelease.isEmpty) return 1;
    if (other.prerelease.isEmpty) return -1;

    final length = prerelease.length < other.prerelease.length
        ? prerelease.length
        : other.prerelease.length;
    for (var i = 0; i < length; i++) {
      final result = _compareIdentifier(prerelease[i], other.prerelease[i]);
      if (result != 0) return result;
    }
    return prerelease.length.compareTo(other.prerelease.length);
  }

  static int _compareIdentifier(String a, String b) {
    final aNumber = int.tryParse(a);
    final bNumber = int.tryParse(b);
    if (aNumber != null && bNumber != null) return aNumber.compareTo(bNumber);
    if (aNumber != null) return -1;
    if (bNumber != null) return 1;
    return a.compareTo(b);
  }

  @override
  bool operator ==(Object other) =>
      other is AppVersion && compareTo(other) == 0;

  @override
  int get hashCode => Object.hash(major, minor, patch, prerelease.join('.'));

  @override
  String toString() => full;
}

/// GitHub Release 中的一个下载附件。
class AppUpdateAsset {
  const AppUpdateAsset({
    required this.name,
    required this.downloadUrl,
    required this.size,
    this.contentType = '',
  });

  final String name;
  final String downloadUrl;
  final int size;
  final String contentType;

  bool get isApk => name.toLowerCase().endsWith('.apk');
}

/// GitHub Release 中界面需要的字段。
class AppUpdateInfo {
  const AppUpdateInfo({
    required this.version,
    required this.tag,
    required this.title,
    required this.notes,
    required this.releaseUrl,
    required this.prerelease,
    required this.draft,
    this.publishedAt,
    this.assets = const [],
  });

  final AppVersion version;
  final String tag;
  final String title;
  final String notes;
  final String releaseUrl;
  final bool prerelease;
  final bool draft;
  final DateTime? publishedAt;
  final List<AppUpdateAsset> assets;
}

/// 从 Release 附件里挑选适合当前 Android 设备的 APK。
///
/// 优先匹配当前 ABI 的拆分包，其次 universal 通用包，再次是唯一 APK；
/// 找不到可用安装包时返回 `null`，由界面回退到 GitHub 发布页。
AppUpdateAsset? selectAndroidUpdateAsset(
  List<AppUpdateAsset> assets, {
  String? abi,
}) {
  final apks = [
    for (final asset in assets)
      if (asset.isApk && _isHttpUrl(asset.downloadUrl)) asset,
  ];
  if (apks.isEmpty) return null;

  final normalizedAbi = _normalizeAbi(abi);
  if (normalizedAbi != null) {
    for (final candidate in _abiAliases[normalizedAbi] ?? const <String>[]) {
      for (final asset in apks) {
        if (asset.name.toLowerCase().endsWith('-$candidate.apk')) {
          return asset;
        }
      }
    }
  }
  for (final asset in apks) {
    if (asset.name.toLowerCase().contains('universal')) return asset;
  }
  return apks.length == 1 ? apks.first : null;
}

String? _normalizeAbi(String? abi) {
  final value = (abi ?? '').trim().toLowerCase();
  if (value.isEmpty) return null;
  if (value.contains('arm64') || value == 'aarch64') return 'arm64-v8a';
  if (value.contains('armeabi-v7a') ||
      value.contains('armeabi') ||
      value.startsWith('armv7')) {
    return 'armeabi-v7a';
  }
  if (value == 'x86_64' || value == 'x64' || value == 'amd64') return 'x86_64';
  if (value.startsWith('x86')) return 'x86';
  return value;
}

const _abiAliases = <String, List<String>>{
  'arm64-v8a': ['arm64-v8a'],
  'armeabi-v7a': ['armeabi-v7a'],
  'x86_64': ['x86_64'],
  'x86': ['x86'],
};

bool _isHttpUrl(String url) {
  final uri = Uri.tryParse(url);
  return uri != null && (uri.scheme == 'https' || uri.scheme == 'http');
}

class AppUpdateException implements Exception {
  const AppUpdateException(this.message);

  final String message;

  @override
  String toString() => 'AppUpdateException: $message';
}

/// 从 GitHub Releases 读取最新版本，包含预发行版。
///
/// 优先使用 REST API；未登录请求可能触发速率限制，失败时回退到
/// releases.atom（同样包含预发行版）。
class AppUpdateService {
  AppUpdateService({
    Dio? dio,
    this.apiBaseUrl = 'https://api.github.com',
    this.atomUrl = 'https://github.com/qingyu-org/Stack/releases.atom',
    this.owner = 'qingyu-org',
    this.repo = 'Stack',
  }) : _dio =
           dio ??
           Dio(
             BaseOptions(
               connectTimeout: const Duration(seconds: 10),
               receiveTimeout: const Duration(seconds: 15),
               headers: {
                 'Accept': 'application/vnd.github+json',
                 'User-Agent': 'FeatherStack-Update',
               },
             ),
           );

  final Dio _dio;
  final String apiBaseUrl;
  final String atomUrl;
  final String owner;
  final String repo;

  void dispose() => _dio.close(force: true);

  /// 返回高于 [currentVersion] 的最新版本；没有更新时返回 `null`。
  ///
  /// [includePrereleases] 为 `false` 时跳过 GitHub 标记为 pre-release 的版本。
  Future<AppUpdateInfo?> checkForUpdate({
    required String currentVersion,
    bool includePrereleases = true,
  }) async {
    final current = AppVersion.tryParse(currentVersion);
    if (current == null) {
      throw AppUpdateException('无法解析当前版本号: $currentVersion');
    }

    Object? apiError;
    try {
      final releases = await _fetchReleases();
      return _pickLatest(releases, current, includePrereleases);
    } catch (error) {
      apiError = error;
    }

    try {
      final releases = await _fetchAtomReleases();
      return _pickLatest(releases, current, includePrereleases);
    } catch (_) {
      throw AppUpdateException('检查更新失败: $apiError');
    }
  }

  Future<List<AppUpdateInfo>> _fetchReleases() async {
    final response = await _dio.get<Object?>(
      '$apiBaseUrl/repos/$owner/$repo/releases',
      queryParameters: const {'per_page': 30},
    );
    final data = response.data;
    if (data is! List) {
      throw const AppUpdateException('GitHub Releases 返回格式异常');
    }
    final releases = <AppUpdateInfo>[];
    for (final raw in data) {
      if (raw is! Map) continue;
      final release = _fromReleaseJson(Map<String, dynamic>.from(raw));
      if (release != null) releases.add(release);
    }
    return releases;
  }

  AppUpdateInfo? _fromReleaseJson(Map<String, dynamic> json) {
    final tag = '${json['tag_name'] ?? ''}'.trim();
    final version = AppVersion.tryParse(tag);
    if (version == null) return null;
    return AppUpdateInfo(
      version: version,
      tag: tag,
      title: '${json['name'] ?? ''}'.trim(),
      notes: '${json['body'] ?? ''}'.trim(),
      releaseUrl: '${json['html_url'] ?? ''}'.trim(),
      prerelease: json['prerelease'] == true,
      draft: json['draft'] == true,
      publishedAt: DateTime.tryParse('${json['published_at'] ?? ''}'),
      assets: _parseAssets(json['assets']),
    );
  }

  static List<AppUpdateAsset> _parseAssets(Object? raw) {
    if (raw is! List) return const [];
    final assets = <AppUpdateAsset>[];
    for (final item in raw) {
      if (item is! Map) continue;
      final map = Map<String, dynamic>.from(item);
      final name = '${map['name'] ?? ''}'.trim();
      final url = '${map['browser_download_url'] ?? ''}'.trim();
      if (name.isEmpty || url.isEmpty) continue;
      final rawSize = map['size'];
      final size = rawSize is num
          ? rawSize.toInt()
          : int.tryParse('${rawSize ?? ''}') ?? 0;
      assets.add(
        AppUpdateAsset(
          name: name,
          downloadUrl: url,
          size: size < 0 ? 0 : size,
          contentType: '${map['content_type'] ?? ''}'.trim(),
        ),
      );
    }
    return assets;
  }

  Future<List<AppUpdateInfo>> _fetchAtomReleases() async {
    final response = await _dio.get<String>(
      atomUrl,
      options: Options(
        responseType: ResponseType.plain,
        headers: {'Accept': 'application/atom+xml'},
      ),
    );
    final xml = response.data ?? '';
    final entries = RegExp(
      r'<entry>([\s\S]*?)</entry>',
    ).allMatches(xml).map((match) => match.group(1) ?? '');
    final releases = <AppUpdateInfo>[];
    for (final entry in entries) {
      final link = RegExp(
        r'<link[^>]*href="([^"]+)"',
      ).firstMatch(entry)?.group(1);
      if (link == null) continue;
      final url = _unescapeHtml(link);
      final segments = Uri.tryParse(url)?.pathSegments ?? const <String>[];
      final tag = segments.isEmpty ? '' : segments.last;
      final version = AppVersion.tryParse(tag);
      if (version == null) continue;
      final title = _plainText(_tag(entry, 'title'));
      final notes = _plainText(_tag(entry, 'content'));
      releases.add(
        AppUpdateInfo(
          version: version,
          tag: tag,
          title: title,
          notes: notes,
          releaseUrl: url,
          prerelease: version.isPrerelease,
          draft: false,
          publishedAt: DateTime.tryParse(_tag(entry, 'updated')),
        ),
      );
    }
    if (releases.isEmpty) {
      throw const AppUpdateException('GitHub Releases 订阅源为空');
    }
    return releases;
  }

  AppUpdateInfo? _pickLatest(
    List<AppUpdateInfo> releases,
    AppVersion current,
    bool includePrereleases,
  ) {
    AppUpdateInfo? best;
    for (final release in releases) {
      if (release.draft) continue;
      if (!includePrereleases && release.prerelease) continue;
      if (release.version.compareTo(current) <= 0) continue;
      if (best == null || release.version.compareTo(best.version) > 0) {
        best = release;
      }
    }
    return best;
  }

  static String _tag(String entry, String name) {
    final pattern =
        '<$name'
        r'[^>]*>([\s\S]*?)</'
        '$name'
        '>';
    return RegExp(pattern).firstMatch(entry)?.group(1) ?? '';
  }

  static String _plainText(String html) {
    final withoutTags = _unescapeHtml(html).replaceAll(RegExp(r'<[^>]+>'), ' ');
    return withoutTags
        .replaceAll(RegExp(r'[ \t]+'), ' ')
        .replaceAll(RegExp(r'\n\s*\n+'), '\n')
        .trim();
  }

  static String _unescapeHtml(String value) {
    return value
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        .replaceAll('&#39;', "'")
        .replaceAll('&amp;', '&');
  }
}
