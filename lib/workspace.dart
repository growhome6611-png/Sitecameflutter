import 'ui_language.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show MatrixUtils;
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'drive_sync.dart';
import 'pdf_detail.dart';
import 'report_filter.dart';
import 'quality_dashboard.dart';
import 'issue_category.dart';

const filesChannel = MethodChannel('sitecam/workspace');
const photosChannel = MethodChannel('sitecam/fast_photos');
String uid() => DateTime.now().microsecondsSinceEpoch.toString();
List<Map<String,dynamic>> maps(dynamic v) => v is List ? v.whereType<Map>().map((e)=>Map<String,dynamic>.from(e)).toList() : [];
Future<List<Map<String,dynamic>>> photoJobs({String? projectId,String? drawingId,String? pinId}) async => maps(await photosChannel.invokeMethod('jobs',{'projectId':projectId,'drawingId':drawingId,'pinId':pinId}));

class LocalWorkspace {
  LocalWorkspace(this.prefs);
  final SharedPreferences prefs;
  late final DriveSync drive=DriveSync(prefs);
  List<Map<String,dynamic>> projects=[];
  String? loadError;
  void load(){
    try{
      final decoded=jsonDecode(prefs.getString('workspace74')??'[]');
      if(decoded is! List||decoded.any((v)=>v is! Map||v['id'] is! String||v['drawings'] is! List))throw const FormatException('Invalid workspace');
      projects=maps(decoded);loadError=null;
    }catch(_){loadError='Dữ liệu công trình không đọc được. Đã khóa chỉnh sửa và đồng bộ để tránh ghi đè. Không xóa dữ liệu ứng dụng; cần kiểm tra bản sao Drive. / Workspace unreadable; editing and sync blocked.';}
  }
  Future<void> save() async {
    if(loadError!=null)throw StateError(loadError!);
    if(!await prefs.setString('workspace74',jsonEncode(projects))) throw StateError('Không lưu được dữ liệu');
  }
  Future<Map<String,dynamic>> add(String name) async {final p=<String,dynamic>{'id':uid(),'name':name,'drawings':<dynamic>[]};projects.add(p);await save();return p;}
}

class PhotoQueue extends StatefulWidget {
  const PhotoQueue({super.key,this.pinId,this.projectId,this.drawingId});
  final String? pinId,projectId,drawingId;
  @override State<PhotoQueue> createState()=>_PhotoQueueState();
}
class _PhotoQueueState extends State<PhotoQueue>{
  late Future<List<Map<String,dynamic>>> jobs;
  @override void initState(){super.initState();refresh();}
  void refresh(){jobs=photoJobs(projectId:widget.projectId,drawingId:widget.drawingId,pinId:widget.pinId);}
  Future<void> view(Map<String,dynamic> job) async {
    if(!mounted)return;
    await Navigator.push(context,MaterialPageRoute(builder:(_)=>_FullPhoto(job:job)));
  }
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const UiText('Ảnh & hàng đợi'),actions:[IconButton(onPressed:()=>setState(refresh),icon:const Icon(Icons.refresh))]),body:FutureBuilder(future:jobs,builder:(context,s){if(s.hasError)return Center(child:Text('${s.error}'));if(!s.hasData)return const Center(child:CircularProgressIndicator());final list=s.data!.where((j)=>(widget.pinId==null||j['pinId']==widget.pinId)&&(widget.projectId==null||j['projectId']==widget.projectId)).toList();return list.isEmpty?const Center(child:UiText('Chưa có ảnh')):ListView.builder(itemCount:list.length,itemBuilder:(context,i){final j=list[i];return ListTile(leading: SizedBox(width:56,height:56,child:_QueueThumb(key:ValueKey('${j['id']}:${j['state']}'),job:j)),title:Text('#${j['stampNumber']??j['count']} · ${j['project']??''}'),subtitle:Text('${j['time']} · ${tr('${j['kind']??''}')}\n${switch(j['state']){'saved'=>tr('Đã lưu thư viện'),'local'=>tr('Đã lưu nội bộ'),'error'=>'${tr('Lỗi')}: ${j['error']} ',_=>tr('Đang xử lý')}}'),isThreeLine:true,onTap:()=>view(j),trailing:j['state']=='error'?IconButton(tooltip:tr('Thử lại'),onPressed:()async{try{await photosChannel.invokeMethod('retry',{'id':j['id']});if(mounted)setState(refresh);}catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('$e')));}},icon:const Icon(Icons.refresh)):null);});}));
}

class _FullPhoto extends StatefulWidget {
  const _FullPhoto({required this.job});
  final Map<String,dynamic> job;
  @override State<_FullPhoto> createState()=>_FullPhotoState();
}
class _FullPhotoState extends State<_FullPhoto> {
  late final Future<Uint8List?> image;
  late final Future<Uint8List?> thumb;
  @override void initState(){super.initState();
    thumb=photosChannel.invokeMethod<Uint8List>('thumbnail',{'id':widget.job['id']}).catchError((Object _) => null);
    image=photosChannel.invokeMethod<Uint8List>('read',{'id':widget.job['id']});
  }
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:Text('#${widget.job['stampNumber']??widget.job['count']} · ${widget.job['time']}')),body:Center(child:FutureBuilder<Uint8List?>(future:image,builder:(_,s){if(s.hasError)return Text('${tr('Không mở được ảnh')}: ${s.error}');if(s.connectionState!=ConnectionState.done)return FutureBuilder<Uint8List?>(future:thumb,builder:(_,t)=>t.data==null?const CircularProgressIndicator():Stack(alignment:Alignment.center,children:[Image.memory(t.data!,fit:BoxFit.contain),const Positioned(bottom:8,child:Card(child:Padding(padding:EdgeInsets.all(6),child:UiText('Đang tải ảnh đầy đủ…'))))]));if(s.data==null)return const UiText('Không tìm thấy ảnh');return InteractiveViewer(maxScale:8,child:Image.memory(s.data!,fit:BoxFit.contain));})));
}

class _QueueThumb extends StatefulWidget {
  const _QueueThumb({super.key,required this.job});
  final Map<String,dynamic> job;
  @override State<_QueueThumb> createState()=>_QueueThumbState();
}
class _QueueThumbState extends State<_QueueThumb> {
  Future<Uint8List?>? image;
  @override void initState(){super.initState();if(widget.job['path']!=null)image=photosChannel.invokeMethod<Uint8List>('thumbnail',{'id':widget.job['id']});}
  @override Widget build(BuildContext context)=>FutureBuilder<Uint8List?>(future:image,builder:(_,s)=>s.data!=null?ClipRRect(borderRadius:BorderRadius.circular(5),child:Image.memory(s.data!,fit:BoxFit.contain,cacheWidth:240)):Icon(widget.job['state']=='error'?Icons.error_outline:Icons.photo_outlined));
}

const _oldBlue=Color(0xff096b8b);
const _oldPanel=Color(0xffeaf5fb);
const _oldPaper=Color(0xff233041);
Widget oldTool(IconData icon,String label,VoidCallback? action,{bool active=false,bool danger=false,bool green=false,bool folderSync=false,double size=42})=>Tooltip(message:tr(label),child:SizedBox(width:size,height:36,child:OutlinedButton(onPressed:action,style:OutlinedButton.styleFrom(padding:EdgeInsets.zero,backgroundColor:active?const Color(0xff0d8fbe):danger?const Color(0xfffff3f3):_oldPanel,foregroundColor:active?Colors.white:danger?const Color(0xffa22e32):green?const Color(0xff00965f):_oldBlue,disabledForegroundColor:Colors.grey,side:BorderSide(color:danger?const Color(0xffe7c9cc):const Color(0xffd0dfe5)),shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(8))),child:folderSync?Stack(alignment:Alignment.center,children:[Icon(icon,size:23),const Icon(Icons.sync,size:15)]):Icon(icon,size:21))));
Widget oldSelect(String? value,List<DropdownMenuItem<String>> items,ValueChanged<String?>? change,{String hint='Chọn',bool strong=false})=>Container(height:38,padding:const EdgeInsets.symmetric(horizontal:9),decoration:BoxDecoration(color:Colors.white,border:Border.all(color:const Color(0xffd0dadd)),borderRadius:BorderRadius.circular(8)),child:DropdownButtonHideUnderline(child:DropdownButton<String>(value:items.any((v)=>v.value==value)?value:null,hint:UiText(hint,overflow:TextOverflow.ellipsis),isExpanded:true,isDense:true,style:TextStyle(color:const Color(0xff24323c),fontSize:14,fontWeight:strong?FontWeight.w700:FontWeight.w500),items:items,onChanged:change)));

// The route owns its controller through the reverse transition.
class WorkspaceNameDialog extends StatefulWidget {
  const WorkspaceNameDialog({super.key,required this.title,required this.initial,this.maxLength=100});
  final String title,initial;final int maxLength;
  @override State<WorkspaceNameDialog> createState()=>_WorkspaceNameDialogState();
}
class _WorkspaceNameDialogState extends State<WorkspaceNameDialog>{
  late final TextEditingController controller;
  bool closing=false;
  @override void initState(){super.initState();controller=TextEditingController(text:widget.initial);}
  @override void dispose(){controller.dispose();super.dispose();}
  void submit(){final name=controller.text.trim();if(closing||name.isEmpty)return;closing=true;FocusScope.of(context).unfocus();Navigator.pop(context,name);}
  @override Widget build(BuildContext context)=>AlertDialog(title:UiText(widget.title),scrollable:true,content:TextField(controller:controller,autofocus:true,maxLength:widget.maxLength,textInputAction:TextInputAction.done,onSubmitted:(_)=>submit()),actions:[TextButton(onPressed:()=>Navigator.pop(context),child:const UiText('Hủy')),FilledButton(onPressed:submit,child:const UiText('Lưu'))]);
}

