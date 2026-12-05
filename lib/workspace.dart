import 'dart:ui' as ui;
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'drive_sync.dart';

const filesChannel = MethodChannel('sitecam/workspace');
const photosChannel = MethodChannel('sitecam/fast_photos');
String uid() => DateTime.now().microsecondsSinceEpoch.toString();
List<Map<String,dynamic>> maps(dynamic v) => v is List ? v.whereType<Map>().map((e)=>Map<String,dynamic>.from(e)).toList() : [];
Future<List<Map<String,dynamic>>> photoJobs() async => maps(await photosChannel.invokeMethod('jobs'));

class LocalWorkspace {
  LocalWorkspace(this.prefs);
  final SharedPreferences prefs;
  late final DriveSync drive=DriveSync(prefs);
  List<Map<String,dynamic>> projects=[];
  void load(){try{projects=maps(jsonDecode(prefs.getString('workspace74')??'[]'));}catch(_){projects=[];}}
  Future<void> save() async { if(!await prefs.setString('workspace74',jsonEncode(projects))) throw StateError('Không lưu được dữ liệu'); }
  Future<Map<String,dynamic>> add(String name) async {final p=<String,dynamic>{'id':uid(),'name':name,'drawings':<dynamic>[]};projects.add(p);await save();return p;}
}

class PhotoQueue extends StatefulWidget {
  const PhotoQueue({super.key,this.pinId,this.projectId});
  final String? pinId,projectId;
  @override State<PhotoQueue> createState()=>_PhotoQueueState();
}
class _PhotoQueueState extends State<PhotoQueue>{
  late Future<List<Map<String,dynamic>>> jobs;
  @override void initState(){super.initState();refresh();}
  void refresh(){jobs=photoJobs();}
  Future<void> view(Map<String,dynamic> job) async {try{final bytes=await photosChannel.invokeMethod<Uint8List>('read',{'id':job['id']});if(!mounted||bytes==null)return;await Navigator.push(context,MaterialPageRoute(builder:(_)=>Scaffold(appBar:AppBar(title:Text('#${job['count']} · ${job['time']}')),body:Center(child:InteractiveViewer(maxScale:8,child:Image.memory(bytes))))));}catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('$e')));}}
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('Ảnh & hàng đợi'),actions:[IconButton(onPressed:()=>setState(refresh),icon:const Icon(Icons.refresh))]),body:FutureBuilder(future:jobs,builder:(context,s){if(s.hasError)return Center(child:Text('${s.error}'));if(!s.hasData)return const Center(child:CircularProgressIndicator());final list=s.data!.where((j)=>(widget.pinId==null||j['pinId']==widget.pinId)&&(widget.projectId==null||j['projectId']==widget.projectId)).toList();return list.isEmpty?const Center(child:Text('Chưa có ảnh')):ListView.builder(itemCount:list.length,itemBuilder:(context,i){final j=list[i];return ListTile(leading:Icon(j['state']=='saved'?Icons.check_circle_outline:j['state']=='error'?Icons.error_outline:Icons.photo_outlined),title:Text('#${j['count']} · ${j['project']??''}'),subtitle:Text('${j['time']} · ${j['kind']??''}\n${switch(j['state']){'saved'=>'Đã lưu thư viện','local'=>'Đã lưu nội bộ','error'=>'Lỗi: ${j['error']} ',_=>'Đang xử lý'}}'),isThreeLine:true,onTap:()=>view(j),trailing:j['state']=='error'?IconButton(tooltip:'Thử lại',onPressed:()async{try{await photosChannel.invokeMethod('retry',{'id':j['id']});if(mounted)setState(refresh);}catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('$e')));}},icon:const Icon(Icons.refresh)):null);});}));
}

