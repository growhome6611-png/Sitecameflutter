import 'dart:convert';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'workspace.dart';
import 'sync_merge.dart';
import 'drive_delta.dart';

// Separate, immutable Flutter revisions. Never write into legacy Web folders.
const _format='sitecam-flutter-sync-1';
const _folderName='SITECAM_FLUTTER_V75';
const _scope='https://www.googleapis.com/auth/drive';
const defaultWebClient='14365016820-n4dh9p51i0e10iimq9pa23ie1mmbn2sv.apps.googleusercontent.com';
final _uuid=RegExp(r'^[a-f0-9]{8}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{12}$');
final _hex=RegExp(r'^[a-f0-9]{64}$');
String _sha(List<int> bytes)=>sha256.convert(bytes).toString();
Object? _ordered(Object? v){if(v is Map){final keys=v.keys.map((k)=>k.toString()).toList()..sort();return {for(final k in keys)k:_ordered(v[k])};}if(v is List)return v.map(_ordered).toList();return v;}
Uint8List _json(Object? v)=>Uint8List.fromList(utf8.encode(jsonEncode(_ordered(v))));
Map<String,dynamic> _map(Object? v)=>Map<String,dynamic>.from(v as Map);
String _hash(Object? v)=>_sha(_json(v));
String _id(String value){final h=_sha(utf8.encode(value));return '${h.substring(0,8)}-${h.substring(8,12)}-${h.substring(12,16)}-${h.substring(16,20)}-${h.substring(20,32)}';}
String _string(Object? v)=>v?.toString()??'';
class DriveSync {
  DriveSync(this.prefs);
  final SharedPreferences prefs;
  GoogleSignIn? _google;
  GoogleSignInAccount? account;
  bool busy=false;
  final _revisionCache=RevisionCache();
  http.Client? _connection;
  SyncMetrics? _metrics;
  String lastMetrics='';
  String status='Chưa kết nối Drive';
  bool get auto=>prefs.getBool('drive75auto')??false;
  String get client=>prefs.getString('drive75client')??defaultWebClient;
  GoogleSignIn get google=>_google??=GoogleSignIn(scopes:[_scope],serverClientId:client);
  Future<void> configure(String value)async{if(busy)throw StateError('Đang đồng bộ');if(value==client)return;if(account!=null)await logout();if(!value.endsWith('.apps.googleusercontent.com'))throw FormatException('OAuth Web Client ID không hợp lệ');await prefs.setString('drive75client',value);_google=null;}
  Future<void> restore()async{if(!(prefs.getBool('drive75connected')??false)||busy)return;try{account=await google.signInSilently();status=account==null?'Cần đăng nhập lại':'Đã kết nối ${account!.email}';}catch(e){status='Cần đăng nhập lại: $e';}}
  Future<void> login()async{if(busy)return;account=await google.signIn();if(account==null){status='Đã hủy đăng nhập';return;}if(!await google.requestScopes([_scope])){await google.signOut();account=null;throw StateError('Chưa cấp quyền Google Drive');}await prefs.setBool('drive75connected',true);status='Đã kết nối ${account!.email}';}
  Future<void> logout()async{if(busy)throw StateError('Đang đồng bộ');await google.signOut();account=null;_revisionCache.clear();lastMetrics='';await prefs.setBool('drive75connected',false);status='Đã ngắt kết nối';}
  static ({String id,String key}) folder(String link){final text=link.trim();final uri=Uri.tryParse(text);String id=text,key='';if(uri!=null&&uri.hasScheme){if(uri.scheme!='https'||uri.host!='drive.google.com')throw FormatException('Link phải là thư mục Google Drive');final parts=uri.pathSegments;final i=parts.indexOf('folders');id=i>=0&&i+1<parts.length?parts[i+1]:uri.queryParameters['id']??'';key=uri.queryParameters['resourcekey']??'';}if(!RegExp(r'^[A-Za-z0-9_-]{10,160}$').hasMatch(id)||!RegExp(r'^[A-Za-z0-9_-]{0,160}$').hasMatch(key))throw FormatException('ID thư mục Drive không hợp lệ');return (id:id,key:key);}
  Future<Map<String,String>> _headers(Map<String,dynamic> p)async{final a=account;if(a==null)throw StateError('Đăng nhập Google trước');final f=folder(_string(p['driveLink']));return {...await a.authHeaders,if(f.key.isNotEmpty)'X-Goog-Drive-Resource-Keys':'${f.id}/${f.key}'};}
  Uri _api(String path,[Map<String,String> q=const {}])=>Uri.https('www.googleapis.com',path,q);
  Future<http.Response> _call(String verb,Uri u,Map<String,dynamic> p,{List<int>? bytes,String? mime})async{final h=await _headers(p);if(mime!=null)h['Content-Type']=mime;final client=_connection??http.Client();if(_metrics!=null)_metrics!.requests++;final http.Response r;try{r=await (switch(verb){'GET'=>client.get(u,headers:h),'PATCH'=>client.patch(u,headers:h,body:bytes),_=>client.post(u,headers:h,body:bytes)}).timeout(const Duration(seconds:90));}finally{if(_connection==null)client.close();}if(r.statusCode<200||r.statusCode>=300){final body=utf8.decode(r.bodyBytes,allowMalformed:true);throw StateError('Drive HTTP ${r.statusCode}: ${body.length>250?body.substring(0,250):body}');}return r;}
  Future<List<Map<String,dynamic>>> _list(Map<String,dynamic> p,String parent)async{final all=<Map<String,dynamic>>[];String? token;do{final r=await _call('GET',_api('/drive/v3/files',{'q':"'$parent' in parents and trashed = false",'fields':'nextPageToken,incompleteSearch,files(id,name,mimeType,size,sha256Checksum,parents,appProperties,modifiedTime)','pageSize':'1000','supportsAllDrives':'true','includeItemsFromAllDrives':'true',if(token!=null)'pageToken':token}),p);final m=_map(jsonDecode(r.body));if(m['incompleteSearch']==true)throw StateError('Drive trả danh sách chưa đầy đủ');all.addAll(maps(m['files']));token=m['nextPageToken'] as String?;if(all.length>10000)throw StateError('Thư mục quá lớn (10.000 file)');}while(token!=null);return all;}
  Future<Uint8List> _download(Map<String,dynamic> p,Map<String,dynamic> file,{int max=100*1024*1024})async{final size=int.tryParse(_string(file['size']));if(size==null||size<1||size>max)throw StateError('File quá lớn hoặc không rõ dung lượng: ${file['name']}');final r=await _call('GET',_api('/drive/v3/files/${file['id']}',{'alt':'media','supportsAllDrives':'true'}),p);if(_metrics!=null){_metrics!.downloaded++;_metrics!.downloadBytes+=r.bodyBytes.length;}if(r.bodyBytes.length!=size)throw StateError('Dung lượng tải về không khớp');return r.bodyBytes;}
  Future<Map<String,dynamic>> _upload(Map<String,dynamic> p,String parent,String name,Uint8List bytes,String mime)async{final boundary='sitecam_${DateTime.now().microsecondsSinceEpoch}_${_sha(bytes).substring(0,12)}';final body=BytesBuilder(copy:false)..add(utf8.encode('--$boundary\r\nContent-Type: application/json; charset=UTF-8\r\n\r\n${jsonEncode({'name':name,'parents':[parent],'mimeType':mime,'appProperties':{'scfFormat':_format}})}\r\n--$boundary\r\nContent-Type: $mime\r\n\r\n'))..add(bytes)..add(utf8.encode('\r\n--$boundary--\r\n'));final r=await _call('POST',_api('/upload/drive/v3/files',{'uploadType':'multipart','supportsAllDrives':'true','fields':'id,name,mimeType,size,sha256Checksum,parents,appProperties'}),p,bytes:body.takeBytes(),mime:'multipart/related; boundary=$boundary');if(_metrics!=null){_metrics!.uploaded++;_metrics!.uploadBytes+=bytes.length;}final f=_map(jsonDecode(r.body));await _verify(p,f,_sha(bytes),bytes.length);return f;}
  Future<void> _verify(Map<String,dynamic> p,Map<String,dynamic> f,String hash,int size)async{if(int.tryParse(_string(f['size']))!=size)throw StateError('Dung lượng Drive không khớp');final remote=_string(f['sha256Checksum']);if(remote.isNotEmpty){if(remote!=hash)throw StateError('SHA-256 Drive không khớp');return;}if(_sha(await _download(p,f,max:size))!=hash)throw StateError('Kiểm tra SHA-256 thất bại');}
  Future<String> checkFolder(Map<String,dynamic> p)async{final root=folder(_string(p['driveLink'])).id;final r=await _call('GET',_api('/drive/v3/files/$root',{'fields':'id,name,mimeType,capabilities(canAddChildren)','supportsAllDrives':'true'}),p);final m=_map(jsonDecode(r.body));if(m['mimeType']!='application/vnd.google-apps.folder')throw StateError('Link không phải thư mục');final canWrite=_map(m['capabilities'])['canAddChildren']==true;return 'Thư mục đã kiểm tra: ${m['name']} · ${canWrite?'Có quyền thêm dữ liệu':'Chỉ đọc / chưa có quyền thêm dữ liệu'}';}
  Future<String> _subfolder(Map<String,dynamic> p)async{final root=folder(_string(p['driveLink'])).id;final r=await _call('GET',_api('/drive/v3/files/$root',{'fields':'id,mimeType,capabilities(canAddChildren)','supportsAllDrives':'true'}),p);final m=_map(jsonDecode(r.body));if(m['mimeType']!='application/vnd.google-apps.folder')throw StateError('Link không phải thư mục');var found=(await _list(p,root)).where((f)=>f['name']==_folderName&&f['mimeType']=='application/vnd.google-apps.folder').toList();if(found.isEmpty){if(_map(m['capabilities'])['canAddChildren']!=true)throw StateError('Không có quyền tạo thư mục Flutter');await _call('POST',_api('/drive/v3/files',{'supportsAllDrives':'true','fields':'id'}),p,bytes:_json({'name':_folderName,'mimeType':'application/vnd.google-apps.folder','parents':[root]}),mime:'application/json');found=(await _list(p,root)).where((f)=>f['name']==_folderName&&f['mimeType']=='application/vnd.google-apps.folder').toList();}if(found.length!=1)throw StateError('Có nhiều thư mục Flutter trùng tên hoặc chưa nhìn thấy thư mục vừa tạo. Kiểm tra Drive.');return found.single['id'] as String;}
  Future<Uint8List> _asset(String key,String unit)async{final b=key=='drawing'?await filesChannel.invokeMethod<Uint8List>('readDrawing',{'id':unit}):await photosChannel.invokeMethod<Uint8List>('read',{'id':key.substring(6)});if(b==null||b.isEmpty||b.length>100*1024*1024)throw StateError('Thiếu file $key');return b;}
  Future<Map<String,dynamic>?> _drawingFingerprint(String unit) async {
    final r=await filesChannel.invokeMapMethod<String,dynamic>('drawingFingerprint',{'id':unit});
    return r==null?null:_checkedFingerprint(r,100*1024*1024);
  }
  Map<String,dynamic> _checkedFingerprint(Object? value,int max){
    final a=_map(value);if(!_hex.hasMatch(_string(a['sha']))||a['size'] is! int||(a['size'] as int)<1||(a['size'] as int)>max)throw StateError('Dấu vân tay file không hợp lệ');return a;
  }
  Future<Map<String,dynamic>> _photoFingerprints(List<String> ids)async{
    if(ids.isEmpty)return {};
    final r=await photosChannel.invokeMapMethod<String,dynamic>('fingerprints',{'ids':ids});
    if(r==null)throw StateError('Không đọc được thông tin ảnh');return r;
  }
  static const _photoFields=['id','location','time','count','pinId','kind','stamp','createdMs'];
  Map<String,dynamic> _photoMeta(Map<String,dynamic> j)=>{for(final k in _photoFields)k:j[k]};
  Future<Map<String,dynamic>> _snapshot(Map<String,dynamic> p,String unit,Map<String,dynamic>? d,List<Map<String,dynamic>> jobs)async{
    final photos=<Map<String,dynamic>>[];final assets=<String,dynamic>{};
    if(d!=null){final a=await _drawingFingerprint(unit);if(a==null)throw StateError('Thiếu bản vẽ nội bộ');assets['drawing']=a;}
    final rows=jobs.where((j)=>j['projectId']==p['id']&&_string(j['drawingId'])==(unit=='field'?'':unit)&&['saved','local'].contains(j['state'])).toList()..sort((a,b)=>_string(a['id']).compareTo(_string(b['id'])));
    if(rows.length>1500)throw StateError('Quá 1500 ảnh trong một bản vẽ');
    final ids=rows.map((j)=>_string(j['id'])).toList();if(ids.any((id)=>!_uuid.hasMatch(id)))throw StateError('ID ảnh lỗi');
    final fingerprints=await _photoFingerprints(ids);
    for(final j in rows){final id=_string(j['id']);final value=fingerprints[id];if(value==null)throw StateError('Thiếu ảnh nội bộ $id');photos.add(_photoMeta(j));assets['photo:$id']=_checkedFingerprint(value,30*1024*1024);}
    final copy=d==null?null:_map(jsonDecode(jsonEncode(d)));if(copy!=null){final pins=maps(copy['pins'])..sort((a,b)=>_string(a['id']).compareTo(_string(b['id'])));copy['pins']=pins;}
    return {'unit':unit,'drawing':copy,'photos':photos,'assets':assets};
  }
  void _validate(Map<String,dynamic> c,String unit){if(c['unit']!=unit||(unit!='field'&&!_uuid.hasMatch(unit)))throw FormatException('Sai ID bản vẽ');final d=c['drawing'];if(unit=='field'){if(d!=null)throw FormatException('Sai dữ liệu ảnh hiện trường');}else{final a=_map(d);if(a['id']!=unit||a['name'] is! String||_string(a['name']).length>400||a['pages'] is! int||(a['pages'] as int)<1||(a['pages'] as int)>10000||a['pdf'] is! bool||a['pins'] is! List)throw FormatException('Metadata bản vẽ không hợp lệ');final seen=<String>{};for(final pin in maps(a['pins'])){if(!seen.add(_string(pin['id']))||_string(pin['id']).isEmpty||_string(pin['id']).length>150||pin['page'] is! int||(pin['page'] as int)<0||(pin['page'] as int)>=(a['pages'] as int))throw FormatException('Ghim không hợp lệ');for(final k in ['x','y']){final v=pin[k];if(v is! num||!v.isFinite||v<0||v>1)throw FormatException('Tọa độ ghim không hợp lệ');}}if(seen.length!=(a['pins'] as List).length||seen.length>10000)throw FormatException('Danh sách ghim không hợp lệ');}final photos=maps(c['photos']);if(c['photos'] is! List||photos.length!=(c['photos'] as List).length||photos.length>1500)throw FormatException('Danh sách ảnh không hợp lệ');final expected=<String>{if(d!=null)'drawing'};for(final j in photos){if(!_uuid.hasMatch(_string(j['id']))||!expected.add('photo:${j['id']}'))throw FormatException('ID ảnh trùng hoặc sai');}final assets=_map(c['assets']);if(assets.length!=expected.length||!expected.every(assets.containsKey))throw FormatException('Thiếu nội dung ảnh/bản vẽ');for(final k in expected){final f=_map(assets[k]);if(!_hex.hasMatch(_string(f['sha']))||f['size'] is! int||(f['size'] as int)<1||(f['size'] as int)>(k=='drawing'?100:30)*1024*1024)throw FormatException('Thông tin file không hợp lệ');}}
  Future<Map<String,dynamic>> _revision(Map<String,dynamic> p,Map<String,dynamic> f,String unit)async{
    final name=_string(f['name']);final prefix='SCF_rev_${unit}_';
    if(!name.startsWith(prefix)||!name.endsWith('.json'))throw FormatException('Tên bản kê sai');
    final hash=name.substring(prefix.length,name.length-5);if(!_hex.hasMatch(hash))throw FormatException('SHA-256 bản kê sai');
    var r=_revisionCache.lookup(hash,f);
    if(r!=null){if(_metrics!=null)_metrics!.manifestHits++;}
    else{final bytes=await _download(p,f,max:4*1024*1024);if(_sha(bytes)!=hash)throw FormatException('SHA-256 bản sao không khớp');r=_map(jsonDecode(utf8.decode(bytes)));if(r['format']!=_format||r['parents'] is! List||(r['parents'] as List).length>100||(r['parents'] as List).any((h)=>!_hex.hasMatch(_string(h))))throw FormatException('Phiên bản đồng bộ không hợp lệ');_validate(_map(r['content']),unit);_revisionCache.put(hash,bytes.length,r);}
    final c=_map(r['content']);_validate(c,unit);
    return {'id':hash,'file':f,'parents':r['parents'],'content':c};
  }
  Future<Map<String,dynamic>> _blob(Map<String,dynamic> p,RemoteFiles remote,Map<String,dynamic> a)async{
    final matches=remote.named('SCF_blob_${a['sha']}');if(matches.isEmpty)throw StateError('Thiếu nội dung trên Drive ${a['sha']}');
    for(final f in matches){try{final key="${f['id']}|${a['sha']}|${a['size']}";if(!remote.verified.contains(key)){await _verify(p,f,a['sha'] as String,a['size'] as int);remote.verified.add(key);}return f;}catch(_){}}
    throw StateError('Không có bản nội dung xác minh được');
  }
  Future<void> _push(Map<String,dynamic> p,String sub,String unit,Map<String,dynamic> c,List<String> parents,RemoteFiles remote)async{
    _validate(c,unit);final assets=_map(c['assets']);for(final entry in assets.entries){final a=_map(entry.value);final name='SCF_blob_${a['sha']}';if(remote.named(name).isNotEmpty){await _blob(p,remote,a);continue;}final b=await _asset(entry.key,unit);if(_sha(b)!=a['sha']||b.length!=a['size'])throw StateError('Dữ liệu thay đổi trong khi đồng bộ');final file=await _upload(p,sub,name,b,'application/octet-stream');remote.add(file);remote.verified.add("${file['id']}|${a['sha']}|${a['size']}");}
    final bytes=_json({'format':_format,'parents':parents..sort(),'content':c,'audit':{'source':'flutter','publishedAt':DateTime.now().toUtc().toIso8601String()}});if(bytes.length>4*1024*1024)throw StateError('Manifest vượt 4 MB');final hash=_sha(bytes);final name='SCF_rev_${unit}_$hash.json';
    if(remote.named(name).isEmpty){remote.add(await _upload(p,sub,name,bytes,'application/json'));_revisionCache.put(hash,bytes.length,_map(jsonDecode(utf8.decode(bytes))));}else{await _revision(p,remote.named(name).first,unit);}
  }
  Future<void> _pull(Map<String,dynamic> p,String unit,Map<String,dynamic> c,RemoteFiles remote,Future<void> Function() save)async{
    _validate(c,unit);final assets=_map(c['assets']);for(final a in assets.values){await _blob(p,remote,_map(a));}
    Future<Uint8List> get(String key)async{final a=_map(assets[key]);final bytes=await _download(p,await _blob(p,remote,a),max:a['size'] as int);if(_sha(bytes)!=a['sha'])throw StateError('SHA-256 tải xuống sai');return bytes;}
    final d=c['drawing'];
    // Check existing local files before transferring anything. A same-ID mismatch must never overwrite.
    final existing={for(final j in await photoJobs(projectId:p['id'] as String))if(j['projectId']==p['id'])j['id']:j};
    final incoming=maps(c['photos']);final have=incoming.where((j)=>existing.containsKey(j['id'])).map((j)=>_string(j['id'])).toList();
    final fingerprints=await _photoFingerprints(have);
    for(final j in incoming){if(!existing.containsKey(j['id']))continue;final old=existing[j['id']]!;if(_string(old['drawingId'])!=(unit=='field'?'':unit)||!['saved','local'].contains(old['state'])||!sameContent(_photoMeta(old),_photoMeta(j)))throw StateError('Ảnh cùng ID nhưng khác dữ liệu hoặc chưa xử lý xong');final value=fingerprints[_string(j['id'])];if(value==null||!sameAsset(_checkedFingerprint(value,30*1024*1024),_map(assets['photo:${j['id']}'])))throw StateError('Ảnh cùng ID nhưng thiếu hoặc khác nội dung');if(_metrics!=null)_metrics!.localHits++;}
    if(d!=null){final a=_map(d);final mime=a['pdf']==true?'application/pdf':a['dxf']==true?'application/dxf':'image/jpeg';final local=await _drawingFingerprint(unit);Map<String,dynamic>? result;
      if(local!=null){if(!sameAsset(local,_map(assets['drawing'])))throw StateError('Bản vẽ cùng ID nhưng khác nội dung');final existingDrawing=maps(p['drawings']).where((x)=>x['id']==unit).toList();result=existingDrawing.isNotEmpty?existingDrawing.first:await filesChannel.invokeMapMethod<String,dynamic>('inspectDrawing',{'id':unit,'name':a['name'],'mime':mime});if(_metrics!=null)_metrics!.localHits++;}
      else{final b=await get('drawing');result=await filesChannel.invokeMapMethod<String,dynamic>('importBytes',{'id':unit,'name':a['name'],'mime':mime,'bytes':b});}
      if(result==null||result['pages']!=a['pages']||result['pdf']!=a['pdf']||(result['dxf']==true)!=(a['dxf']==true))throw StateError('Kiểu hoặc số trang bản vẽ không khớp');
    }
    for(final j in incoming){if(existing.containsKey(j['id']))continue;final b=await get('photo:${j['id']}');await photosChannel.invokeMethod<void>('importPhoto',{...j,'project':p['name'],'projectId':p['id'],'drawingId':unit=='field'?'':unit,'bytes':b});}
    if(d!=null){final list=p['drawings'] as List;final index=list.indexWhere((a)=>a['id']==unit);final value=_map(d);if(index<0){list.add(value);}else{final target=list[index] as Map;target.clear();target.addAll(value);}}await save();
  }
  String _baseKey(Map<String,dynamic> p,String unit)=>'scf75base_${p['id']}_${folder(_string(p['driveLink'])).id}_$unit';
  Set<String> _ancestors(String start,Map<String,Map<String,dynamic>> nodes){final seen=<String>{};final todo=<String>[start];while(todo.isNotEmpty){final id=todo.removeLast();if(!seen.add(id)||!nodes.containsKey(id))continue;todo.addAll((nodes[id]!['parents'] as List).cast<String>());}return seen;}
  Map<String,dynamic> _commonAncestor(List<String> heads,Map<String,Map<String,dynamic>> nodes){final common=_ancestors(heads.first,nodes);for(final h in heads.skip(1)){common.retainAll(_ancestors(h,nodes));}common.removeWhere((h)=>!nodes.containsKey(h));final newest=common.where((h)=>!common.any((other)=>other!=h&&_ancestors(other,nodes).contains(h))).toList();if(newest.length!=1)throw StateError('Không tìm được bản gốc chung để gộp an toàn');return _map(nodes[newest.single]!['content']);}
  Future<String> sync(Map<String,dynamic> p,Future<void> Function() save,{String? drawingId,bool Function()? shouldPause})async{
    if(busy)return 'Đang đồng bộ';if(account==null)throw StateError('Chưa kết nối Drive');
    busy=true;status='Đang đồng bộ';_connection=http.Client();_metrics=SyncMetrics();
    try{
      final sub=await _subfolder(p);final remote=RemoteFiles(await _list(p,sub));
      final jobs=await photoJobs(projectId:p['id'] as String,drawingId:drawingId);
      final units=<String>{if(drawingId==null)'field',if(drawingId!=null)drawingId,if(drawingId==null)for(final d in maps(p['drawings']))_string(d['id'])};if(drawingId==null)units.addAll(remote.units);
      final errors=<String>[];int completed=0;bool deferred=false;
      for(final unit in units){
        if(shouldPause?.call()==true){deferred=true;break;}
        try{
          if(unit!='field'&&!_uuid.hasMatch(unit))throw FormatException('ID bản vẽ sai');
          final candidates=maps(p['drawings']).where((d)=>d['id']==unit).toList();final drawing=candidates.isEmpty?null:candidates.first;
          final local=await _snapshot(p,unit,drawing,jobs);final localHash=_hash(local);final base=prefs.getString(_baseKey(p,unit));
          final nodes=<String,Map<String,dynamic>>{};for(final f in remote.revisions(unit)){final r=await _revision(p,f,unit);nodes[r['id'] as String]=r;}
          final heads=revisionHeads(nodes);
          final remoteHashes=heads.map((h)=>_hash(nodes[h]!['content'])).toSet();Map<String,dynamic>? mergedRemote;
          if(remoteHashes.length>1){final origin=_commonAncestor(heads,nodes);var merged=_map(nodes[heads.first]!['content']);for(final h in heads.skip(1)){merged=mergeSnapshots(origin,merged,_map(nodes[h]!['content']));}mergedRemote=merged;}
          final hasLocal=unit=='field'||drawing!=null;final emptyField=unit=='field'&&(local['photos'] as List).isEmpty&&base==null;Map<String,dynamic> accepted=local;
          if(heads.isEmpty){if(!hasLocal)throw StateError('Không tìm thấy bản vẽ');if(!emptyField)await _push(p,sub,unit,local,[],remote);}
          else{final incoming=mergedRemote??_map(nodes[heads.first]!['content']);final remoteHash=_hash(incoming);
            if(localHash==remoteHash){if(heads.length>1){await _push(p,sub,unit,local,heads.toList(),remote);}else{for(final a in _map(local['assets']).values){await _blob(p,remote,_map(a));}}}
            else if(!hasLocal||emptyField||localHash==base){await _pull(p,unit,incoming,remote,save);accepted=incoming;if(heads.length>1)await _push(p,sub,unit,incoming,heads.toList(),remote);}
            else if(remoteHash==base){await _push(p,sub,unit,local,heads.toList(),remote);}
            else{final origins=nodes.values.where((r)=>_hash(r['content'])==base).toList();if(origins.isEmpty)throw StateError('Máy và Drive đều thay đổi; thiếu bản gốc để gộp an toàn');final merged=mergeSnapshots(_map(origins.first['content']),local,incoming);await _push(p,sub,unit,merged,heads.toList(),remote);await _pull(p,unit,merged,remote,save);accepted=merged;}
          }
          if(!(heads.isEmpty&&emptyField))await prefs.setString(_baseKey(p,unit),_hash(accepted));completed++;
          // V7.16 pilot: preserve all ancestors while Web and Flutter write concurrently.
          if(remote.revisions(unit).length>=80)errors.add('$unit: lịch sử gần giới hạn 100 bản kê của Web; cần kiểm tra trước khi tiếp tục sửa trên Web');
        }catch(e){errors.add("${unit=='field'?'Ảnh hiện trường':unit}: $e");}
      }
      lastMetrics=_metrics!.summary;status='Đồng bộ $completed/${units.length} mục${deferred?' · Tạm nhường cho camera':''}${errors.isEmpty?'':'\n${errors.join('\n')}'}\n$lastMetrics';return status;
    }finally{lastMetrics=_metrics?.summary??'';_connection?.close();_connection=null;_metrics=null;busy=false;}
  }
  Future<List<Map<String,dynamic>>> legacyDrawings(Map<String,dynamic> p)async{final root=folder(_string(p['driveLink'])).id;final top=await _list(p,root);final files=[...top];for(final dir in top.where((f)=>f['name']=='01. Bản vẽ'&&f['mimeType']=='application/vnd.google-apps.folder')){files.addAll(await _list(p,dir['id'] as String));}return files.where((f)=>f['mimeType']=='application/pdf'||_string(f['name']).toLowerCase().endsWith('.pdf')||_string(f['name']).toLowerCase().endsWith('.dxf')).toList();}
  Future<void> importLegacyDrawing(Map<String,dynamic> p,Map<String,dynamic> f,Future<void> Function() save)async{final bytes=await _download(p,f);final hash=_sha(bytes);for(final d in maps(p['drawings'])){final a=await _drawingFingerprint(d['id'] as String);if(a!=null&&a['sha']==hash&&a['size']==bytes.length)return;}final id=_id('${folder(_string(p['driveLink'])).id}:$hash');var name=_string(f['name']);final oldName=RegExp(r'^SC_plan_[a-f0-9]{64}_(.+)\.pdf$').firstMatch(name);if(oldName!=null){try{name='${Uri.decodeComponent(oldName.group(1)!)}.pdf';}catch(_){}}final d=await filesChannel.invokeMapMethod<String,dynamic>('importBytes',{'id':id,'name':name,'mime':f['mimeType'],'bytes':bytes});if(d==null)throw StateError('Không nhập được bản vẽ');d['pins']=<dynamic>[];(p['drawings'] as List).add(d);await save();}
}
