import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sitecam_flutter/workspace.dart';
import 'package:sitecam_flutter/issue_category.dart';
import 'package:sitecam_flutter/sync_merge.dart';
void main(){
 test('category uses explicit field, independent of resolution',(){
  expect(issueCategory({}), 'unclassified');
  expect(issueColor({'issueType':'safety','resolved':true}),const Color(0xffd9262b));
  expect(issueColor({'issueType':'quality','resolved':true}),const Color(0xff174a87));
  Map<String,dynamic> snap(String type)=>{'unit':'d','drawing':{'id':'d','pins':[{'id':'p','issueType':type}]},'photos':[],'assets':{}};
  expect((mergeSnapshots(snap('unclassified'),snap('safety'),snap('unclassified'))['drawing']['pins'] as List).first['issueType'],'safety');
 });
 Widget host(Widget child)=>MaterialApp(locale:const Locale('vi'),supportedLocales:const [Locale('vi')],localizationsDelegates:GlobalMaterialLocalizations.delegates,home:Scaffold(body:child));
 testWidgets('rename dialog safely closes after editing with keyboard', (tester)async{
  String? name;
  await tester.pumpWidget(host(Builder(builder:(ctx)=>TextButton(onPressed:()async{name=await showDialog<String>(context:ctx,builder:(_)=>const WorkspaceNameDialog(title:'Đổi tên công trình',initial:'Old'));},child:const Text('Open')))));
  for(var i=0;i<3;i++){
   await tester.tap(find.text('Open'));await tester.pumpAndSettle();
   await tester.enterText(find.byType(TextField),'New $i');
   await tester.tap(find.text('Lưu'));await tester.pumpAndSettle();
   expect(name,'New $i');expect(tester.takeException(),isNull);
  }
 });
 testWidgets('note actions remain visible with keyboard and category saves', (tester)async{
  tester.view.physicalSize=const Size(360,740);tester.view.devicePixelRatio=1;
  addTearDown(tester.view.resetPhysicalSize);addTearDown(tester.view.resetDevicePixelRatio);addTearDown(tester.view.resetViewInsets);
  Map<String,dynamic>? patch;
  await tester.pumpWidget(host(Builder(builder:(ctx)=>TextButton(onPressed:()async{patch=await showDialog<Map<String,dynamic>>(context:ctx,builder:(_)=>const ClassicPinEditor(pin:{'id':'p','issueType':'unclassified'}));},child:const Text('Open')))));
  await tester.tap(find.text('Open'));await tester.pumpAndSettle();
  await tester.tap(find.byType(DropdownButtonFormField<String>));await tester.pumpAndSettle();await tester.tap(find.text('Lỗi an toàn').last);await tester.pumpAndSettle();
  await tester.enterText(find.byType(TextFormField).first,'Test');tester.view.viewInsets=const FakeViewPadding(bottom:330);await tester.pumpAndSettle();
  expect(find.text('Lưu').hitTestable(),findsOneWidget);await tester.tap(find.text('Lưu'));await tester.pumpAndSettle();
  expect(patch?['issueType'],'safety');expect(patch?['note'],'Test');expect(tester.takeException(),isNull);
 });
}
