import 'package:flutter_test/flutter_test.dart';
import 'package:sitecam_flutter/sync_merge.dart';
Map<String,dynamic> snap(List<Map<String,dynamic>> pins,{List<Map<String,dynamic>> photos=const [],Map<String,dynamic> extra=const {}})=>{'unit':'drawing','drawing':{'id':'drawing','name':'plan','pins':pins},'photos':photos,'assets':{'drawing':{'sha':'x'},...extra}};
void main(){
  test('independent edits merge without overwriting',(){final base=snap([{'id':'1','note':'a'},{'id':'2','note':'b'}]);final a=snap([{'id':'1','note':'A'},{'id':'2','note':'b'}]);final b=snap([{'id':'1','note':'a'},{'id':'2','note':'B'}]);expect(mergeSnapshots(base,a,b)['drawing']['pins'],[{'id':'1','note':'A'},{'id':'2','note':'B'}]);});
  test('same pin conflicting edits are rejected',(){final base=snap([{'id':'1','note':'a'}]);expect(()=>mergeSnapshots(base,snap([{'id':'1','note':'x'}]),snap([{'id':'1','note':'y'}])),throwsStateError);});
  test('photos are unioned without loss',(){final base=snap([]);final a=snap([],photos:[{'id':'A'}],extra:{'photo:A':{'sha':'a'}});final b=snap([],photos:[{'id':'B'}],extra:{'photo:B':{'sha':'b'}});final result=mergeSnapshots(base,a,b);expect(result['photos'],[{'id':'A'},{'id':'B'}]);expect((result['assets'] as Map).length,3);});
  test('same photo ID with different bytes is rejected',(){final base=snap([]);final a=snap([],photos:[{'id':'A'}],extra:{'photo:A':{'sha':'a'}});final b=snap([],photos:[{'id':'A'}],extra:{'photo:A':{'sha':'b'}});expect(()=>mergeSnapshots(base,a,b),throwsStateError);});
}
