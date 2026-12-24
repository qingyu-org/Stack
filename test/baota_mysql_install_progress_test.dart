import 'package:featherstack/core/localization/generated/app_localizations.dart';
import 'package:featherstack/data/dto/baota/baota_extra_dtos.dart';
import 'package:featherstack/presentation/features/baota/widgets/baota_mysql_service_panel.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter_test/flutter_test.dart';

/// 安装中的 MySQL 5.7：任务队列里只有这一条，日志是滚动的下载输出。
const _downloadingLines =
    '18150K ........................ 15% 182K 16m31s\n'
    '18200K ........................ 15% 123K 16m36s\n'
    '18550K ........................ 16% 46.8K 16m33s';

final _installTask = BaotaBackgroundTask.fromJson({
  'id': 27350,
  'name': '安装[mysql-5.7]',
  'status': -1,
  'addtime': '2026-12-23 00:04:00',
  'log': _downloadingLines,
});

Future<void> _pumpCard(WidgetTester tester, BaotaBackgroundTask task) async {
  tester.view.physicalSize = const Size(1170, 2532);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    CupertinoApp(
      locale: const Locale('zh'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: CupertinoPageScaffold(
        child: SingleChildScrollView(
          child: BaotaMysqlInstallProgressCard(
            task: task,
            version: '5.7',
            onRefresh: () {},
            onOpenTasks: () {},
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

String _text(WidgetTester tester, Finder finder) =>
    tester.widget<Text>(finder).data ?? '';

void main() {
  testWidgets('install card names the panel task and its real output', (
    tester,
  ) async {
    await _pumpCard(tester, _installTask);

    // 状态行沿用任务标题，和面板消息盒子里的“安装[mysql-5.7]”对得上。
    expect(find.text('正在安装 MySQL 5.7'), findsOneWidget);
    // 任务名 / 最后一段带百分比的输出 / 任务 id 都在卡片上。
    expect(
      find.textContaining('任务：安装[mysql-5.7]'),
      findsOneWidget,
      reason: '卡片要说明自己在跟哪个后台任务',
    );
    expect(
      find.textContaining('18550K ........................ 16% 46.8K 16m33s'),
      findsWidgets,
      reason: '实时输出要取日志里最后一段带百分比的读数',
    );
    expect(find.textContaining('id 27350'), findsOneWidget);
    // 面板给出的百分比只是日志里的数字，必须说清楚，不能当成安装进度。
    expect(find.textContaining('不代表安装进度'), findsOneWidget);
    // 创建时间与“可离开此页”的说明保留。
    expect(find.textContaining('2026-12-23 00:04:00'), findsOneWidget);
    expect(find.textContaining('进度每 2 秒自动刷新'), findsOneWidget);
  });

  testWidgets('log box opens at the newest output line', (tester) async {
    await _pumpCard(tester, _installTask);

    final logBox = tester.widget<SingleChildScrollView>(
      find.descendant(
        of: find.byKey(const ValueKey('mysql-install-task-log')),
        matching: find.byType(SingleChildScrollView),
      ),
    );
    expect(logBox.reverse, isTrue, reason: '面板一直在追加日志，滚动框应停在底部的最新输出');
  });

  testWidgets('falls back to the parsed percent when the log is empty', (
    tester,
  ) async {
    await _pumpCard(
      tester,
      BaotaBackgroundTask.fromJson({
        'id': 27351,
        'name': '安装[mysql-5.7]',
        'status': -1,
        'progress': 12,
      }),
    );

    // 面板直接给了 progress，没有日志：不能把“实时输出”显示成空的。
    expect(_text(tester, find.textContaining('实时输出：')).isNotEmpty, isTrue);
  });
}
