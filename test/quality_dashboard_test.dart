import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import '../lib/quality_dashboard.dart';
import '../lib/ui_language.dart';

void main() {
  // UiText uses the widget locale, not the default language of the test runner.
  // Exercise both Vietnamese and English while preserving the read-only checks.
  for (final entry in const {'vi': 'Dashboard chất lượng', 'en': 'Quality dashboard'}.entries) {
    testWidgets('dashboard reads metadata and displays summary without modifying project (${entry.key})', (tester) async {
      const channel = MethodChannel('sitecam/workspace');
      final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final previousLanguage = uiLanguage.value;
      uiLanguage.value = entry.key;
      addTearDown(() => uiLanguage.value = previousLanguage);
      final project = <String, dynamic>{'id': 'P', 'name': 'Project', 'drawings': <dynamic>[]};
      final original = <String, dynamic>{'id': 'P', 'name': 'Project', 'drawings': <dynamic>[]};
      final calls = <MethodCall>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        return <String, dynamic>{'total': 2, 'resolved': 1, 'open': 1, 'overdue': 1, 'soon': 0, 'repeat': 0, 'uncertain': 0, 'rate': 50.0, 'levels': {'A': 0, 'B': 2, 'C': 0, 'D': 0}, 'teams': <String>[], 'rows': <dynamic>[], 'issues': <dynamic>[], 'trend': <dynamic>[], 'today': '2026-12-05', 'excluded': 0, 'unknownFound': 0};
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      await tester.pumpWidget(MaterialApp(
        locale: Locale(entry.key),
        supportedLocales: uiLanguages.keys.map((code) => Locale(code)).toList(),
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: QualityDashboardScreen(
          project: project,
          loadJobs: () async => [{'projectId': 'P', 'imageBytes': [1, 2, 3]}],
          openPhotos: (_, __, ___) {},
        ),
      ));
      await tester.pumpAndSettle();
      expect(Localizations.localeOf(tester.element(find.byType(QualityDashboardScreen))).languageCode, entry.key);
      expect(find.text(entry.value), findsOneWidget);
      expect(find.text('Project'), findsOneWidget);
      expect(find.text('50.0%'), findsOneWidget);
      expect(calls, hasLength(1));
      expect(calls.single.method, 'qualityDashboard');
      expect(calls.single.arguments['project']['id'], 'P');
      expect(calls.single.arguments['period'], 'all');
      expect(calls.single.arguments['jobs'][0].containsKey('imageBytes'), isFalse);
      expect(project, equals(original));
      expect(tester.takeException(), isNull);
    });
  }
}