class WorkspaceScreen extends StatefulWidget {
  const WorkspaceScreen({super.key,required this.store,this.currentId,this.currentDrawingId,this.returnPinId,this.returnPage,this.returnTransform});
  final LocalWorkspace store;final String? currentId,currentDrawingId,returnPinId;final int? returnPage;final List<double>? returnTransform;
  @override State<WorkspaceScreen> createState()=>_WorkspaceScreenState();
}
class _WorkspaceScreenState extends State<WorkspaceScreen>{
  Map<String,dynamic>? selected;
  String? selectedDrawing;
  bool importing=false,childWorking=false,toolsOpen=false,folderOpen=false;
  List<Map<String,dynamic>> remoteDrawings=[];String? remoteDrawing;
  void clearRemote(){remoteDrawings=[];remoteDrawing=null;}
  bool get locked=>importing||childWorking||widget.store.drive.busy;
  List<Map<String,dynamic>> get drawings=> (selected?['drawings'] as List? ?? const []).cast<Map<String,dynamic>>();
  Map<String,dynamic>? get currentDrawing {for(final d in drawings){if(d['id']==selectedDrawing)return d;}return drawings.isEmpty?null:drawings.first;}
  @override void initState(){super.initState();for(final p in widget.store.projects){if(p['id']==widget.currentId)selected=p;}selected??=widget.store.projects.isEmpty?null:widget.store.projects.first;selectedDrawing=widget.currentDrawingId?.isNotEmpty==true?widget.currentDrawingId:widget.store.prefs.getString('oldDrawing76_${selected?['id']}');toolsOpen=selected==null||drawings.isEmpty||(widget.store.prefs.getBool('workspaceTools832')??true);folderOpen=widget.store.prefs.getBool('workspaceFolder832')??false;}
  void msg(Object e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('$e')));}
  Future<String?> prompt(String title,String value)=>showDialog<String>(context:context,builder:(_)=>WorkspaceNameDialog(title:title,initial:value));
  void chooseProject(Map<String,dynamic> p){setState((){clearRemote();selected=p;selectedDrawing=widget.store.prefs.getString('oldDrawing76_${p['id']}');});}
  void chooseDrawing(String? id){setState(()=>selectedDrawing=id);if(id!=null)widget.store.prefs.setString('oldDrawing76_${selected?['id']}',id);}
  Future<void> add()async{final name=await prompt('Tên công trình','');if(name==null||name.isEmpty)return;try{final p=await widget.store.add(name);if(mounted)chooseProject(p);}catch(e){msg(e);}}
  Future<void> rename()async{final p=selected;if(p==null)return;final name=await prompt('Đổi tên công trình',p['name'].toString());if(!mounted||name==null||name.isEmpty||locked)return;final previous=p['name'];try{p['name']=name;await widget.store.save();if(mounted)setState((){});}catch(e){p['name']=previous;msg(e);}}
  Future<void> renameDrawing()async{final d=currentDrawing;if(d==null)return;final name=await prompt('Đổi tên bản vẽ','${d['name']}');if(!mounted||name==null||name.isEmpty||locked)return;final previous=d['name'];try{d['name']=name;await widget.store.save();if(mounted)setState((){});}catch(e){d['name']=previous;msg(e);}}
  Future<void> removeEmpty({required bool project})async{
    final p=selected,d=currentDrawing;if(p==null||(!project&&d==null)||locked)return;
    // V75 immutable sync has no tombstones: do not delete linked or populated projects.
    if(p['driveLink']!=null){msg('Chưa hỗ trợ xóa dữ liệu đã liên kết Drive. Không xóa để bảo vệ phiên bản đồng bộ.');return;}
    if(project?drawings.isNotEmpty:(d!['pins'] as List).isNotEmpty){msg('Chỉ xóa công trình / bản vẽ trống. Dữ liệu hiện có được giữ an toàn.');return;}
    setState(()=>importing=true);
    try{final jobs=await photoJobs(projectId:p['id'] as String);if(jobs.any((j)=>j['projectId']==p['id']&&(project||j['drawingId']==d!['id']))){msg('Không xóa vì còn ảnh liên kết.');return;}if(!mounted)return;
      final ok=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(title:UiText(project?'Xóa công trình trống?':'Bỏ bản vẽ trống khỏi danh sách?'),content:const UiText('Không xóa ảnh hay tệp nguồn trên Drive.'),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const UiText('Hủy')),TextButton(onPressed:()=>Navigator.pop(ctx,true),child:const UiText('Xóa'))]));if(ok!=true)return;
      if(project){clearRemote();widget.store.projects.remove(p);selected=widget.store.projects.isEmpty?null:widget.store.projects.first;}else{(p['drawings'] as List).remove(d);}selectedDrawing=null;await widget.store.save();
    }catch(e){msg(e);}finally{if(mounted)setState(()=>importing=false);}
  }
  Future<void> importDrawing()async{if(locked)return;if(selected==null){await add();}final p=selected;if(p==null||!mounted)return;setState(()=>importing=true);try{final d=await filesChannel.invokeMapMethod<String,dynamic>('pick');if(d!=null){d['pins']=<dynamic>[];(p['drawings'] as List).add(d);await widget.store.save();if(mounted)chooseDrawing(d['id'] as String);}}catch(e){msg(e);}finally{if(mounted)setState(()=>importing=false);}}
  Future<void> export([String mode='report'])async{final p=selected;if(p==null||locked)return;setState(()=>importing=true);try{await exportReport(p,mode,context);}catch(e){msg(e);}finally{if(mounted)setState(()=>importing=false);}}
  Future<void> dashboard()async{final p=selected;if(p==null||locked)return;await Navigator.push(context,MaterialPageRoute(builder:(_)=>QualityDashboardScreen(project:p,loadJobs:()=>photoJobs(projectId:p['id'] as String),openPhotos:(ctx,did,id)=>Navigator.push(ctx,MaterialPageRoute(builder:(_)=>PhotoQueue(projectId:p['id'] as String,drawingId:did,pinId:id))))));}
  Future<void> cloud()async{final p=selected;if(p==null||locked)return;final result=await Navigator.push<Map<String,dynamic>>(context,MaterialPageRoute(builder:(_)=>DrivePanel(store:widget.store,project:p)));if(!mounted)return;if(result!=null){final list=widget.store.projects.where((x)=>x['id']==result['projectId']).toList();if(list.isNotEmpty)chooseProject(list.first);}setState((){});}
  Future<void> changeDriveLink()async{final p=selected;if(p==null||locked)return;final value=await showDialog<String>(context:context,builder:(_)=>WorkspaceNameDialog(title:'Link thư mục Drive',initial:'${p['driveLink']??''}',maxLength:500));if(value==null||value.isEmpty||!mounted||locked)return;final previous=p['driveLink'];try{DriveSync.folder(value);if(previous!=null&&DriveSync.folder('$previous').id!=DriveSync.folder(value).id){msg('Cần quản lý liên kết Drive trong màn hình Google Drive để tránh đổi nhầm dữ liệu.');return;}p['driveLink']=value;await widget.store.save();if(mounted)setState(clearRemote);}catch(e){if(previous==null)p.remove('driveLink');else p['driveLink']=previous;msg(e);}}
  Future<void> listRemote()async{final p=selected;if(p==null||locked)return;if(widget.store.drive.account==null||p['driveLink']==null){await cloud();return;}setState(()=>importing=true);try{await widget.store.drive.checkFolder(p);final found=await widget.store.drive.legacyDrawings(p);final list={for(final f in found)'${f['id']}':f}.values.toList();if(mounted)setState((){remoteDrawings=list;remoteDrawing=list.isEmpty?null:'${list.first['id']}';});if(list.isEmpty)msg('Không tìm thấy PDF / DXF');}catch(e){if(mounted)setState(clearRemote);msg(e);}finally{if(mounted)setState(()=>importing=false);}}
  Future<void> openRemote()async{final p=selected;if(p==null||locked)return;try{final f=DriveSync.folder('${p['driveLink']??''}');await filesChannel.invokeMethod<void>('openDriveFolder',{'id':f.id,'key':f.key});}catch(e){msg(e);}}
  Future<void> importRemote({bool all=false})async{final p=selected;if(p==null||locked||remoteDrawing==null)return;final list=remoteDrawings.where((f)=>all||f['id']==remoteDrawing).toList();if(list.isEmpty)return;if(all){final ok=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(title:const UiText('Nhập toàn bộ bản vẽ?'),content:Text('${list.length} PDF / DXF'),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const UiText('Hủy')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const UiText('Nhập'))]));if(ok!=true||!mounted||locked)return;}setState(()=>importing=true);final errors=<String>[];try{for(final f in list){try{await widget.store.drive.importLegacyDrawing(p,f,widget.store.save);}catch(e){errors.add('${f['name']}: $e');}}if(mounted)msg('Đã xử lý ${list.length-errors.length}/${list.length} bản vẽ${errors.isEmpty?'':" · ${errors.first}"}');}finally{if(mounted)setState(()=>importing=false);}}
  Future<void> syncAll()async{final p=selected;if(p==null||locked)return;if(widget.store.drive.account==null||p['driveLink']==null){await cloud();return;}setState(()=>importing=true);try{final text=await widget.store.drive.sync(p,widget.store.save);if(mounted)await showSyncResult(context,text);}catch(e){msg(e);}finally{if(mounted)setState(()=>importing=false);}}
  void close(){final p=selected;if(locked)return;if(p?['id']==widget.currentId){Navigator.pop(context);return;}Navigator.pop(context,{'projectId':p?['id']??'','project':p?['name']??'','drawingId':'','pinId':'','location':'','kind':'Ảnh hiện trường'});}
  @override Widget build(BuildContext context){
    final p=selected,d=currentDrawing;return PopScope(canPop:!locked,child:Scaffold(resizeToAvoidBottomInset:false,body:SafeArea(child:Column(children:[
      Padding(padding:const EdgeInsets.fromLTRB(8,5,8,5),child:Row(children:[const Expanded(child:UiText('Mặt bằng & ghim ảnh',maxLines:1,overflow:TextOverflow.ellipsis,style:TextStyle(fontWeight:FontWeight.w700,fontSize:14))),oldTool(Icons.note_add_outlined,'Nhập bản vẽ',locked?null:importDrawing),const SizedBox(width:5),oldTool(Icons.close,'Đóng',locked?null:close),const SizedBox(width:5),oldTool(toolsOpen?Icons.arrow_drop_up:Icons.arrow_drop_down,'Công cụ công trình',locked?null:(){setState(()=>toolsOpen=!toolsOpen);unawaited(widget.store.prefs.setBool('workspaceTools832',toolsOpen));})])),
      const Divider(height:1),
      if(toolsOpen)Container(color:const Color(0xfff0f7fc),padding:const EdgeInsets.fromLTRB(8,5,8,9),child:Column(children:[
        Row(children:[oldTool(Icons.folder_copy_outlined,'Công cụ Drive',locked?null:(){setState(()=>folderOpen=!folderOpen);unawaited(widget.store.prefs.setBool('workspaceFolder832',folderOpen));},active:folderOpen,size:55),const Spacer(),PopupMenuButton<String>(tooltip:tr('Công cụ công trình'),enabled:p!=null&&!locked,icon:const Icon(Icons.more_horiz,color:_oldBlue),onSelected:(v){if(v=='dashboard'){dashboard();}else if(v=='drive'){cloud();}else if(v=='print'){export('print');}},itemBuilder:(_)=>const [PopupMenuItem(value:'dashboard',child:ListTile(leading:Icon(Icons.analytics_outlined),title:UiText('Dashboard chất lượng'))),PopupMenuItem(value:'drive',child:ListTile(leading:Icon(Icons.cloud_outlined),title:UiText('Google Drive'))),PopupMenuItem(value:'print',child:ListTile(leading:Icon(Icons.print_outlined),title:UiText('In báo cáo công trình')))])]),
        if(folderOpen&&p!=null)...[
          const SizedBox(height:5),Row(children:[Expanded(child:InkWell(onTap:locked?null:changeDriveLink,child:Container(height:36,padding:const EdgeInsets.symmetric(horizontal:8),alignment:Alignment.centerLeft,decoration:BoxDecoration(color:Colors.white,border:Border.all(color:const Color(0xffd0dadd)),borderRadius:BorderRadius.circular(8)),child:Text('${p['driveLink']??tr('Link thư mục Drive')}',maxLines:1,overflow:TextOverflow.ellipsis)))),const SizedBox(width:4),oldTool(Icons.link,'Cấu hình liên kết',locked?null:changeDriveLink),const SizedBox(width:4),oldTool(Icons.create_new_folder_outlined,'Đọc thư mục Drive',locked?null:listRemote),const SizedBox(width:4),oldTool(Icons.open_in_new,'Mở thư mục',locked||p['driveLink']==null?null:openRemote)]),
          const SizedBox(height:5),Row(children:[Expanded(child:oldSelect(remoteDrawing,remoteDrawings.map((f)=>DropdownMenuItem<String>(value:'${f['id']}',child:Text('${f['name']}',overflow:TextOverflow.ellipsis))).toList(),locked||remoteDrawings.isEmpty?null:(v)=>setState(()=>remoteDrawing=v),hint:'Chưa đọc thư mục')),const SizedBox(width:4),oldTool(Icons.file_download_outlined,'Nhập bản vẽ từ Drive',locked||remoteDrawing==null?null:()=>importRemote()),const SizedBox(width:4),oldTool(Icons.folder_copy_outlined,'Nhập toàn bộ bản vẽ',locked||remoteDrawing==null?null:()=>importRemote(all:true))]),
        ],
        const SizedBox(height:6),Row(children:[Expanded(child:oldSelect(p?['id'] as String?,widget.store.projects.map((x)=>DropdownMenuItem<String>(value:x['id'] as String,child:Text('${x['name']}',overflow:TextOverflow.ellipsis))).toList(),locked?null:(v){if(v!=null)chooseProject(widget.store.projects.firstWhere((x)=>x['id']==v));},hint:'Chọn công trình',strong:true)),const SizedBox(width:5),oldTool(Icons.add,'Thêm công trình',locked?null:add),const SizedBox(width:5),oldTool(Icons.edit_outlined,'Đổi tên công trình',p==null||locked?null:rename),const SizedBox(width:5),oldTool(Icons.delete_outline,'Xóa công trình trống',p==null||locked?null:()=>removeEmpty(project:true),danger:true)]),
      ])),
      if(p!=null)Padding(padding:const EdgeInsets.fromLTRB(8,6,8,4),child:Row(children:[Expanded(child:oldSelect(d?['id'] as String?,drawings.map((x)=>DropdownMenuItem<String>(value:x['id'] as String,child:Text('${x['name']}',overflow:TextOverflow.ellipsis))).toList(),locked?null:chooseDrawing,hint:'Chưa có bản vẽ')),const SizedBox(width:5),oldTool(Icons.edit_outlined,'Đổi tên bản vẽ',d==null||locked?null:renameDrawing),const SizedBox(width:5),oldTool(Icons.delete_outline,'Bỏ bản vẽ trống',d==null||locked?null:()=>removeEmpty(project:false),danger:true)])),
      if(importing)const LinearProgressIndicator(minHeight:2),
      if(p!=null&&d!=null)Expanded(child:DrawingScreen(key:ValueKey('${p['id']}/${d['id']}'),store:widget.store,project:p,drawing:d,embedded:true,returnPinId:d['id']==widget.currentDrawingId?widget.returnPinId:null,returnPage:d['id']==widget.currentDrawingId?widget.returnPage:null,returnTransform:d['id']==widget.currentDrawingId?widget.returnTransform:null,onCapture:(result)=>Navigator.pop(context,result),onSyncAll:syncAll,onWorking:(v){if(mounted)setState(()=>childWorking=v);},parentBusy:importing))else Expanded(child:ColoredBox(color:_oldPaper,child:Center(child:TextButton.icon(onPressed:locked?null:p==null?add:importDrawing,icon:const Icon(Icons.note_add_outlined,color:Colors.white),label:Text(p==null?'Thêm công trình':'Nhập PDF / DXF / ảnh',style:const TextStyle(color:Colors.white)))))),
    ]))));
  }
}