class WorkspaceScreen extends StatefulWidget {
  const WorkspaceScreen({super.key,required this.store,this.currentId});
  final LocalWorkspace store;final String? currentId;
  @override State<WorkspaceScreen> createState()=>_WorkspaceScreenState();
}
class _WorkspaceScreenState extends State<WorkspaceScreen>{
  Map<String,dynamic>? selected;
  bool importing=false;
  @override void initState(){super.initState();for(final p in widget.store.projects){if(p['id']==widget.currentId)selected=p;}selected??=widget.store.projects.isEmpty?null:widget.store.projects.first;}
  void msg(Object e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('$e')));}
  Future<String?> prompt(String title,String value)async{final c=TextEditingController(text:value);final answer=await showDialog<String>(context:context,builder:(ctx)=>AlertDialog(title:Text(title),content:TextField(controller:c,autofocus:true,maxLength:100),actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Hủy')),TextButton(onPressed:()=>Navigator.pop(ctx,c.text.trim()),child:const Text('Lưu'))]));c.dispose();return answer;}
  Future<void> add()async{final name=await prompt('Tên công trình','');if(name==null||name.isEmpty)return;try{final p=await widget.store.add(name);if(mounted)setState(()=>selected=p);}catch(e){msg(e);}}
  Future<void> rename()async{final p=selected;if(p==null)return;final name=await prompt('Đổi tên công trình',p['name'].toString());if(name==null||name.isEmpty)return;try{p['name']=name;await widget.store.save();if(mounted)setState((){});}catch(e){msg(e);}}
  Future<void> importDrawing()async{final p=selected;if(p==null||importing)return;setState(()=>importing=true);try{final d=await filesChannel.invokeMapMethod<String,dynamic>('pick');if(d!=null){d['pins']=<dynamic>[];(p['drawings'] as List).add(d);await widget.store.save();if(mounted)setState((){});}}catch(e){msg(e);}finally{if(mounted)setState(()=>importing=false);}}
  Future<void> drawing(Map<String,dynamic> d)async{final p=selected!;final result=await Navigator.push<Map<String,dynamic>>(context,MaterialPageRoute(builder:(_)=>DrawingScreen(store:widget.store,project:p,drawing:d)));if(!mounted)return;if(result!=null){Navigator.pop(context,result);}else{setState((){});}}
  Future<void> export([String mode='report'])async{final p=selected;if(p==null||importing)return;setState(()=>importing=true);try{await exportReport(p,mode,context);}catch(e){msg(e);}finally{if(mounted)setState(()=>importing=false);}}
  Future<void> cloud()async{final p=selected;if(p==null||importing)return;await Navigator.push<void>(context,MaterialPageRoute(builder:(_)=>DrivePanel(store:widget.store,project:p)));if(mounted)setState((){});}
  Future<void> syncAll()async{final p=selected;if(p==null||importing)return;if(widget.store.drive.account==null||p['driveLink']==null){await cloud();return;}setState(()=>importing=true);try{final text=await widget.store.drive.sync(p,widget.store.save);if(mounted)await showSyncResult(context,text);}catch(e){msg(e);}finally{if(mounted)setState(()=>importing=false);}}
  @override Widget build(BuildContext context){
    final p=selected;return PopScope(canPop:!importing,child:Scaffold(appBar:AppBar(title:const Text('Công trình'),actions:[
      IconButton(tooltip:'Thêm công trình',onPressed:importing?null:add,icon:const Icon(Icons.add)),
      IconButton(tooltip:'Kết nối Google Drive',onPressed:p==null||importing?null:cloud,icon:Icon(widget.store.drive.account==null?Icons.cloud_off_outlined:Icons.cloud_done_outlined)),
      IconButton(tooltip:'Đồng bộ toàn công trình',onPressed:p==null||importing?null:syncAll,icon:const Icon(Icons.sync)),
      PopupMenuButton<String>(enabled:p!=null&&!importing,tooltip:'Báo cáo và công cụ',onSelected:(v){if(v=='rename'){rename();}else{export(v);}},itemBuilder:(_)=>const [PopupMenuItem(value:'rename',child:Text('Đổi tên công trình')),PopupMenuItem(value:'report',child:Text('Xuất PDF báo cáo')),PopupMenuItem(value:'reportImages',child:Text('Xuất ảnh báo cáo')),PopupMenuItem(value:'print',child:Text('In báo cáo Wi-Fi'))])
    ]),body:Column(children:[
      Padding(padding:const EdgeInsets.all(12),child:DropdownButtonFormField<String>(value:p?['id'] as String?,isExpanded:true,decoration:const InputDecoration(labelText:'Công trình',border:OutlineInputBorder()),items:widget.store.projects.map((x)=>DropdownMenuItem<String>(value:x['id'] as String,child:Text('${x['name']}',overflow:TextOverflow.ellipsis))).toList(),onChanged:importing?null:(v)=>setState(()=>selected=widget.store.projects.firstWhere((x)=>x['id']==v)))),
      if(p==null)const Expanded(child:Center(child:Text('Bấm + để tạo công trình')))else ...[
      Row(mainAxisAlignment:MainAxisAlignment.spaceEvenly,children:[TextButton.icon(onPressed:importing?null:()=>Navigator.pop(context,{'projectId':p['id'],'project':p['name'],'drawingId':'','pinId':'','location':'','kind':'Ảnh hiện trường'}),icon:const Icon(Icons.camera_alt_outlined),label:const Text('Chụp ảnh')),TextButton.icon(onPressed:importing?null:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>PhotoQueue(projectId:p['id'] as String))),icon:const Icon(Icons.photo_library_outlined),label:const Text('Ảnh'))]),
      Row(mainAxisAlignment:MainAxisAlignment.spaceEvenly,children:[IconButton(tooltip:'Xuất PDF',onPressed:importing?null:()=>export(),icon:const Icon(Icons.picture_as_pdf_outlined)),IconButton(tooltip:'Xuất ảnh báo cáo',onPressed:importing?null:()=>export('reportImages'),icon:const Icon(Icons.image_outlined)),IconButton(tooltip:'In Wi-Fi',onPressed:importing?null:()=>export('print'),icon:const Icon(Icons.print_outlined)),IconButton(tooltip:'Nhập bản vẽ Drive',onPressed:importing?null:cloud,icon:const Icon(Icons.cloud_download_outlined))]),
      if(importing)const LinearProgressIndicator(),Expanded(child:ListView(children:[for(final d in (p['drawings'] as List).cast<Map>())ListTile(leading:const Icon(Icons.map_outlined),title:Text('${d['name']}'),subtitle:Text('${d['pages']} trang · ${(d['pins'] as List).length} ghim'),onTap:importing?null:()=>drawing(d.cast<String,dynamic>()))])),Padding(padding:const EdgeInsets.all(12),child:FilledButton.icon(onPressed:importing?null:importDrawing,icon:const Icon(Icons.upload_file),label:const Text('Nhập PDF / DXF / ảnh bản vẽ')))],
      Padding(padding:const EdgeInsets.all(8),child:Text(widget.store.drive.account==null?'Dữ liệu nội bộ · chưa kết nối Google':widget.store.drive.status,maxLines:2,overflow:TextOverflow.ellipsis,style:const TextStyle(fontSize:12,color:Colors.grey)))
    ])));
  }

}

