import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toastification/toastification.dart';
import 'package:featherstack/core/localization/generated/app_localizations.dart';
import 'package:featherstack/core/widgets/app_toggle_switch.dart';
import 'package:featherstack/data/dto/website/website_create_metadata.dart';
import 'package:featherstack/data/dto/website/website_create_req.dart';
import 'package:featherstack/domain/entities/panel_capabilities.dart';
import 'package:featherstack/presentation/common/providers/panel_capabilities_provider.dart';
import 'package:featherstack/presentation/features/websites/providers/website_create_provider.dart';
import 'package:featherstack/presentation/features/websites/screens/create/website_create_static_page.dart';

/// 创建站点表单与宝塔能力矩阵的回归测试。
///
/// 宝塔创建接口不支持 SSL、数据库、IPv6 与自定义 FTP 账号，表单必须
/// 隐藏这些选项并提供说明；提交时也不能把这些字段静默带进请求。
void main() {
  const metadata = WebsiteCreateMetadata(websiteRootDir: '/www', groups: []);

  Widget app(PanelCapabilities capabilities, _FakeCreateController controller) {
    return ProviderScope(
      overrides: [
        activePanelCapabilitiesProvider.overrideWithValue(capabilities),
        websiteCreateMetadataProvider.overrideWith((ref) async => metadata),
        websiteCreateControllerProvider.overrideWith(() => controller),
      ],
      child: const ToastificationWrapper(
        child: CupertinoApp(
          locale: Locale('zh'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: WebsiteCreateStaticPage(serverId: 1),
        ),
      ),
    );
  }

  Future<void> fillRequiredFields(WidgetTester tester) async {
    final fields = find.byType(CupertinoTextField);
    await tester.enterText(fields.at(0), 'demo.example.com');
    await tester.enterText(fields.at(1), 'demo');
    await tester.pump();
  }

  testWidgets('baota hides SSL and FTP credentials, keeps FTP toggle', (
    tester,
  ) async {
    final controller = _FakeCreateController();
    await tester.pumpWidget(app(PanelCapabilities.baota, controller));
    await tester.pump();

    expect(find.text('SSL 与访问'), findsNothing);
    expect(find.text('FTP'), findsOneWidget);
    expect(find.text('宝塔会自动生成 FTP 账号和密码，可在宝塔面板中查看。'), findsOneWidget);
    expect(find.text('账号'), findsNothing);
    // 宝塔 AddSite 不接受 IPv6 参数，开关也不应展示。
    expect(find.text('启用 IPv6'), findsNothing);

    await fillRequiredFields(tester);
    await tester.tap(find.text('创建'));
    await tester.pump();

    final req = controller.lastRequest;
    expect(req, isNotNull);
    expect(req!.enableSSL, isFalse);
    expect(req.websiteSSLID, 0);
    expect(req.createDb, isFalse);
    expect(req.ipv6, isFalse);
    expect(req.enableFtp, isFalse);
    expect(req.ftpUser, isEmpty);
    expect(req.ftpPassword, isEmpty);

    await _dispose(tester);
  });

  testWidgets('baota FTP toggle submits only the boolean, no credentials', (
    tester,
  ) async {
    final controller = _FakeCreateController();
    await tester.pumpWidget(app(PanelCapabilities.baota, controller));
    await tester.pump();

    // 只有 FTP 一个开关；开启后仍不出现账号/密码输入。
    await tester.tap(find.byType(AppToggleSwitch));
    await tester.pump();
    expect(find.text('账号'), findsNothing);

    await fillRequiredFields(tester);
    await tester.tap(find.text('创建'));
    await tester.pump();

    final req = controller.lastRequest;
    expect(req, isNotNull);
    expect(req!.enableFtp, isTrue);
    expect(req.ftpUser, isEmpty);
    expect(req.ftpPassword, isEmpty);

    await _dispose(tester);
  });

  testWidgets('1Panel keeps SSL and custom FTP credentials', (tester) async {
    final controller = _FakeCreateController();
    await tester.pumpWidget(app(PanelCapabilities.onePanel, controller));
    await tester.pump();

    expect(find.text('SSL 与访问'), findsOneWidget);
    expect(find.text('宝塔会自动生成 FTP 账号和密码，可在宝塔面板中查看。'), findsNothing);

    // 开关顺序：SSL、FTP、IPv6。
    await tester.tap(find.byType(AppToggleSwitch).at(1));
    await tester.pump();
    expect(find.text('账号'), findsOneWidget);

    await _dispose(tester);
  });
}

Future<void> _dispose(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  // Toastification 的自动关闭计时器为 4 秒，推进到它结束再收尾。
  await tester.pump(const Duration(seconds: 5));
}

class _FakeCreateController extends WebsiteCreateController {
  WebsiteCreateReq? lastRequest;

  @override
  AsyncValue<void> build() => const AsyncData(null);

  @override
  Future<bool> createWebsite(WebsiteCreateReq req) async {
    lastRequest = req;
    state = const AsyncData(null);
    return false;
  }
}