class DrawingScreen extends StatefulWidget{
 const DrawingScreen({super.key,required this.store,required this.project,required this.drawing,this.embedded=false,this.onCapture,this.onSyncAll,this.onWorking,this.parentBusy=false,this.returnPinId,this.returnPage,this.returnTransform});
 final LocalWorkspace store;final Map<String,dynamic> project,drawing;
 final String? returnPinId;final int? returnPage;final List<double>? returnTransform;
 final bool embedded,parentBusy;final ValueChanged<Map<String,dynamic>>? onCapture;final VoidCallback? onSyncAll;final ValueChanged<bool>? onWorking;
 @override State<DrawingScreen> createState()=>_DrawingScreenState();
}
class _DrawingScreenState extends State<DrawingScreen>{
 int page=0;String team='',typeFilter='';bool adding=false;bool working=false;bool get blocked=>working||widget.parentBusy;
 void setWorking(bool v){if(!mounted)return;if(v)pinTimer?.cancel();setState((){working=v;if(v)activePin=null;});widget.onWorking?.call(v);}late Future<({Uint8List bytes,int width,int height})> rendered;final transform=TransformationController();
 List get pins=>widget.drawing['pins'] as List;
 @override void initState(){super.initState();final total=(widget.drawing['pages'] as num).toInt();page=(widget.returnPage??widget.store.prefs.getInt('oldPage76_${widget.drawing['id']}')??0).clamp(0,total-1).toInt();final matrix=widget.returnTransform;if(matrix!=null&&matrix.length==16&&matrix.every((v)=>v.isFinite))transform.value=Matrix4.fromList(matrix);render();if(widget.returnPinId!=null){unawaited(rendered.then<void>((_){if(!mounted)return;for(final p in pins){if(p['id']==widget.returnPinId&&p['page']==page){unawaited(selectPin((p as Map).cast<String,dynamic>()));break;}}},onError:(Object _,StackTrace __){}));}}
 Timer? prefetchTimer;
 bool prefetching=false;
 int pageDirection=1;
 @override void dispose(){prefetchTimer?.cancel();pinTimer?.cancel();transform.dispose();super.dispose();}
 void render(){
   prefetchTimer?.cancel();
   final current=page;
   rendered=loadFrame();
   unawaited(rendered.then<void>((_) {
     if(!mounted||page!=current)return;
     prefetchTimer=Timer(const Duration(milliseconds:450),()=>prefetch(current));
   },onError:(Object _,StackTrace __){}));
 }
 Future<void> prefetch(int current)async{
   if(!mounted||page!=current||prefetching||blocked||transform.value.entry(0,0).abs()>1.3||ModalRoute.of(context)?.isCurrent!=true||widget.drawing['pdf']!=true)return;
   final total=(widget.drawing['pages'] as num).toInt();
   var next=current+pageDirection;if(next<0||next>=total)next=current-pageDirection;
   if(next<0||next>=total)return;
   prefetching=true;
   try{await filesChannel.invokeMethod<void>('prefetchFrame',{'id':widget.drawing['id'],'pdf':true,'dxf':false,'page':next});}catch(_){}finally{prefetching=false;}
 }
 Future<({Uint8List bytes,int width,int height})> loadFrame()async{
   final frame=await filesChannel.invokeMapMethod<String,dynamic>('renderFrame',{'id':widget.drawing['id'],'pdf':widget.drawing['pdf'],'dxf':widget.drawing['dxf']==true,'page':page});
   if(frame==null||frame['bytes'] is! Uint8List)throw StateError('Không tải được trang');
   return (bytes:frame['bytes'] as Uint8List,width:frame['width'] as int,height:frame['height'] as int);
 }
 void change(int n){hidePin();pageDirection=n>=page?1:-1;setState((){page=n;transform.value=Matrix4.identity();render();});widget.store.prefs.setInt('oldPage76_${widget.drawing['id']}',n);}
 Map<String,dynamic>? activePin;
 Timer? pinTimer;
 Future<Uint8List?>? activeThumb;
 bool pinHasPhoto=false;
 void hidePin(){pinTimer?.cancel();if(mounted)setState(()=>activePin=null);}
 void armPinTimer(){pinTimer?.cancel();pinTimer=Timer(const Duration(seconds:7),hidePin);}
 Future<void> selectPin(Map<String,dynamic> pin)async{
   if(blocked)return;
   pinTimer?.cancel();setState((){activePin=pin;pinHasPhoto=false;activeThumb=null;adding=false;});
   armPinTimer();
   try{for(var attempt=0;attempt<6;attempt++){
     final list=await photoJobs(pinId:pin['id'] as String,projectId:widget.project['id'] as String,drawingId:widget.drawing['id'] as String);
     if(!mounted||activePin?['id']!=pin['id'])return;
     final saved=list.where((j)=>j['path']!=null&&['saved','local'].contains(j['state'])).toList();
     final before=saved.where((j)=>j['kind']!='Ảnh cải thiện').toList();
     final pending=list.any((j)=>['pending','staging'].contains(j['state']));
     setState((){pinHasPhoto=saved.isNotEmpty||pending;activeThumb=saved.isEmpty?null:photosChannel.invokeMethod<Uint8List>('thumbnail',{'id':(before.isNotEmpty?before.first:saved.first)['id']});});
     if(!pending||saved.isNotEmpty)break;
     await Future<void>.delayed(const Duration(milliseconds:700));
     if(!mounted||activePin?['id']!=pin['id'])return;
   }}catch(_){}
 }
 String pinCode(Map pin)=>'${pin['code']??pins.indexWhere((p)=>p['id']==pin['id'])+1}';
 Future<void> capturePin(Map<String,dynamic> pin,bool fix)async{
   if(blocked)return;pinTimer?.cancel();
   final result=<String,dynamic>{'projectId':widget.project['id'],'project':widget.project['name'],'drawingId':widget.drawing['id'],'pinId':pin['id'],'page':page,'transform':transform.value.storage.toList(),'kind':fix?'Ảnh cải thiện':'Ảnh lỗi'};
   if(widget.onCapture!=null){widget.onCapture!(result);}else{Navigator.pop(context,result);}
 }
 Future<void> viewPin(Map<String,dynamic> pin)async{pinTimer?.cancel();await Navigator.push(context,MaterialPageRoute(builder:(_)=>PhotoQueue(pinId:pin['id'] as String,projectId:widget.project['id'] as String)));if(mounted)await selectPin(pin);}
 Future<void> deletePin(Map<String,dynamic> pin)async{
   if(blocked)return;pinTimer?.cancel();
   try{if(widget.project['driveLink']!=null)throw StateError('Chưa hỗ trợ xóa ghim đã liên kết Drive.');
     if((await photoJobs(pinId:pin['id'] as String,projectId:widget.project['id'] as String)).isNotEmpty)throw StateError('Ghim có ảnh liên kết; không xóa để bảo vệ dữ liệu.');
     if(!mounted)return;final ok=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(title:const UiText('Xóa ghim?'),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const UiText('Hủy')),TextButton(onPressed:()=>Navigator.pop(ctx,true),child:const UiText('Xóa'))]));
     if(ok==true){for(var i=0;i<pins.length;i++){(pins[i] as Map).putIfAbsent('code',()=> '${i+1}');}final index=pins.indexWhere((p)=>p['id']==pin['id']);if(index<0)return;final removed=pins.removeAt(index);try{await widget.store.save();}catch(_){pins.insert(index,removed);rethrow;}hidePin();}
   }catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('$e')));}finally{if(mounted&&activePin!=null)armPinTimer();}
 }
 Future<void> edit(Map<String,dynamic> pin)async{
   if(blocked)return;pinTimer?.cancel();
   final patch=await showDialog<Map<String,dynamic>>(context:context,builder:(_)=>ClassicPinEditor(pin:pin));
   if(!mounted)return;
   if(patch!=null){final previous=Map<String,dynamic>.from(pin);pin.addAll(patch);try{await widget.store.save();}catch(e){pin..clear()..addAll(previous);if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('$e')));}}
   if(mounted)await selectPin(pin);
 }
 Future<void> addAt(Offset point,Size size)async{
   if(blocked||size.width<=0||size.height<=0)return;
   setWorking(true);
   final maxCode=pins.fold<int>(0,(n,p){final c=int.tryParse('${p['code']??pins.indexOf(p)+1}')??0;return c>n?c:n;});
   // Preserve existing visible numbering before adding/deleting a pin.
   for(var i=0;i<pins.length;i++){(pins[i] as Map).putIfAbsent('code',()=> '${i+1}');}
   final pin=<String,dynamic>{'id':uid(),'code':'${maxCode+1}','page':page,'x':(point.dx/size.width).clamp(0.0,1.0),'y':(point.dy/size.height).clamp(0.0,1.0),'note':'','team':'','contractor':'','repeats':1,'repairDays':1,'severity':'medium','quickSeverityCode':'B','issueType':'unclassified','foundAt':DateTime.now().toIso8601String(),'resolved':false};
   pins.add(pin);try{await widget.store.save();}catch(e){pins.remove(pin);if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('$e')));return;}finally{setWorking(false);}
   if(mounted)await selectPin(pin);
 }
 Widget roundAction(IconData icon,String label,VoidCallback action,{bool fix=false,bool danger=false})=>Tooltip(message:tr(label),child:Material(color:danger?const Color(0xffd52d35):const Color(0xff087db5),shape:const CircleBorder(side:BorderSide(color:Colors.white,width:2)),elevation:5,child:InkWell(customBorder:const CircleBorder(),onTap:action,child:SizedBox(width:43,height:43,child:Stack(alignment:Alignment.center,children:[Icon(icon,color:Colors.white,size:25),if(fix)const Positioned(right:0,bottom:0,child:Icon(Icons.check_circle,color:Color(0xff5ad38b),size:20))])))));
 Widget pinOverlay(Map<String,dynamic> pin,Offset anchor,Size viewport){
   final w=viewport.width,h=viewport.height;if(w<160||h<160||anchor.dx<0||anchor.dy<0||anchor.dx>w||anchor.dy>h)return const SizedBox.shrink();
   final cardW=(w-12).clamp(80.0,214.0).toDouble();
   final x=(anchor.dx-cardW/2).clamp(6.0,w-cardW-6).toDouble();
   final actionTop=(anchor.dy-63).clamp(4.0,h-48).toDouble();
   final cardTop=(anchor.dy+26<h-84?anchor.dy+26:anchor.dy-153).clamp(4.0,h-76).toDouble();
   final note='${pin['note']??''}'.trim();final contractor='${pin['contractor']??pin['team']??''}'.trim();
   return Stack(children:[
     Positioned(left:(anchor.dx-17).clamp(0.0,w-34).toDouble(),top:(anchor.dy-17).clamp(0.0,h-34).toDouble(),child:IgnorePointer(child:Container(width:34,height:34,decoration:BoxDecoration(border:Border.all(color:const Color(0xff206ca5),width:2))))),
     Positioned(left:(anchor.dx-70).clamp(4.0,w-146).toDouble(),top:actionTop,child:Row(children:[roundAction(Icons.camera_alt,'Chụp lỗi',()=>capturePin(pin,false)),const SizedBox(width:6),roundAction(Icons.camera_alt,'Chụp ảnh cải thiện',()=>capturePin(pin,true),fix:true),const SizedBox(width:6),roundAction(Icons.delete_outline,'Xóa ghim',()=>deletePin(pin),danger:true)])),
     Positioned(left:x,top:cardTop,width:cardW,child:Row(crossAxisAlignment:CrossAxisAlignment.start,children:[
       Material(color:_oldPanel,borderRadius:BorderRadius.circular(8),elevation:3,child:InkWell(onTap:pinHasPhoto?()=>viewPin(pin):()=>capturePin(pin,false),child:Container(width:60,height:64,clipBehavior:Clip.antiAlias,decoration:BoxDecoration(border:Border.all(color:Colors.white,width:2),borderRadius:BorderRadius.circular(8)),child:activeThumb==null?const Icon(Icons.camera_alt,color:_oldBlue):FutureBuilder<Uint8List?>(future:activeThumb,builder:(_,s)=>s.data==null?const Icon(Icons.photo_outlined,color:_oldBlue):Image.memory(s.data!,fit:BoxFit.contain))))),
       const SizedBox(width:5),Expanded(child:Material(color:const Color(0xe6223e56),borderRadius:BorderRadius.circular(8),elevation:3,child:InkWell(onTap:()=>edit(pin),child:Container(height:64,padding:const EdgeInsets.all(6),decoration:BoxDecoration(border:Border.all(color:Colors.white,width:2),borderRadius:BorderRadius.circular(8)),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Expanded(child:Text(note.isEmpty?tr('Chưa có ghi chú lỗi'):note,maxLines:2,overflow:TextOverflow.ellipsis,style:const TextStyle(color:Colors.white,fontSize:12))),Text([tr(issueTypeLabel(issueCategory(pin))),if(contractor.isNotEmpty)contractor].join(' · '),maxLines:1,overflow:TextOverflow.ellipsis,style:const TextStyle(color:Colors.white70,fontSize:10))])))))
     ]))
   ]);
 }
 Future<void> syncDrawing()async{if(blocked)return;hidePin();final drive=widget.store.drive;if(drive.account==null||widget.project['driveLink']==null){await Navigator.push<Map<String,dynamic>>(context,MaterialPageRoute(builder:(_)=>DrivePanel(store:widget.store,project:widget.project,allowSwitch:false)));if(mounted)setState((){});return;}setWorking(true);try{final result=await drive.sync(widget.project,widget.store.save,drawingId:widget.drawing['id'] as String);if(mounted)await showSyncResult(context,result);}catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('$e')));}finally{setWorking(false);}}
 Future<void> drawingReport(String mode)async{if(blocked)return;setWorking(true);try{await exportReport(widget.project,mode,context,drawingId:widget.drawing['id'] as String,team:team);}catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('$e')));}finally{setWorking(false);}}
 Future<void> filterTeam()async{if(blocked)return;hidePin();final teams=pins.map((p)=>'${p['team']??''}').where((v)=>v.isNotEmpty).toSet();var chosenTeam=team,chosenType=typeFilter;final result=await showModalBottomSheet<bool>(context:context,isScrollControlled:true,builder:(ctx)=>SafeArea(child:StatefulBuilder(builder:(ctx,update)=>SingleChildScrollView(padding:const EdgeInsets.all(16),child:Column(mainAxisSize:MainAxisSize.min,children:[DropdownButtonFormField<String>(initialValue:teams.contains(chosenTeam)?chosenTeam:'',isExpanded:true,decoration:InputDecoration(labelText:tr('Lọc tổ đội')),items:[DropdownMenuItem(value:'',child:UiText('Tất cả tổ đội')),for(final t in teams)DropdownMenuItem(value:t,child:Text(t,overflow:TextOverflow.ellipsis))],onChanged:(v)=>update(()=>chosenTeam=v??'')),const SizedBox(height:10),DropdownButtonFormField<String>(initialValue:chosenType,isExpanded:true,decoration:InputDecoration(labelText:tr('Phân loại lỗi')),items:[const DropdownMenuItem(value:'',child:UiText('Tất cả')),for(final t in ['safety','quality','unclassified'])DropdownMenuItem(value:t,child:UiText(issueTypeLabel(t)))],onChanged:(v)=>update(()=>chosenType=v??'')),const SizedBox(height:10),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const UiText('Lưu'))])))));if(mounted&&result==true)setState((){team=chosenTeam;typeFilter=chosenType;});}

 @override Widget build(BuildContext context){
  final total=(widget.drawing['pages'] as num).toInt();
  if(page>=total){page=total-1;render();}
  final body=Column(children:[
   Padding(padding:const EdgeInsets.fromLTRB(8,0,8,4),child:LayoutBuilder(builder:(ctx,b){final w=((b.maxWidth-30)/7).clamp(30.0,58.0).toDouble();return Row(mainAxisAlignment:MainAxisAlignment.spaceBetween,children:[oldTool(Icons.bolt,'Đặt lại khung hình (zoom)',blocked?null:()=>setState(()=>transform.value=Matrix4.identity()),active:true,size:w),oldTool(Icons.description_outlined,'Xuất PDF báo cáo',blocked?null:()=>drawingReport('report'),size:w),oldTool(Icons.image_outlined,'Xuất ảnh báo cáo',blocked?null:()=>drawingReport('reportImages'),size:w),oldTool(Icons.sync,'Đồng bộ bản vẽ hiện tại',blocked?null:syncDrawing,green:true,size:w),oldTool(Icons.folder_outlined,'Đồng bộ toàn công trình',blocked?null:widget.onSyncAll,folderSync:true,size:w),oldTool(Icons.location_on_outlined,'Thêm ghim',blocked?null:(){hidePin();setState(()=>adding=!adding);},active:adding,size:w),oldTool(Icons.filter_alt_outlined,'Lọc tổ đội',blocked?null:filterTeam,active:team.isNotEmpty||typeFilter.isNotEmpty,size:w)]);})),
   Padding(padding:const EdgeInsets.only(bottom:4),child:Row(mainAxisAlignment:MainAxisAlignment.center,children:[SizedBox(width:34,height:28,child:OutlinedButton(style:OutlinedButton.styleFrom(padding:EdgeInsets.zero,shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(3))),onPressed:!blocked&&page>0?()=>change(page-1):null,child:const Icon(Icons.chevron_left,size:19))),Padding(padding:const EdgeInsets.symmetric(horizontal:8),child:Text('${page+1} / $total',style:const TextStyle(fontSize:15))),SizedBox(width:34,height:28,child:OutlinedButton(style:OutlinedButton.styleFrom(padding:EdgeInsets.zero,shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(3))),onPressed:!blocked&&page+1<total?()=>change(page+1):null,child:const Icon(Icons.chevron_right,size:19)))])),
   if(working)const LinearProgressIndicator(minHeight:2),
   if(widget.drawing['dxf']==true)const Padding(padding:EdgeInsets.symmetric(horizontal:8),child:UiText('DXF ASCII: xem cơ bản, kiểm tra với bản PDF gốc.',style:TextStyle(fontSize:11,color:Colors.brown))),
   if(adding)const UiText('Chạm vị trí cần ghim; dùng hai ngón tay để zoom.',style:TextStyle(fontSize:11)),
   Expanded(child:ColoredBox(color:_oldPaper,child:FutureBuilder<({Uint8List bytes,int width,int height})>(future:rendered,builder:(context,s){
    if(s.hasError)return Center(child:Text('${s.error}',style:const TextStyle(color:Colors.white)));
    if(s.connectionState!=ConnectionState.done||s.data==null)return const Center(child:CircularProgressIndicator());
    final im=s.data!;
    return LayoutBuilder(builder:(context,box){
     final width=(box.maxWidth-20).clamp(1.0,double.infinity).toDouble();final size=Size(width,width*im.height/im.width);
     final viewport=Size(box.maxWidth,box.maxHeight);
     return Stack(children:[
       Positioned.fill(child:InteractiveViewer(transformationController:transform,alignment:Alignment.topLeft,constrained:false,boundaryMargin:const EdgeInsets.all(10),minScale:.7,maxScale:8,onInteractionStart:(d){if(d.pointerCount>1)hidePin();},child:Padding(padding:const EdgeInsets.all(10),child:SizedBox(width:size.width,height:size.height,child:GestureDetector(
        behavior:HitTestBehavior.opaque,onTapUp:blocked?null:(d){if(adding){unawaited(addAt(d.localPosition,size));}else{hidePin();}},onLongPressStart:blocked?null:(d)=>addAt(d.localPosition,size),
        child:Stack(clipBehavior:Clip.hardEdge,children:[Positioned.fill(child:RepaintBoundary(child:Image.memory(im.bytes,fit:BoxFit.fill))),
         if(widget.drawing['pdf']==true)Positioned.fill(child:PdfDetailLayer(key:ValueKey('${widget.drawing['id']}:$page'),channel:filesChannel,id:widget.drawing['id'] as String,page:page,transform:transform,pageSize:size,viewport:viewport,dpr:MediaQuery.devicePixelRatioOf(context),enabled:!blocked)),
         for(final raw in pins.where((p)=>p['page']==page&&(team.isEmpty||p['team']==team)&&(typeFilter.isEmpty||issueCategory(p)==typeFilter)))Positioned(left:(raw['x'] as num).toDouble()*size.width-12,top:(raw['y'] as num).toDouble()*size.height-12,child:GestureDetector(onTap:()=>selectPin((raw as Map).cast<String,dynamic>()),child:Container(width:24,height:24,alignment:Alignment.center,decoration:BoxDecoration(color:issueColor(raw),shape:BoxShape.circle,border:Border.all(color:raw['resolved']==true?const Color(0xff49d17e):Colors.white,width:raw['resolved']==true?3:1.5)),child:Text(pinCode(raw),style:const TextStyle(color:Colors.white,fontSize:12,fontWeight:FontWeight.w700)))))
        ])))))),
       if(activePin!=null&&!blocked)ValueListenableBuilder<Matrix4>(valueListenable:transform,builder:(_,matrix,child){final pin=activePin!;final point=MatrixUtils.transformPoint(matrix,Offset(10+(pin['x'] as num).toDouble()*size.width,10+(pin['y'] as num).toDouble()*size.height));return pinOverlay(pin,point,viewport);}),
     ]);
    });
   })))
  ]);
  if(widget.embedded)return body;
  return PopScope(canPop:!working,child:Scaffold(resizeToAvoidBottomInset:false,appBar:AppBar(title:const UiText('Mặt bằng & ghim ảnh')),body:body));
 }
}