class DrawingScreen extends StatefulWidget{
 const DrawingScreen({super.key,required this.store,required this.project,required this.drawing});
 final LocalWorkspace store;final Map<String,dynamic> project,drawing;
 @override State<DrawingScreen> createState()=>_DrawingScreenState();
}
class _DrawingScreenState extends State<DrawingScreen>{
 int page=0;String team='';bool adding=false;bool working=false;late Future<({Uint8List bytes,int width,int height})> rendered;final transform=TransformationController();
 List get pins=>widget.drawing['pins'] as List;
 @override void initState(){super.initState();render();}
 @override void dispose(){transform.dispose();super.dispose();}
 void render(){rendered=loadFrame();}
 Future<({Uint8List bytes,int width,int height})> loadFrame()async{final bytes=await filesChannel.invokeMethod<Uint8List>('render',{'id':widget.drawing['id'],'pdf':widget.drawing['pdf'],'dxf':widget.drawing['dxf']==true,'page':page});if(bytes==null)throw StateError('Không tải được trang');final codec=await ui.instantiateImageCodec(bytes);try{final frame=await codec.getNextFrame();try{return (bytes:bytes,width:frame.image.width,height:frame.image.height);}finally{frame.image.dispose();}}finally{codec.dispose();}}
 void change(int n){setState((){page=n;transform.value=Matrix4.identity();render();});}
 Future<void> edit(Map<String,dynamic> pin,{bool fresh=false})async{if(working)return;final note=TextEditingController(text:'${pin['note']??''}'),crew=TextEditingController(text:'${pin['team']??''}');bool resolved=pin['resolved']==true;final action=await showDialog<String>(context:context,builder:(ctx)=>StatefulBuilder(builder:(ctx,update)=>AlertDialog(title:Text(fresh?'Ghim mới':'Ghim vị trí'),content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[TextField(controller:note,maxLines:3,maxLength:500,decoration:const InputDecoration(labelText:'Ghi chú lỗi')),TextField(controller:crew,maxLength:80,decoration:const InputDecoration(labelText:'Tổ đội')),SwitchListTile(title:const Text('Đã cải thiện'),value:resolved,onChanged:(v)=>update(()=>resolved=v))])),actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Hủy')),if(!fresh)TextButton(onPressed:()=>Navigator.pop(ctx,'view'),child:const Text('Xem ảnh')),TextButton(onPressed:()=>Navigator.pop(ctx,'capture'),child:const Text('Chụp lỗi')),TextButton(onPressed:()=>Navigator.pop(ctx,'fix'),child:const Text('Ảnh cải thiện')),TextButton(onPressed:()=>Navigator.pop(ctx,'save'),child:const Text('Lưu'))])));if(!mounted){note.dispose();crew.dispose();return;}if(action!=null&&action!='view'){pin['note']=note.text;pin['team']=crew.text;pin['resolved']=resolved;if(fresh)pins.add(pin);try{await widget.store.save();}catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('$e')));note.dispose();crew.dispose();return;}}note.dispose();crew.dispose();if(!mounted)return;if(action=='view'){await Navigator.push(context,MaterialPageRoute(builder:(_)=>PhotoQueue(pinId:pin['id'] as String)));}else if(action=='capture'||action=='fix'){Navigator.pop(context,{'projectId':widget.project['id'],'project':widget.project['name'],'drawingId':widget.drawing['id'],'pinId':pin['id'],'location':'${widget.drawing['name']} · Trang ${page+1} · ${pin['note']}','kind':action=='fix'?'Ảnh cải thiện':'Ảnh lỗi'});}else{setState(()=>adding=false);}}
 Future<void> addAt(Offset point,Size size)async{if(working)return;if(size.width<=0||size.height<=0)return;await edit({'id':uid(),'page':page,'x':(point.dx/size.width).clamp(0.0,1.0),'y':(point.dy/size.height).clamp(0.0,1.0),'note':'','team':'','resolved':false},fresh:true);}
 Future<void> syncDrawing()async{if(working)return;final drive=widget.store.drive;if(drive.account==null||widget.project['driveLink']==null){await Navigator.push<void>(context,MaterialPageRoute(builder:(_)=>DrivePanel(store:widget.store,project:widget.project)));if(mounted)setState((){});return;}setState(()=>working=true);try{final result=await drive.sync(widget.project,widget.store.save,drawingId:widget.drawing['id'] as String);if(mounted)await showSyncResult(context,result);}catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('$e')));}finally{if(mounted)setState(()=>working=false);}}
 Future<void> drawingReport(String mode)async{if(working)return;setState(()=>working=true);try{await exportReport(widget.project,mode,context,drawingId:widget.drawing['id'] as String,team:team);}catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('$e')));}finally{if(mounted)setState(()=>working=false);}}
 @override Widget build(BuildContext context){
  final total=(widget.drawing['pages'] as num).toInt();
  final teams=pins.map((p)=>'${p['team']??''}').where((v)=>v.isNotEmpty).toSet();
  return PopScope(canPop:!working,child:Scaffold(appBar:AppBar(title:Text('${widget.drawing['name']}',overflow:TextOverflow.ellipsis),actions:[IconButton(tooltip:'Đồng bộ bản vẽ hiện tại',onPressed:working?null:syncDrawing,icon:const Icon(Icons.sync)),IconButton(tooltip:'Thêm ghim',onPressed:working?null:()=>setState(()=>adding=!adding),icon:Icon(adding?Icons.add_location:Icons.add_location_alt_outlined,color:adding?Colors.red:null)),PopupMenuButton<String>(enabled:!working,onSelected:drawingReport,itemBuilder:(_)=>const [PopupMenuItem(value:'report',child:Text('Xuất PDF bản vẽ')),PopupMenuItem(value:'reportImages',child:Text('Xuất ảnh báo cáo')),PopupMenuItem(value:'print',child:Text('In Wi-Fi'))])]),body:Column(children:[if(working)const LinearProgressIndicator(),
   Row(children:[IconButton(onPressed:page>0?()=>change(page-1):null,icon:const Icon(Icons.chevron_left)),Text('${page+1}/$total'),IconButton(onPressed:page+1<total?()=>change(page+1):null,icon:const Icon(Icons.chevron_right)),Expanded(child:DropdownButton<String>(isExpanded:true,value:teams.contains(team)?team:'',items:[const DropdownMenuItem(value:'',child:Text('Tất cả tổ đội')),for(final t in teams)DropdownMenuItem(value:t,child:Text(t,overflow:TextOverflow.ellipsis))],onChanged:(v)=>setState(()=>team=v??'')))]),
   if(widget.drawing['dxf']==true)const Padding(padding:EdgeInsets.symmetric(horizontal:8),child:Text('DXF ASCII: xem cơ bản, có thể thiếu block, hatch hoặc spline. Kiểm tra với bản PDF gốc.',style:TextStyle(fontSize:11,color:Colors.brown))),
   if(adding)const Text('Chạm vị trí cần ghim; dùng hai ngón tay để zoom.'),
   Expanded(child:FutureBuilder<({Uint8List bytes,int width,int height})>(future:rendered,builder:(context,s){
    if(s.hasError)return Center(child:Text('${s.error}'));
    if(s.connectionState!=ConnectionState.done||s.data==null)return const Center(child:CircularProgressIndicator());
    final im=s.data!;
    return LayoutBuilder(builder:(context,box){
     final scale=box.maxWidth/im.width<box.maxHeight/im.height?box.maxWidth/im.width:box.maxHeight/im.height;
     final size=Size(im.width*scale,im.height*scale);
     return Center(child:InteractiveViewer(transformationController:transform,minScale:1,maxScale:8,child:SizedBox(width:size.width,height:size.height,child:GestureDetector(
      behavior:HitTestBehavior.opaque,onTapUp:adding?(d)=>addAt(d.localPosition,size):null,onLongPressStart:(d)=>addAt(d.localPosition,size),
      child:Stack(clipBehavior:Clip.hardEdge,children:[Positioned.fill(child:Image.memory(im.bytes,fit:BoxFit.fill)),
       for(final raw in pins.where((p)=>p['page']==page&&(team.isEmpty||p['team']==team)))Positioned(left:(raw['x'] as num).toDouble()*size.width-14,top:(raw['y'] as num).toDouble()*size.height-14,child:GestureDetector(onTap:()=>edit((raw as Map).cast<String,dynamic>()),child:Icon(Icons.location_on,size:28,color:raw['resolved']==true?Colors.green:Colors.red)))
      ])))));
    });
   }))
  ])));
 }
}

