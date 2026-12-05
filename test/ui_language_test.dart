import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import '../lib/ui_language.dart';
import '../lib/stamp_style.dart';

void main() {
  test('all catalog entries have four non-empty translations and Vietnamese fallback', () {
    expect(uiLanguages.length, 5);
    for (final e in uiCatalog.entries) {
      expect(e.value.length, 4);
      expect(e.value.every((s) => s.trim().isNotEmpty), isTrue);
      expect(tr(e.key, lang: 'vi'), e.key);
      expect(tr(e.key, lang: 'unknown'), e.key);
    }
    expect(tr('Project 001 / GROWIN',lang:'ja'),'Project 001 / GROWIN');
    expect(safeUiLanguage(null),'vi');
    expect(StampStyle.labels('ja').length,4);
    expect(StampStyle.labels('ko').length,4);
  });
  testWidgets('UiText follows locale without translating user-entered Text', (tester) async {
    for (final lang in uiLanguages.keys) {
      await tester.pumpWidget(MaterialApp(locale:Locale(lang),
        supportedLocales:uiLanguages.keys.map((e)=>Locale(e)).toList(),
        localizationsDelegates:GlobalMaterialLocalizations.delegates,
        home:const Scaffold(body:Column(children:[UiText('Công trình'), Text('Tên công trình')]))));
      await tester.pumpAndSettle();
      expect(find.text(tr('Công trình',lang:lang)),findsOneWidget);
      expect(find.text('Tên công trình'),findsOneWidget);
    }
  });
}
