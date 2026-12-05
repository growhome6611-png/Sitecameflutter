import 'package:flutter_test/flutter_test.dart';
import 'package:sitecam_flutter/drive_delta.dart';
void main(){
  test('index supports new uploads, duplicate names and unit grouping',(){
    final hash=List.filled(64,'a').join();final unit='11111111-1111-1111-1111-111111111111';
    final index=RemoteFiles([{'id':'a','name':'SCF_blob_$hash'},{'id':'b','name':'SCF_rev_${unit}_$hash.json'},{'id':'c','name':'SCF_rev_field_$hash.json'}]);
    index.add({'id':'d','name':'SCF_blob_$hash'});expect(index.named('SCF_blob_$hash').length,2);expect(index.revisions(unit).single['id'],'b');expect(index.units.toSet(),{unit,'field'});
    expect(index.named('missing'),isEmpty);
    index.add({'id':'e','name':'SCF_rev_${unit}_broken.json'});expect(index.revisions(unit).length,2);
  });
  test('revision cache requires live checksum and size and protects nested maps',(){
    final c=RevisionCache();final source={'content':{'pins':[{'note':'original'}]}};c.put('sha',50,source);
    ((source['content']!['pins'] as List).first as Map)['note']='changed';
    final live={'sha256Checksum':'sha','size':'50'};final hit=c.lookup('sha',live)!;
    expect(hit['content']['pins'][0]['note'],'original');hit['content']['pins'][0]['note']='modified';
    expect(c.lookup('sha',live)!['content']['pins'][0]['note'],'original');
    expect(c.lookup('sha',{'size':'50'}),isNull);expect(c.lookup('sha',{'sha256Checksum':'other','size':'50'}),isNull);expect(c.lookup('sha',{'sha256Checksum':'sha','size':'51'}),isNull);
  });
  test('revision cache bounds, eviction and logout clear',(){final c=RevisionCache(maxBytes:100,maxEntries:2);c.put('a',40,{});c.put('b',40,{});c.lookup('a',{'sha256Checksum':'a','size':'40'});c.put('c',40,{});expect(c.count,2);expect(c.lookup('b',{'sha256Checksum':'b','size':'40'}),isNull);c.put('big',101,{});expect(c.count,2);c.clear();expect(c.count,0);});
  test('same asset requires both digest and size',(){final a={'sha':'a','size':12};expect(sameAsset(a,{'sha':'a','size':12}),isTrue);expect(sameAsset(a,{'sha':'a','size':13}),isFalse);expect(sameAsset(null,a),isFalse);});
}