Future<void> showSyncResult(BuildContext context,String result)async{if(!context.mounted)return;await showDialog<void>(context:context,builder:(ctx)=>AlertDialog(title:const Text('Kết quả đồng bộ'),content:SingleChildScrollView(child:SelectableText(result)),actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Đóng'))]));}

Future<void> exportReport(Map<String,dynamic> project,String mode,BuildContext context,{String? drawingId,String team=''})async{
  final jobs=(await photoJobs()).where((j)=>j['projectId']==project['id']&&j['path']!=null&&['saved','local'].contains(j['state'])).toList();
  final items=<Map<String,dynamic>>[];
  for(final d in maps(project['drawings']).where((d)=>drawingId==null||d['id']==drawingId)){
    for(final pin in maps(d['pins']).where((p)=>team.isEmpty||p['team']==team)){
      final pics=jobs.where((j)=>j['pinId']==pin['id']&&j['drawingId']==d['id']).toList()..sort((a,b)=>((a['createdMs'] as num?)??0).compareTo((b['createdMs'] as num?)??0));
      final before=pics.where((j)=>j['kind']!='Ảnh cải thiện').toList(),after=pics.where((j)=>j['kind']=='Ảnh cải thiện').toList();
      final base=<String,dynamic>{'drawing':'${d['name']} · Trang ${(pin['page'] as num).toInt()+1}','drawingId':d['id'],'pdf':d['pdf'],'dxf':d['dxf']==true,'page':pin['page'],'x':pin['x'],'y':pin['y'],'note':pin['note'],'status':pin['resolved']==true?'Đã cải thiện':'Chưa xử lý','team':pin['team']};
      final count=before.length>after.length?before.length:after.length;
      for(var i=0;i<(count==0?1:count);i++){items.add({...base,if(i<before.length)'before':before[i]['id'],if(i<before.length)'beforeTime':before[i]['time'],if(i<after.length)'after':after[i]['id'],if(i<after.length)'afterTime':after[i]['time']});}
    }
  }
  if(drawingId==null){for(final j in jobs.where((j)=>(j['pinId']??'')=='')){items.add({'job':j['id'],'time':j['time'],'kind':j['kind'],'note':j['location']});}}
  if(items.isEmpty)throw StateError('Chưa có ảnh hoặc ghi chú');if(items.length>200)throw StateError('Báo cáo vượt 200 mục; hãy lọc theo bản vẽ hoặc tổ đội');
  final args={'project':project['name'],'items':items};if(mode=='print'){await filesChannel.invokeMethod<void>('print',args);}else{final path=await filesChannel.invokeMethod<String>(mode,args);if(context.mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Đã xuất $path')));}
}

class DrivePanel extends StatefulWidget{
  const DrivePanel({super.key,required this.store,required this.project});
  final LocalWorkspace store;final Map<String,dynamic> project;
  @override State<DrivePanel> createState()=>_DrivePanelState();
}
class _DrivePanelState extends State<DrivePanel>{
  late final TextEditingController link,client;bool working=false;String result='';
  DriveSync get drive=>widget.store.drive;
  @override void initState(){super.initState();link=TextEditingController(text:'${widget.project['driveLink']??''}');client=TextEditingController(text:drive.client);}
  @override void dispose(){link.dispose();client.dispose();super.dispose();}
  Future<void> perform(Future<void> Function() action)async{if(working||drive.busy)return;setState(()=>working=true);try{await action();}catch(e){if(mounted)setState(()=>result='$e');}finally{if(mounted)setState(()=>working=false);}}
  Future<void> saveLink()async{final value=link.text.trim();final target=DriveSync.folder(value);final previous=widget.project['driveLink'];if(previous!=null&&DriveSync.folder('$previous').id!=target.id){throw StateError('Công trình đã gắn thư mục khác. Tạo công trình mới để tránh đồng bộ nhầm.');}for(final p in widget.store.projects){if(p['id']!=widget.project['id']&&p['driveLink']!=null&&DriveSync.folder('${p['driveLink']}').id==target.id)throw StateError('Thư mục đã được gắn với công trình khác trên máy');}widget.project['driveLink']=value;await widget.store.save();result='Đã lưu liên kết công trình';}
  Future<void> imports()async{await saveLink();final found=await drive.legacyDrawings(widget.project);if(!mounted)return;if(found.isEmpty){result='Không tìm thấy PDF/DXF trong thư mục hoặc 01. Bản vẽ';return;}final selected=<String>{};final ok=await showDialog<bool>(context:context,builder:(ctx)=>StatefulBuilder(builder:(ctx,update)=>AlertDialog(title:const Text('Nhập bản vẽ từ Drive (chỉ đọc)'),content:SizedBox(width:400,child:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[TextButton(onPressed:()=>update(()=>selected.addAll(found.map((f)=>f['id'] as String))),child:const Text('Chọn tất cả')),for(final f in found)CheckboxListTile(value:selected.contains(f['id']),title:Text('${f['name']}'),onChanged:(v)=>update(()=>v==true?selected.add(f['id'] as String):selected.remove(f['id'])))]))),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Hủy')),TextButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Nhập'))])));if(ok!=true)return;int done=0;final errors=<String>[];for(final f in found.where((f)=>selected.contains(f['id']))){try{await drive.importLegacyDrawing(widget.project,f,widget.store.save);done++;}catch(e){errors.add('${f['name']}: $e');}}result='Đã xử lý $done/${selected.length} bản vẽ (bỏ qua nội dung đã có).\n${errors.join('\n')}';}
  @override Widget build(BuildContext context)=>PopScope(canPop:!working,child:Scaffold(appBar:AppBar(title:const Text('Google Drive')),body:ListView(padding:const EdgeInsets.all(16),children:[
    Text('${widget.project['name']}',style:Theme.of(context).textTheme.titleLarge),const SizedBox(height:12),Text(drive.account==null?'Chưa đăng nhập Google':drive.account!.email),
    ExpansionTile(title:const Text('Cấu hình OAuth (lần đầu)'),children:[TextField(controller:client,enabled:!working,decoration:const InputDecoration(labelText:'Web OAuth client ID')),const Text('Cần đăng ký Android OAuth client với package và SHA-1 APK đang cài. Xem hướng dẫn trong ZIP.')]),
    FilledButton.icon(onPressed:working?null:()=>perform(()async{if(drive.account==null){await drive.configure(client.text.trim());await drive.login();}else{await drive.logout();}result=drive.status;}),icon:Icon(drive.account==null?Icons.login:Icons.logout),label:Text(drive.account==null?'Đăng nhập Google':'Ngắt kết nối')),
    const SizedBox(height:12),TextField(controller:link,enabled:!working,decoration:const InputDecoration(labelText:'Link thư mục công trình trên Drive',border:OutlineInputBorder())),TextButton.icon(onPressed:working?null:()=>perform(saveLink),icon:const Icon(Icons.link),label:const Text('Lưu liên kết')),
    const Text('Flutter tạo thư mục SITECAM_FLUTTER_V75 riêng. Không sửa các gói Sitecam Web. Hai thiết bị Flutter cần dùng cùng thư mục dự án.'),
    SwitchListTile(contentPadding:EdgeInsets.zero,title:const Text('Tự đồng bộ khi đang mở app'),subtitle:const Text('Khi ở màn hình camera; không chạy khi app bị đóng.'),value:drive.auto,onChanged:working?null:(v)=>perform(()async{await widget.store.prefs.setBool('drive75auto',v);})),
    FilledButton.tonalIcon(onPressed:working||drive.account==null?null:()=>perform(()async{await saveLink();result=await drive.sync(widget.project,widget.store.save);}),icon:const Icon(Icons.sync),label:const Text('Đồng bộ toàn công trình')),
    OutlinedButton.icon(onPressed:working||drive.account==null?null:()=>perform(imports),icon:const Icon(Icons.cloud_download_outlined),label:const Text('Nhập PDF/DXF từ Drive cũ')),
    if(working)const LinearProgressIndicator(),const SizedBox(height:12),SelectableText(result.isEmpty?drive.status:result),const SizedBox(height:12),const Text('Nếu có bản gốc chung, app gộp các ghim khác nhau và ảnh không trùng. Nếu cùng sửa một ghim hoặc không có bản gốc, app báo xung đột và giữ nguyên dữ liệu hai bên. Không dùng thư mục thử nghiệm làm bản lưu duy nhất.')
  ])));
}