class ClassicPinEditor extends StatefulWidget {
 const ClassicPinEditor({required this.pin});
 final Map<String,dynamic> pin;
 @override State<ClassicPinEditor> createState()=>_ClassicPinEditorState();
}
class _ClassicPinEditorState extends State<ClassicPinEditor>{
 final form=GlobalKey<FormState>();
 late final TextEditingController issue,contractor,repeats,days,severity;
 late bool resolved;
 late String issueType;
 @override void initState(){super.initState();final p=widget.pin;issue=TextEditingController(text:'${p['note']??''}');contractor=TextEditingController(text:'${p['contractor']??p['team']??''}');repeats=TextEditingController(text:'${p['repeats']??1}');days=TextEditingController(text:'${p['repairDays']??1}');severity=TextEditingController(text:'${p['quickSeverityCode']??({'low':'A','medium':'B','high':'C','critical':'D'}[p['severity']]??'B')}');resolved=p['resolved']==true;issueType=issueCategory(p);}
 @override void dispose(){for(final c in [issue,contractor,repeats,days,severity]){c.dispose();}super.dispose();}
 void save(){if(!form.currentState!.validate())return;final code=severity.text.trim().toUpperCase(),d=int.parse(days.text),n=int.parse(repeats.text);final found=DateTime.tryParse('${widget.pin['foundAt']??''}')??DateTime.now();final due=DateTime(found.year,found.month,found.day+d);final date=due.toIso8601String().split('T').first;Navigator.pop(context,<String,dynamic>{'issueType':issueType,'note':issue.text.trim(),'team':contractor.text.trim(),'contractor':contractor.text.trim(),'repeats':n,'repairDays':d,'severity':{'A':'low','B':'medium','C':'high','D':'critical'}[code],'quickSeverityCode':code,'foundAt':found.toIso8601String(),'deadline':date,'resolved':resolved,'resolvedAt':resolved?(widget.pin['resolved']==true?widget.pin['resolvedAt']:DateTime.now().toIso8601String()):null});}
 Widget field(String name,TextEditingController controller,String hint,{bool first=false,int? max,bool number=false,bool last=false,String? Function(String?)? validate})=>Container(color:Colors.white,padding:const EdgeInsets.symmetric(horizontal:10,vertical:2),child:Row(children:[ConstrainedBox(constraints:const BoxConstraints(maxWidth:150),child:UiText(name,style:const TextStyle(fontSize:14,fontWeight:FontWeight.w600,color:Color(0xff192b39)))),const SizedBox(width:6),Expanded(child:TextFormField(controller:controller,autofocus:first,style:const TextStyle(fontSize:14,color:Color(0xff192b39)),keyboardType:number?TextInputType.number:TextInputType.text,textCapitalization:last?TextCapitalization.characters:TextCapitalization.none,textInputAction:last?TextInputAction.done:TextInputAction.next,inputFormatters:[if(number)FilteringTextInputFormatter.digitsOnly,if(max!=null)LengthLimitingTextInputFormatter(max)],decoration:InputDecoration(hintText:tr(hint),isDense:true,border:InputBorder.none,contentPadding:const EdgeInsets.symmetric(vertical:12),errorMaxLines:2),validator:validate,onEditingComplete:(){},onFieldSubmitted:(_){if(last)save();else FocusScope.of(context).nextFocus();}))]));
 String? bounded(String? v,int max){final n=int.tryParse(v??'');return n==null||n<1||n>max?'1–$max':null;}
 @override Widget build(BuildContext context)=>Dialog(alignment:Alignment.bottomCenter,insetPadding:const EdgeInsets.symmetric(horizontal:12,vertical:10),backgroundColor:const Color(0xff1e3b52),shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(13),side:const BorderSide(color:Colors.white,width:2)),child:Padding(padding:const EdgeInsets.all(10),child:Form(key:form,child:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.stretch,children:[
  const UiText('Ghi chú cho ghim',style:TextStyle(color:Colors.white,fontSize:17,fontWeight:FontWeight.w700)),const SizedBox(height:6),
  Flexible(child:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.stretch,children:[
  Container(clipBehavior:Clip.antiAlias,decoration:BoxDecoration(color:Colors.white,border:Border.all(color:const Color(0xff68b7ef),width:2),borderRadius:BorderRadius.circular(10)),child:Column(children:[
   Padding(padding:const EdgeInsets.symmetric(horizontal:10,vertical:4),child:DropdownButtonFormField<String>(initialValue:issueType,isExpanded:true,decoration:InputDecoration(labelText:tr('Phân loại lỗi'),isDense:true),items:[for(final type in ['unclassified','safety','quality'])DropdownMenuItem(value:type,child:Row(children:[Icon(Icons.circle,color:issueTypeColor(type),size:14),const SizedBox(width:7),Expanded(child:UiText(issueTypeLabel(type),overflow:TextOverflow.ellipsis))]))],onChanged:(v){if(v!=null)setState(()=>issueType=v);})),const Divider(height:1),field('Miêu tả lỗi:',issue,'Nhập nội dung lỗi',max:500),const Divider(height:1),field('Thầu phụ:',contractor,'Tên thầu phụ',max:80),const Divider(height:1),field('Số lần lặp lại:',repeats,'1',number:true,max:2,validate:(v)=>bounded(v,30)),const Divider(height:1),field('Thời gian cải thiện:',days,'1',number:true,max:3,validate:(v)=>bounded(v,365)),const Divider(height:1),field('Mức độ lỗi:',severity,'A/B/C/D',last:true,max:1,validate:(v)=>['A','B','C','D'].contains(v?.toUpperCase())?null:'A/B/C/D'),
  ])),const SizedBox(height:8),const UiText('A = Nhẹ · B = Trung bình · C = Nặng · D = Nghiêm trọng. Nhấn Enter để chuyển mục tiếp theo. Thời gian tính theo ngày.',style:TextStyle(color:Color(0xffd1e6f2),fontSize:11)),
  Row(children:[Checkbox(value:resolved,onChanged:(v)=>setState(()=>resolved=v??false),side:const BorderSide(color:Colors.white),activeColor:const Color(0xff138bd6)),const Expanded(child:UiText('Đã cải thiện',style:TextStyle(color:Colors.white,fontSize:13)))]),
  ]))),
  Row(children:[Expanded(child:FilledButton(onPressed:()=>Navigator.pop(context),style:FilledButton.styleFrom(backgroundColor:_oldPanel,foregroundColor:_oldBlue,shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(8))),child:const UiText('Hủy'))),const SizedBox(width:8),Expanded(child:FilledButton(onPressed:save,style:FilledButton.styleFrom(backgroundColor:const Color(0xff138bd6),foregroundColor:Colors.white,shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(8))),child:const UiText('Lưu')))])
 ]))));
}

