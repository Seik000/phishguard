import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phishguard/models/case_file.dart';
import 'package:phishguard/models/indicator.dart';
import 'package:phishguard/theme/app_theme.dart';
import 'package:phishguard/widgets/async_state_view.dart';
import 'package:phishguard/widgets/case_card.dart';
import 'package:phishguard/widgets/risk_meter.dart';
import 'package:phishguard/widgets/verdict_badge.dart';

Widget _wrap(Widget child) => MaterialApp(
      theme: AppTheme.dark(),
      home: Scaffold(body: child),
    );

CaseFile _case({
  Verdict verdict = Verdict.suspicious,
  int score = 40,
  String title = 'Fake HBL login',
}) =>
    CaseFile(
      id: 'case-1',
      ownerId: 'user-1',
      title: title,
      rawText: 'verify at https://hbl-verify.top',
      verdict: verdict,
      riskScore: score,
      indicators: const <Indicator>[
        Indicator(type: IndicatorType.url, value: 'https://hbl-verify.top'),
      ],
      createdAt: DateTime.now().toUtc().subtract(const Duration(minutes: 3)),
      updatedAt: DateTime.now().toUtc(),
      commentCount: 2,
    );

void main() {
  testWidgets('AsyncStateView shows a retry that calls back on error',
      (WidgetTester tester) async {
    int retries = 0;
    await tester.pumpWidget(_wrap(AsyncStateView(
      isLoading: false,
      isEmpty: false,
      errorMessage: 'The registry did not answer in time.',
      onRetry: () => retries++,
      child: const Text('content'),
    )));

    expect(find.text('The registry did not answer in time.'), findsOneWidget);
    expect(find.text('content'), findsNothing);

    await tester.tap(find.text('Retry'));
    await tester.pump();

    expect(retries, 1);
  });

  testWidgets('AsyncStateView shows the empty state with its message',
      (WidgetTester tester) async {
    await tester.pumpWidget(_wrap(AsyncStateView(
      isLoading: false,
      isEmpty: true,
      errorMessage: null,
      onRetry: () {},
      emptyTitle: 'The queue is empty',
      emptyMessage: 'Report a suspicious message.',
      child: const Text('content'),
    )));

    expect(find.text('The queue is empty'), findsOneWidget);
    expect(find.text('Report a suspicious message.'), findsOneWidget);
  });

  testWidgets('AsyncStateView shows a spinner while loading',
      (WidgetTester tester) async {
    await tester.pumpWidget(_wrap(AsyncStateView(
      isLoading: true,
      isEmpty: false,
      errorMessage: null,
      onRetry: () {},
      loadingLabel: 'Syncing cases',
      child: const Text('content'),
    )));

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('Syncing cases'), findsOneWidget);
  });

  testWidgets('CaseCard shows the verdict, score and host',
      (WidgetTester tester) async {
    await tester.pumpWidget(_wrap(CaseCard(caseFile: _case(), onTap: () {})));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Fake HBL login'), findsOneWidget);
    expect(find.text('Suspicious'), findsOneWidget);
    expect(find.text('40/100'), findsOneWidget);
    expect(find.text('hbl-verify.top'), findsOneWidget);
  });

  testWidgets('RiskMeter animates to the score', (WidgetTester tester) async {
    await tester.pumpWidget(_wrap(
      const RiskMeter(score: 82, verdict: Verdict.malicious),
    ));
    await tester.pump(const Duration(milliseconds: 800));
    expect(find.text('82'), findsOneWidget);
    expect(find.text('/100 risk'), findsOneWidget);
  });

  testWidgets('VerdictBadge renders the label for each verdict',
      (WidgetTester tester) async {
    for (final Verdict verdict in Verdict.values) {
      await tester.pumpWidget(_wrap(VerdictBadge(verdict: verdict)));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text(verdict.label), findsOneWidget);
    }
  });

  testWidgets('CaseCard lays out on a narrow phone without overflowing',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(320 * 3, 640 * 3);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_wrap(CaseCard(
      caseFile: _case(
          title: 'A very long case title that would overflow a narrow card if '
              'it were not wrapped properly'),
      onTap: () {},
    )));
    await tester.pump(const Duration(milliseconds: 300));

    expect(tester.takeException(), isNull);
  });
}
