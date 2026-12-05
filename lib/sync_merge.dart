import 'dart:convert';

Object? _canonical(Object? v){if(v is Map){final keys=v.keys.cast<String>().toList()..sort();return {for(final k in keys)k:_canonical(v[k])};}if(v is List)return v.map(_canonical).toList();return v;}
bool sameContent(Object? a,Object? b)=>jsonEncode(_canonical(a))==jsonEncode(_canonical(b));
Map<String,dynamic> _m(Object? v)=>Map<String,dynamic>.from(v as Map);
Object? _choose(Object? base,Object? a,Object? b,String label){if(sameContent(a,b))return a;if(sameContent(base,a))return b;if(sameContent(base,b))return a;throw StateError('Xung đột $label: hai thiết bị cùng sửa');}
Map<String,dynamic> _byId(Object? v)=>{for(final r in (v as List? ?? []).map(_m))r['id'] as String:r};
List<Map<String,dynamic>> _mergePins(Object? base,Object? a,Object? b){final x=_byId(base),y=_byId(a),z=_byId(b);final ids={...x.keys,...y.keys,...z.keys}.toList()..sort();final out=<Map<String,dynamic>>[];for(final id in ids){final value=_choose(x[id],y[id],z[id],'ghim $id');if(value!=null)out.add(_m(value));}return out;}
/// 3-way merge: independent pins can be edited concurrently; immutable photos are unioned.
/// Concurrent edits to the same pin, or changes to immutable drawing content, are blocked.
Map<String,dynamic> mergeSnapshots(Map<String,dynamic> base,Map<String,dynamic> a,Map<String,dynamic> b){
  if(a['unit']!=b['unit']||base['unit']!=a['unit'])throw StateError('Không cùng bản vẽ');
  final da=a['drawing'],db=b['drawing'],dx=base['drawing'];Map<String,dynamic>? drawing;
  if(da!=null&&db!=null&&dx!=null){final x=_m(dx),y=_m(da),z=_m(db);final xp=x.remove('pins'),yp=y.remove('pins'),zp=z.remove('pins');drawing=_m(_choose(x,y,z,'thông tin bản vẽ'));drawing['pins']=_mergePins(xp,yp,zp);}else if(da!=null||db!=null||dx!=null){final selected=_choose(dx,da,db,'bản vẽ');if(selected!=null)drawing=_m(selected);}
  final photos=<String,dynamic>{};final assets=<String,dynamic>{};
  for(final source in [base,a,b]){for(final entry in _byId(source['photos']).entries){if(photos.containsKey(entry.key)&&!sameContent(photos[entry.key],entry.value))throw StateError('Ảnh cùng ID nhưng khác metadata');photos[entry.key]=entry.value;}for(final e in _m(source['assets']).entries){if(assets.containsKey(e.key)&&!sameContent(assets[e.key],e.value))throw StateError('Nội dung file cùng ID không giống nhau');assets[e.key]=e.value;}}
  final ids=photos.keys.toList()..sort();return {'unit':a['unit'],'drawing':drawing,'photos':[for(final id in ids)photos[id]],'assets':assets};
}

/// Validate the immutable revision graph. Missing ancestors are possible after
/// older versions pruned history; cycles or unreachable nodes are not valid.
List<String> revisionHeads(Map<String,Map<String,dynamic>> nodes){
  final referenced=<String>{};
  for(final e in nodes.entries){final parents=(e.value['parents'] as List).cast<String>();if(parents.length!=parents.toSet().length||parents.contains(e.key))throw StateError('Chuỗi phiên bản không hợp lệ');referenced.addAll(parents);}
  final heads=nodes.keys.where((h)=>!referenced.contains(h)).toList()..sort();
  if(nodes.isNotEmpty&&heads.isEmpty)throw StateError('Chuỗi phiên bản không có đầu');
  final done=<String>{},visiting=<String>{};
  void visit(String h){if(!nodes.containsKey(h)||done.contains(h))return;if(!visiting.add(h))throw StateError('Chuỗi phiên bản có vòng lặp');for(final p in (nodes[h]!['parents'] as List).cast<String>()){visit(p);}visiting.remove(h);done.add(h);}
  for(final h in heads){visit(h);}if(done.length!=nodes.length)throw StateError('Chuỗi phiên bản không liên kết');return heads;
}