Future<void> showSyncResult(BuildContext context,String result)async{if(!context.mounted)return;await showDialog<void>(context:context,builder:(ctx)=>AlertDialog(title:const UiText('Kết quả đồng bộ'),content:SingleChildScrollView(child:SelectableText(tr(result))),actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const UiText('Đóng'))]));}

class ReportOptionsDialog extends StatefulWidget {
  const ReportOptionsDialog({super.key,required this.project,required this.mode,required this.prefs,this.drawingId,this.team='' });
  final Map<String,dynamic> project;final String mode;final SharedPreferences prefs;final String? drawingId;final String team;
  @override State<ReportOptionsDialog> createState()=>_ReportOptionsDialogState();
}
class _ReportOptionsDialogState extends State<ReportOptionsDialog>{
  final form=GlobalKey<FormState>();
  late final TextEditingController projectName,company,author;
  late String drawing,team,primary,secondary,sort,quality;
  String level='',issueStatus='';
  final reportDay=DateTime.now();
  late bool stats;bool submitting=false;String error='';
  static const languages=uiLanguages;
  List<Map<String,dynamic>> get drawings=>maps(widget.project['drawings']);
  List<Map<String,dynamic>> get pins=>drawings.where((d)=>drawing.isEmpty||d['id']==drawing).expand((d)=>maps(d['pins'])).toList();
  List<String> get teams=>pins.map((p)=>'${p['team']??''}').where((v)=>v.trim().isNotEmpty).toSet().toList()..sort();
  @override void initState(){super.initState();final p=widget.prefs;drawing=drawings.any((d)=>d['id']==widget.drawingId)?widget.drawingId!:'';team=widget.team;if(!teams.contains(team))team='';primary=p.getString('report78Primary')??'zh';secondary=p.getString('report78Secondary')??'vi';if(!languages.containsKey(primary))primary='zh';if(!languages.containsKey(secondary)||secondary==primary)secondary=primary=='vi'?'zh':'vi';sort=p.getString('report78Sort')=='contractor'?'contractor':'number';quality=widget.mode=='print'||p.getString('report78Quality')=='print'?'print':'fast';stats=p.getBool('report78Stats')??true;projectName=TextEditingController(text:'${widget.project['name']}');company=TextEditingController(text:p.getString('report78Company')??'DONG HUI');author=TextEditingController(text:p.getString('report78Author')??p.getString('supervisor76')??'');}
  @override void dispose(){projectName.dispose();company.dispose();author.dispose();super.dispose();}
  Widget label(String title,Widget child)=>Padding(padding:const EdgeInsets.only(top:12),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[UiText(title,style:const TextStyle(color:Color(0xff18334b),fontWeight:FontWeight.w600)),const SizedBox(height:5),child]));
  Widget select(String value,Map<String,String> choices,ValueChanged<String?> change)=>oldSelect(value,choices.entries.map((e)=>DropdownMenuItem(value:e.key,child:Text(e.value,overflow:TextOverflow.ellipsis))).toList(),change);
  Widget field(TextEditingController c)=>TextFormField(controller:c,maxLength:100,decoration:InputDecoration(counterText:'',isDense:true,contentPadding:const EdgeInsets.all(11),border:OutlineInputBorder(borderRadius:BorderRadius.circular(8))),validator:(v)=>v==null||v.trim().isEmpty?tr('Vui lòng nhập thông tin'):null);
  Future<void> submit()async{if(submitting||!form.currentState!.validate())return;if(primary==secondary){setState(()=>error='Hai ngôn ngữ phải khác nhau.');return;}setState((){submitting=true;error='';});final p=widget.prefs;try{await p.setString('report78Primary',primary);await p.setString('report78Secondary',secondary);await p.setString('report78Sort',sort);await p.setString('report78Quality',quality);await p.setString('report78Company',company.text.trim());await p.setString('report78Author',author.text.trim());await p.setBool('report78Stats',stats);}catch(_){/* export can continue if preferences fail */}if(mounted)Navigator.pop(context,<String,dynamic>{'drawingId':drawing,'team':team,'level':level,'issueStatus':issueStatus,'reportDay':reportDay.toIso8601String(),'primary':primary,'secondary':secondary,'sort':sort,'quality':quality,'stats':stats,'project':projectName.text.trim(),'company':company.text.trim(),'author':author.text.trim()});}
  @override Widget build(BuildContext context){final selected=pins.where((p)=>ReportFilter.matches(p,team:team,level:level,status:issueStatus,today:reportDay)).toList();final filtered=selected.length;final resolvedCount=selected.where((p)=>p['resolved']==true).length;final overdueCount=selected.where((p)=>ReportFilter.overdue(p,reportDay)).length;return Dialog(backgroundColor:Colors.white,insetPadding:const EdgeInsets.all(14),shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(18)),child:ConstrainedBox(constraints:const BoxConstraints(maxWidth:520),child:SingleChildScrollView(padding:const EdgeInsets.all(18),child:Form(key:form,child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,mainAxisSize:MainAxisSize.min,children:[
    const UiText('Xác nhận báo cáo',style:TextStyle(fontSize:23,fontWeight:FontWeight.w700,color:Color(0xff18334b))),const SizedBox(height:5),const UiText('Chọn hai ngôn ngữ và kiểm tra thông tin trước khi xuất.',style:TextStyle(color:Color(0xff536777))),
    label('Bản vẽ và các lỗi sẽ xuất',select(drawing,{'':tr('Toàn công trình'),for(final d in drawings)'${d['id']}':'${d['name']}'},(v)=>setState((){drawing=v??'';team='';}))),Text('${tr('Ghim được chọn')}: $filtered',style:const TextStyle(fontSize:12,color:Color(0xff536777))),
    label('Lọc theo tổ đội / nhà thầu',select(team,{'':tr('Tất cả tổ đội'),for(final t in teams)t:t},(v)=>setState(()=>team=v??''))),
    label('Mức độ lỗi',select(level,{'':tr('Tất cả'),'A':tr('A · Nhẹ'),'B':tr('B · Trung bình'),'C':tr('C · Nặng'),'D':tr('D · Nghiêm trọng')},(v)=>setState(()=>level=v??''))),
    label('Trạng thái',select(issueStatus,{'':tr('Tất cả'),'open':tr('Chưa cải thiện'),'resolved':tr('Đã cải thiện'),'overdue':tr('Quá hạn cải thiện')},(v)=>setState(()=>issueStatus=v??''))),
    Padding(padding:const EdgeInsets.symmetric(vertical:8),child:Text('${tr('Đã cải thiện')}: $resolvedCount · ${tr('Chưa cải thiện')}: ${filtered-resolvedCount} · ${tr('Quá hạn')}: $overdueCount',style:const TextStyle(fontSize:12,color:Color(0xff536777)))),
    CheckboxListTile(contentPadding:EdgeInsets.zero,dense:true,title:const UiText('Kèm thống kê theo nhà thầu'),value:stats,onChanged:(v)=>setState(()=>stats=v??true)),
    label('Song ngữ',Row(children:[Expanded(child:select(primary,languages,(v)=>setState(()=>primary=v!))),const SizedBox(width:8),Expanded(child:select(secondary,languages,(v)=>setState(()=>secondary=v!)))])),
    const Padding(padding:EdgeInsets.only(top:8),child:UiText('Tiêu đề và nhãn được xuất song ngữ. Nội dung ghi chú giữ nguyên; chưa hỗ trợ dịch tự động.',style:TextStyle(fontSize:12,color:Color(0xff536777)))),
    label('Tên công trình',field(projectName)),label('Tên công ty',field(company)),label('Người làm báo cáo',field(author)),
    label('Sắp xếp danh mục',select(sort,{'number':tr('Theo số thứ tự lỗi'),'contractor':tr('Theo tên nhà thầu')},(v)=>setState(()=>sort=v!))),
    label('Chất lượng báo cáo',select(quality,{'fast':tr('Nhanh · gửi điện thoại'),'print':tr('Nét hơn · in giấy')},(v)=>setState(()=>quality=v!))),
    if(error.isNotEmpty)Padding(padding:const EdgeInsets.only(top:8),child:UiText(error,style:const TextStyle(color:Colors.red))),
    const SizedBox(height:18),Row(children:[Expanded(child:OutlinedButton(onPressed:submitting?null:()=>Navigator.pop(context),style:OutlinedButton.styleFrom(backgroundColor:_oldPanel),child:const UiText('Hủy'))),const SizedBox(width:8),Expanded(child:FilledButton(onPressed:submitting?null:submit,style:FilledButton.styleFrom(backgroundColor:const Color(0xff0984d6)),child:UiText(widget.mode=='print'?'In báo cáo':widget.mode=='reportImages'?'Xuất ảnh':'Xuất PDF')))])
  ])))));}
}

