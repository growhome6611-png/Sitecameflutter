import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import '../lib/quality_dashboard.dart';

void main(){
  testWidgets('dashboard reads metadata and displays summary without modifying project', (tester) async {
    const channel=MethodChannel('sitecam/workspace');
    final messenger=TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final project=<String,dynamic>{'id':'P','name':'Project','drawings':<dynamic>[]};
    messenger.setMockMethodCallHandler(channel,(call)async{
      expect(call.method,'qualityDashboard');
      expect(call.arguments['project']['id'],'P');
      expect(call.arguments['period'],'all');
      expect(call.arguments['jobs'][0].containsKey('imageBytes'),isFalse);
      return <String,dynamic>{'total':2,'resolved':1,'open':1,'overdue':1,'soon':0,'repeat':0,'uncertain':0,'rate':50.0,'levels':{'A':0,'B':2,'C':0,'D':0},'teams':<String>[],'rows':<dynamic>[],'issues':<dynamic>[],'trend':<dynamic>[],'today':'2026-12-05','excluded':0,'unknownFound':0};
    });
    addTearDown(()=>messenger.setMockMethodCallHandler(channel,null));
    await tester.pumpWidget(MaterialApp(home:QualityDashboardScreen(project:project,loadJobs:()async=>[{'projectId':'P','imageBytes':[1,2,3]}],openPhotos:(_,__,___){})));
    await tester.pumpAndSettle();
    expect(find.text('Dashboard chất lượng'),findsOneWidget);
    expect(find.text('Project'),findsOneWidget);
    expect(find.text('50.0%'),findsOneWidget);
    expect(project['drawings'],isEmpty);
  });
}