Future<void> exportReport(Map<String,dynamic> project,String mode,BuildContext context,{String? drawingId,String team=''})async{
  final prefs=await SharedPreferences.getInstance();if(!context.mounted)return;
  final options=await showDialog<Map<String,dynamic>>(context:context,builder:(_)=>ReportOptionsDialog(project:project,mode:mode,prefs:prefs,drawingId:drawingId,team:team));if(options==null||!context.mounted)return;
  drawingId=(options['drawingId'] as String).isEmpty?null:options['drawingId'] as String;team=options['team'] as String;
  final level=options['level'] as String? ?? '', issueStatus=options['issueStatus'] as String? ?? '';
  final reportDay=DateTime.tryParse('${options['reportDay']}')??DateTime.now();
  final jobs=(await photoJobs(projectId:project['id'] as String)).where((j)=>j['projectId']==project['id']&&j['path']!=null&&['saved','local'].contains(j['state'])).toList();
  final items=<Map<String,dynamic>>[];
  for(final d in maps(project['drawings']).where((d)=>drawingId==null||d['id']==drawingId)){
    for(final pin in maps(d['pins']).where((p)=>ReportFilter.matches(p,team:team,level:level,status:issueStatus,today:reportDay))){
      final pics=jobs.where((j)=>j['pinId']==pin['id']&&j['drawingId']==d['id']).toList()..sort((a,b)=>((a['createdMs'] as num?)??0).compareTo((b['createdMs'] as num?)??0));
      final before=pics.where((j)=>j['kind']!='Ảnh cải thiện').toList(),after=pics.where((j)=>j['kind']=='Ảnh cải thiện').toList();
      final base=<String,dynamic>{'pinId':pin['id'],'code':'${pin['code']??maps(d['pins']).indexWhere((p)=>p['id']==pin['id'])+1}','foundAt':pin['foundAt'],'resolvedAt':pin['resolvedAt'],'resolved':pin['resolved']==true,'issueType':issueCategory(pin),'drawing':'${d['name']} · Trang ${(pin['page'] as num).toInt()+1}','drawingId':d['id'],'pdf':d['pdf'],'dxf':d['dxf']==true,'page':pin['page'],'x':pin['x'],'y':pin['y'],'note':pin['note'],'repeats':pin['repeats'],'repairDays':pin['repairDays'],'severity':ReportFilter.severity(pin),'overdue':ReportFilter.overdue(pin,reportDay),'deadline':pin['deadline'],'status':pin['resolved']==true?'Đã cải thiện':'Chưa xử lý','team':pin['team']};
      final count=before.length>after.length?before.length:after.length;
      for(var i=0;i<(count==0?1:count);i++){items.add({...base,'pairIndex':i,if(i<before.length)'before':before[i]['id'],if(i<before.length)'beforeTime':before[i]['time'],if(i<after.length)'after':after[i]['id'],if(i<after.length)'afterTime':after[i]['time']});}
    }
  }
  if(drawingId==null&&team.isEmpty&&level.isEmpty&&issueStatus.isEmpty){for(final j in jobs.where((j)=>(j['pinId']??'')=='')){items.add({'job':j['id'],'time':j['time'],'kind':j['kind'],'note':j['location']});}}
  if(items.isEmpty)throw StateError('Chưa có ảnh hoặc ghi chú');if(items.length>200)throw StateError('Báo cáo vượt 200 mục; hãy lọc theo bản vẽ hoặc tổ đội');
  items.sort((a,b){if(options['sort']=='contractor'){final c='${a['team']??''}'.toLowerCase().compareTo('${b['team']??''}'.toLowerCase());if(c!=0)return c;}final d='${a['drawing']??''}'.compareTo('${b['drawing']??''}');if(d!=0)return d;final x=int.tryParse('${a['code']??''}'),y=int.tryParse('${b['code']??''}');final code=x!=null&&y!=null?x.compareTo(y):'${a['code']??''}'.compareTo('${b['code']??''}');if(code!=0)return code;return ((a['pairIndex'] as int?)??0).compareTo((b['pairIndex'] as int?)??0);});
  final args={'project':options['project'],'items':items,'options':options};if(mode=='print'){await filesChannel.invokeMethod<void>('print',args);}else{final path=await filesChannel.invokeMethod<String>(mode,args);if(context.mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('${tr('Đã xuất')} $path')));}
}

class DrivePanel extends StatefulWidget{
  const DrivePanel({super.key,required this.store,required this.project,this.allowSwitch=true});
  final LocalWorkspace store;final Map<String,dynamic> project;final bool allowSwitch;
  @override State<DrivePanel> createState()=>_DrivePanelState();
}
class _DrivePanelState extends State<DrivePanel>{
  late final TextEditingController link,client;late Map<String,dynamic> project;bool working=false,manage=false;String result='',projectQuery='';
  final names=<String,TextEditingController>{},links=<String,TextEditingController>{};
  DriveSync get drive=>widget.store.drive;
  @override void initState(){super.initState();project=widget.project;link=TextEditingController(text:'${project['driveLink']??''}');client=TextEditingController(text:drive.client);}
  @override void dispose(){link.dispose();client.dispose();for(final c in [...names.values,...links.values]){c.dispose();}super.dispose();}
  Future<void> perform(Future<void> Function() action)async{if(working||drive.busy)return;setState(()=>working=true);try{await action();}catch(e){if(mounted)setState(()=>result='$e');}finally{if(mounted)setState(()=>working=false);}}
  void validateLink(Map<String,dynamic> p,String value){final previous=p['driveLink'];if(value.isEmpty){if(previous!=null)throw StateError('Không bỏ liên kết đã dùng; tạo công trình mới để tránh đồng bộ nhầm.');return;}final target=DriveSync.folder(value);if(previous!=null&&DriveSync.folder('$previous').id!=target.id)throw StateError('Công trình đã gắn thư mục khác. Tạo công trình mới để tránh đồng bộ nhầm.');}
  Future<void> saveLink()async{final value=link.text.trim();validateLink(project,value);if(value.isEmpty){result='Chưa nhập liên kết';return;}final target=DriveSync.folder(value);for(final p in widget.store.projects){if(p['id']!=project['id']&&p['driveLink']!=null&&DriveSync.folder('${p['driveLink']}').id==target.id)throw StateError('Thư mục đã được gắn với công trình khác trên máy');}project['driveLink']=value;await widget.store.save();result='Đã lưu liên kết công trình';}
  void switchProject(String? id){if(id==null||working||!widget.allowSwitch)return;setState((){project=widget.store.projects.firstWhere((p)=>p['id']==id);link.text='${project['driveLink']??''}';result='';});}
  void beginManage(){for(final p in widget.store.projects){final id='${p['id']}';names.putIfAbsent(id,()=>TextEditingController()).text='${p['name']}';links.putIfAbsent(id,()=>TextEditingController()).text='${p['driveLink']??''}';}setState((){manage=true;projectQuery='';});}
  Future<void> saveManagement()async{final used=<String>{};for(final p in widget.store.projects){final id='${p['id']}';final name=names[id]!.text.trim(),value=links[id]!.text.trim();if(name.isEmpty)throw StateError('Tên công trình không được để trống');validateLink(p,value);if(value.isNotEmpty&&!used.add(DriveSync.folder(value).id))throw StateError('Hai công trình không được dùng chung một thư mục đồng bộ Flutter');}for(final p in widget.store.projects){final id='${p['id']}';p['name']=names[id]!.text.trim();final value=links[id]!.text.trim();if(value.isNotEmpty)p['driveLink']=value;}await widget.store.save();link.text='${project['driveLink']??''}';manage=false;result='Đã lưu danh sách công trình';}
  Future<void> addProject()async{final name=await showDialog<String>(context:context,builder:(_)=>const WorkspaceNameDialog(title:'Thêm công trình',initial:''));if(name==null||name.isEmpty||!mounted)return;await perform(()async{final p=await widget.store.add(name);final id='${p['id']}';names[id]=TextEditingController(text:name);links[id]=TextEditingController();});}
  Future<void> finish()async{if(working)return;await perform(()async{if(manage){await saveManagement();}else{await saveLink();}if(mounted)Navigator.pop(context,{'projectId':project['id'],'project':project['name']});});}
  Future<void> checkFolder()async{await saveLink();if(project['driveLink']==null)throw StateError('Nhập link thư mục chung');result=await drive.checkFolder(project);}
  Future<void> openFolder()async{await saveLink();if(project['driveLink']==null)throw StateError('Nhập link thư mục chung');final f=DriveSync.folder('${project['driveLink']}');await filesChannel.invokeMethod<void>('openDriveFolder',{'id':f.id,'key':f.key});}
  Future<void> imports()async{await saveLink();final found=await drive.legacyDrawings(project);if(!mounted)return;if(found.isEmpty){result='Không tìm thấy PDF/DXF trong thư mục hoặc 01. Bản vẽ';return;}final selected=<String>{};final ok=await showDialog<bool>(context:context,builder:(ctx)=>StatefulBuilder(builder:(ctx,update)=>AlertDialog(title:const UiText('Nhập bản vẽ từ Drive (chỉ đọc)'),content:SizedBox(width:400,child:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[TextButton(onPressed:()=>update(()=>selected.addAll(found.map((f)=>f['id'] as String))),child:const UiText('Chọn tất cả')),for(final f in found)CheckboxListTile(value:selected.contains(f['id']),title:Text('${f['name']}'),onChanged:(v)=>update(()=>v==true?selected.add(f['id'] as String):selected.remove(f['id'])))]))),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const UiText('Hủy')),TextButton(onPressed:()=>Navigator.pop(ctx,true),child:const UiText('Nhập'))])));if(ok!=true)return;int done=0;final errors=<String>[];for(final f in found.where((f)=>selected.contains(f['id']))){try{await drive.importLegacyDrawing(project,f,widget.store.save);done++;}catch(e){errors.add('${f['name']}: $e');}}result='Đã xử lý $done/${selected.length} bản vẽ (bỏ qua nội dung đã có).\n${errors.join('\n')}';}
  Widget oldButton(String label,VoidCallback? action)=>Expanded(child:OutlinedButton(onPressed:action,style:OutlinedButton.styleFrom(backgroundColor:const Color(0xffeeeeee),foregroundColor:const Color(0xff202124),minimumSize:const Size(0,56),padding:const EdgeInsets.symmetric(horizontal:5,vertical:8),side:const BorderSide(color:Color(0xffd1d7da)),shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(9))),child:UiText(label,textAlign:TextAlign.center,style:const TextStyle(fontSize:14))));
  InputDecoration field(String hint)=>InputDecoration(hintText:tr(hint),isDense:true,contentPadding:const EdgeInsets.all(12),border:OutlineInputBorder(borderRadius:BorderRadius.circular(9),borderSide:const BorderSide(color:Color(0xffcfd8dc))),enabledBorder:OutlineInputBorder(borderRadius:BorderRadius.circular(9),borderSide:const BorderSide(color:Color(0xffcfd8dc))));
  @override Widget build(BuildContext context)=>PopScope(canPop:!working,child:Scaffold(body:SafeArea(child:Column(children:[
    Padding(padding:const EdgeInsets.fromLTRB(13,12,8,4),child:Row(children:[const Expanded(child:UiText('Google Drive · Ảnh công trình',style:TextStyle(fontSize:19,fontWeight:FontWeight.w700))),TextButton(onPressed:working?null:()=>Navigator.pop(context),style:TextButton.styleFrom(backgroundColor:_oldPanel,foregroundColor:_oldBlue),child:const UiText('Đóng'))])),
    const Divider(height:1),
    Expanded(child:ListView(padding:const EdgeInsets.all(14),children:[
      if(manage)...[
        const UiText('Công trình và thư mục Drive',style:TextStyle(fontSize:20,fontWeight:FontWeight.w700)),const SizedBox(height:8),const UiText('Tên và link lưu trên máy. Mỗi công trình cần thư mục riêng để đồng bộ an toàn.',style:TextStyle(color:Colors.grey)),
        TextField(enabled:!working,onChanged:(v)=>setState(()=>projectQuery=v.trim().toLowerCase()),decoration:field('Tìm theo tên công trình hoặc link Drive')),
        for(final p in widget.store.projects.where((p)=>projectQuery.isEmpty||names['${p['id']}']!.text.toLowerCase().contains(projectQuery)||links['${p['id']}']!.text.toLowerCase().contains(projectQuery)))...[const SizedBox(height:16),Text('${tr('Công trình')} ${widget.store.projects.indexOf(p)+1}',style:const TextStyle(fontWeight:FontWeight.w600,color:Colors.blueGrey)),const SizedBox(height:6),TextField(key:ValueKey('name-${p['id']}'),controller:names['${p['id']}'],enabled:!working,decoration:field('Tên công trình')),const SizedBox(height:7),TextField(key:ValueKey('link-${p['id']}'),controller:links['${p['id']}'],enabled:!working,decoration:field('Liên kết thư mục Drive')),const SizedBox(height:8),const Divider()],
        TextButton.icon(onPressed:working?null:addProject,icon:const Icon(Icons.add),label:const UiText('Thêm công trình')),
        TextButton(onPressed:working?null:()=>setState(()=>manage=false),child:const UiText('Quay lại mà không lưu thay đổi')),
      ]else...[
        Row(children:[const UiText('Công trình',style:TextStyle(color:_oldBlue,fontWeight:FontWeight.w700)),const SizedBox(width:10),Expanded(child:oldSelect('${project['id']}',widget.store.projects.map((p)=>DropdownMenuItem(value:'${p['id']}',child:Text('${p['name']}',overflow:TextOverflow.ellipsis))).toList(),working||!widget.allowSwitch?null:switchProject)),if(widget.allowSwitch)...[const SizedBox(width:8),TextButton(onPressed:working?null:beginManage,style:TextButton.styleFrom(backgroundColor:const Color(0xffd5eafa)),child:const UiText('Quản lý'))]]),const SizedBox(height:14),
        const UiText('Link thư mục chung',style:TextStyle(fontSize:17)),const SizedBox(height:6),TextField(controller:link,enabled:!working,decoration:field('https://drive.google.com/drive/folders/...')),
        const SizedBox(height:14),Row(children:[oldButton(drive.account==null?'Kết nối Google':'Đã kết nối',working||drive.account!=null?null:()=>perform(()async{await drive.configure(client.text.trim());await drive.login();result=drive.status;})),const SizedBox(width:7),oldButton('Kiểm tra thư mục',working||drive.account==null?null:()=>perform(checkFolder)),const SizedBox(width:7),oldButton('Mở thư mục',working?null:()=>perform(openFolder))]),
        CheckboxListTile(contentPadding:EdgeInsets.zero,controlAffinity:ListTileControlAffinity.leading,title:const UiText('Tự tải ảnh mới và đồng bộ'),value:drive.auto,onChanged:working?null:(v)=>perform(()async{await widget.store.prefs.setBool('drive75auto',v??false);})),
        Text('${tr('Tài khoản')}: ${drive.account?.email??tr('Chưa đăng nhập')}'),const SizedBox(height:8),SelectableText(tr(result.isEmpty?drive.status:result)),const SizedBox(height:8),
        ExpansionTile(tilePadding:EdgeInsets.zero,title:const UiText('Chẩn đoán kết nối / OAuth'),children:[TextField(controller:client,enabled:!working,decoration:field('Web OAuth Client ID')),const UiText('Đăng ký Android OAuth theo package và SHA-1 APK đang cài. Xem hướng dẫn trong ZIP.'),const UiText('Dữ liệu đồng bộ Flutter ở SITECAM_FLUTTER_V75; không sửa gói Sitecam Web. Chỉ tự đồng bộ khi đang ở màn hình camera.')]),
        Row(children:[oldButton('Đồng bộ ngay',working||drive.account==null?null:()=>perform(()async{await saveLink();result=await drive.sync(project,widget.store.save);})),const SizedBox(width:8),oldButton('Tạm ngắt Drive',working||drive.account==null?null:()=>perform(()async{await drive.logout();result=drive.status;}))]),
        const SizedBox(height:8),OutlinedButton.icon(onPressed:working||drive.account==null?null:()=>perform(imports),icon:const Icon(Icons.cloud_download_outlined),label:const UiText('Nhập PDF / DXF từ Drive')),
        const SizedBox(height:8),OutlinedButton.icon(onPressed:working?null:()=>perform(()async{await saveLink();final value=project['driveLink'];if(value==null)throw StateError('Nhập link thư mục chung');await Clipboard.setData(ClipboardData(text:'$value'));result='Đã sao chép link. Trên Sitecam Web V8.3, mở Google Drive → Dữ liệu Flutter, dán link và kết nối.';}),icon:const Icon(Icons.computer_outlined),label:const UiText('Sao chép link để xem trên máy tính')),
        const UiText('Web V8.3: xem lịch sử bản kê, người sửa file theo Drive và các nhánh xung đột. Đồng bộ lại để nhận cập nhật; không sửa dữ liệu Web cũ. Giữ toàn bộ lịch sử.',style:TextStyle(fontSize:12,color:Colors.blueGrey)),
        ExpansionTile(tilePadding:EdgeInsets.zero,title:const UiText('Ảnh chờ gửi / ảnh công trình'),children:[ListTile(leading:const Icon(Icons.photo_library_outlined),title:const UiText('Xem ảnh và hàng đợi'),onTap:working?null:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>PhotoQueue(projectId:project['id'] as String))))]),
      ],
      if(manage&&result.isNotEmpty)UiText(result),if(working)const LinearProgressIndicator(),
    ])),
    Padding(padding:const EdgeInsets.fromLTRB(13,7,13,9),child:SizedBox(width:double.infinity,height:48,child:FilledButton(onPressed:working?null:finish,style:FilledButton.styleFrom(backgroundColor:const Color(0xff088de6),shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(9))),child:const UiText('Hoàn tất',style:TextStyle(fontSize:17,fontWeight:FontWeight.w700))))),
  ]))));
}
