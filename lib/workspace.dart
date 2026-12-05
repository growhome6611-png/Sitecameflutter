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

const _oldBlue=Color(0xff096b8b);
const _oldPanel=Color(0xffedf5f9);
const _oldPaper=Color(0xff233041);
Widget oldTool(IconData icon,String label,VoidCallback? action,{bool active=false,bool danger=false,bool green=false,double size=42})=>Tooltip(message:label,child:SizedBox(width:size,height:40,child:OutlinedButton(onPressed:action,style:OutlinedButton.styleFrom(padding:EdgeInsets.zero,backgroundColor:active?const Color(0xff0d8fbe):danger?const Color(0xfffff3f3):_oldPanel,foregroundColor:active?Colors.white:danger?const Color(0xffa22e32):green?const Color(0xff00965f):_oldBlue,disabledForegroundColor:Colors.grey,side:BorderSide(color:danger?const Color(0xffe7c9cc):const Color(0xffd0dfe5)),shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(8))),child:Icon(icon,size:22))));
Widget oldSelect(String? value,List<DropdownMenuItem<String>> items,ValueChanged<String?>? change,{String hint='Chọn',bool strong=false})=>Container(height:40,padding:const EdgeInsets.symmetric(horizontal:9),decoration:BoxDecoration(color:Colors.white,border:Border.all(color:const Color(0xffd0dadd)),borderRadius:BorderRadius.circular(8)),child:DropdownButtonHideUnderline(child:DropdownButton<String>(value:items.any((v)=>v.value==value)?value:null,hint:Text(hint,overflow:TextOverflow.ellipsis),isExpanded:true,isDense:true,style:TextStyle(color:const Color(0xff24323c),fontSize:14,fontWeight:strong?FontWeight.w700:FontWeight.w500),items:items,onChanged:change)));

class WorkspaceScreen extends StatefulWidget {
  const WorkspaceScreen({super.key,required this.store,this.currentId,this.currentDrawingId});
  final LocalWorkspace store;final String? currentId,currentDrawingId;
  @override State<WorkspaceScreen> createState()=>_WorkspaceScreenState();
}
class _WorkspaceScreenState extends State<WorkspaceScreen>{
  Map<String,dynamic>? selected;
  String? selectedDrawing;
  bool importing=false,childWorking=false,toolsOpen=false,folderOpen=false;
  bool get locked=>importing||childWorking||widget.store.drive.busy;
  List<Map<String,dynamic>> get drawings=> (selected?['drawings'] as List? ?? const []).cast<Map<String,dynamic>>();
  Map<String,dynamic>? get currentDrawing {for(final d in drawings){if(d['id']==selectedDrawing)return d;}return drawings.isEmpty?null:drawings.first;}
  @override void initState(){super.initState();for(final p in widget.store.projects){if(p['id']==widget.currentId)selected=p;}selected??=widget.store.projects.isEmpty?null:widget.store.projects.first;selectedDrawing=widget.currentDrawingId?.isNotEmpty==true?widget.currentDrawingId:widget.store.prefs.getString('oldDrawing76_${selected?['id']}');toolsOpen=selected==null||drawings.isEmpty;}
  void msg(Object e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('$e')));}
  Future<String?> prompt(String title,String value)async{final c=TextEditingController(text:value);final answer=await showDialog<String>(context:context,builder:(ctx)=>AlertDialog(title:Text(title),content:TextField(controller:c,autofocus:true,maxLength:100),actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Hủy')),TextButton(onPressed:()=>Navigator.pop(ctx,c.text.trim()),child:const Text('Lưu'))]));c.dispose();return answer;}
  void chooseProject(Map<String,dynamic> p){setState((){selected=p;selectedDrawing=widget.store.prefs.getString('oldDrawing76_${p['id']}');});}
  void chooseDrawing(String? id){setState(()=>selectedDrawing=id);if(id!=null)widget.store.prefs.setString('oldDrawing76_${selected?['id']}',id);}
  Future<void> add()async{final name=await prompt('Tên công trình','');if(name==null||name.isEmpty)return;try{final p=await widget.store.add(name);if(mounted)chooseProject(p);}catch(e){msg(e);}}
  Future<void> rename()async{final p=selected;if(p==null)return;final name=await prompt('Đổi tên công trình',p['name'].toString());if(name==null||name.isEmpty)return;try{p['name']=name;await widget.store.save();if(mounted)setState((){});}catch(e){msg(e);}}
  Future<void> renameDrawing()async{final d=currentDrawing;if(d==null)return;final name=await prompt('Đổi tên bản vẽ','${d['name']}');if(name==null||name.isEmpty)return;try{d['name']=name;await widget.store.save();if(mounted)setState((){});}catch(e){msg(e);}}
  Future<void> removeEmpty({required bool project})async{
    final p=selected,d=currentDrawing;if(p==null||(!project&&d==null)||locked)return;
    // V75 immutable sync has no tombstones: do not delete linked or populated projects.
    if(p['driveLink']!=null){msg('Chưa hỗ trợ xóa dữ liệu đã liên kết Drive. Không xóa để bảo vệ phiên bản đồng bộ.');return;}
    if(project?drawings.isNotEmpty:(d!['pins'] as List).isNotEmpty){msg('Chỉ xóa công trình / bản vẽ trống. Dữ liệu hiện có được giữ an toàn.');return;}
    setState(()=>importing=true);
    try{final jobs=await photoJobs();if(jobs.any((j)=>j['projectId']==p['id']&&(project||j['drawingId']==d!['id']))){msg('Không xóa vì còn ảnh liên kết.');return;}if(!mounted)return;
      final ok=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(title:Text(project?'Xóa công trình trống?':'Bỏ bản vẽ trống khỏi danh sách?'),content:const Text('Không xóa ảnh hay tệp nguồn trên Drive.'),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Hủy')),TextButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Xóa'))]));if(ok!=true)return;
      if(project){widget.store.projects.remove(p);selected=widget.store.projects.isEmpty?null:widget.store.projects.first;}else{(p['drawings'] as List).remove(d);}selectedDrawing=null;await widget.store.save();
    }catch(e){msg(e);}finally{if(mounted)setState(()=>importing=false);}
  }
  Future<void> importDrawing()async{if(locked)return;if(selected==null){await add();}final p=selected;if(p==null||!mounted)return;setState(()=>importing=true);try{final d=await filesChannel.invokeMapMethod<String,dynamic>('pick');if(d!=null){d['pins']=<dynamic>[];(p['drawings'] as List).add(d);await widget.store.save();if(mounted)chooseDrawing(d['id'] as String);}}catch(e){msg(e);}finally{if(mounted)setState(()=>importing=false);}}
  Future<void> export([String mode='report'])async{final p=selected;if(p==null||locked)return;setState(()=>importing=true);try{await exportReport(p,mode,context);}catch(e){msg(e);}finally{if(mounted)setState(()=>importing=false);}}
  Future<void> cloud()async{final p=selected;if(p==null||locked)return;final result=await Navigator.push<Map<String,dynamic>>(context,MaterialPageRoute(builder:(_)=>DrivePanel(store:widget.store,project:p)));if(!mounted)return;if(result!=null){final list=widget.store.projects.where((x)=>x['id']==result['projectId']).toList();if(list.isNotEmpty)chooseProject(list.first);}setState((){});}
  Future<void> syncAll()async{final p=selected;if(p==null||locked)return;if(widget.store.drive.account==null||p['driveLink']==null){await cloud();return;}setState(()=>importing=true);try{final text=await widget.store.drive.sync(p,widget.store.save);if(mounted)await showSyncResult(context,text);}catch(e){msg(e);}finally{if(mounted)setState(()=>importing=false);}}
  void close(){final p=selected;if(locked)return;if(p?['id']==widget.currentId){Navigator.pop(context);return;}Navigator.pop(context,{'projectId':p?['id']??'','project':p?['name']??'','drawingId':'','pinId':'','location':'','kind':'Ảnh hiện trường'});}
  @override Widget build(BuildContext context){
    final p=selected,d=currentDrawing;return PopScope(canPop:!locked,child:Scaffold(body:SafeArea(child:Column(children:[
      Padding(padding:const EdgeInsets.fromLTRB(8,5,8,5),child:Row(children:[const Expanded(child:Text('Mặt bằng & ghim ảnh',maxLines:1,overflow:TextOverflow.ellipsis,style:TextStyle(fontWeight:FontWeight.w700,fontSize:16))),oldTool(Icons.note_add_outlined,'Nhập bản vẽ',locked?null:importDrawing),const SizedBox(width:5),oldTool(Icons.close,'Đóng',locked?null:close),const SizedBox(width:5),oldTool(toolsOpen?Icons.arrow_drop_up:Icons.menu,'Công cụ công trình',locked?null:()=>setState(()=>toolsOpen=!toolsOpen))])),
      const Divider(height:1),
      if(toolsOpen)Container(color:const Color(0xfff0f7fc),padding:const EdgeInsets.fromLTRB(8,5,8,9),child:Column(children:[
        Row(children:[oldTool(Icons.folder_outlined,'Công cụ Drive',locked?null:()=>setState(()=>folderOpen=!folderOpen),active:folderOpen,size:55),const Spacer(),oldTool(Icons.cloud_outlined,'Google Drive',p==null||locked?null:cloud),const SizedBox(width:5),oldTool(Icons.print_outlined,'In báo cáo công trình',p==null||locked?null:()=>export('print'))]),
        if(folderOpen&&p!=null)Padding(padding:const EdgeInsets.only(top:5),child:Row(children:[Expanded(child:InkWell(onTap:locked?null:cloud,child:Container(height:40,padding:const EdgeInsets.symmetric(horizontal:8),alignment:Alignment.centerLeft,decoration:BoxDecoration(color:Colors.white,border:Border.all(color:const Color(0xffd0dadd)),borderRadius:BorderRadius.circular(8)),child:Text('${p['driveLink']??'Link thư mục Drive'}',maxLines:1,overflow:TextOverflow.ellipsis)))),const SizedBox(width:5),oldTool(Icons.link,'Cấu hình liên kết',locked?null:cloud),const SizedBox(width:5),oldTool(Icons.folder_open_outlined,'Nhập từ Drive',locked?null:cloud)])),
        const SizedBox(height:6),Row(children:[Expanded(child:oldSelect(p?['id'] as String?,widget.store.projects.map((x)=>DropdownMenuItem<String>(value:x['id'] as String,child:Text('${x['name']}',overflow:TextOverflow.ellipsis))).toList(),locked?null:(v){if(v!=null)chooseProject(widget.store.projects.firstWhere((x)=>x['id']==v));},hint:'Chọn công trình',strong:true)),const SizedBox(width:5),oldTool(Icons.add,'Thêm công trình',locked?null:add),const SizedBox(width:5),oldTool(Icons.edit_outlined,'Đổi tên công trình',p==null||locked?null:rename),const SizedBox(width:5),oldTool(Icons.delete_outline,'Xóa công trình trống',p==null||locked?null:()=>removeEmpty(project:true),danger:true)]),
      ])),
      if(p!=null)Padding(padding:const EdgeInsets.fromLTRB(8,6,8,4),child:Row(children:[Expanded(child:oldSelect(d?['id'] as String?,drawings.map((x)=>DropdownMenuItem<String>(value:x['id'] as String,child:Text('${x['name']}',overflow:TextOverflow.ellipsis))).toList(),locked?null:chooseDrawing,hint:'Chưa có bản vẽ')),const SizedBox(width:5),oldTool(Icons.edit_outlined,'Đổi tên bản vẽ',d==null||locked?null:renameDrawing),const SizedBox(width:5),oldTool(Icons.delete_outline,'Bỏ bản vẽ trống',d==null||locked?null:()=>removeEmpty(project:false),danger:true)])),
      if(importing)const LinearProgressIndicator(minHeight:2),
      if(p!=null&&d!=null)Expanded(child:DrawingScreen(key:ValueKey('${p['id']}/${d['id']}'),store:widget.store,project:p,drawing:d,embedded:true,onCapture:(result)=>Navigator.pop(context,result),onSyncAll:syncAll,onWorking:(v){if(mounted)setState(()=>childWorking=v);},parentBusy:importing))else Expanded(child:ColoredBox(color:_oldPaper,child:Center(child:TextButton.icon(onPressed:locked?null:p==null?add:importDrawing,icon:const Icon(Icons.note_add_outlined,color:Colors.white),label:Text(p==null?'Thêm công trình':'Nhập PDF / DXF / ảnh',style:const TextStyle(color:Colors.white)))))),
    ]))));
  }
}

class DrawingScreen extends StatefulWidget{
 const DrawingScreen({super.key,required this.store,required this.project,required this.drawing,this.embedded=false,this.onCapture,this.onSyncAll,this.onWorking,this.parentBusy=false});
 final LocalWorkspace store;final Map<String,dynamic> project,drawing;
 final bool embedded,parentBusy;final ValueChanged<Map<String,dynamic>>? onCapture;final VoidCallback? onSyncAll;final ValueChanged<bool>? onWorking;
 @override State<DrawingScreen> createState()=>_DrawingScreenState();
}
class _DrawingScreenState extends State<DrawingScreen>{
 int page=0;String team='';bool adding=false;bool working=false;bool get blocked=>working||widget.parentBusy;
 void setWorking(bool v){if(!mounted)return;setState(()=>working=v);widget.onWorking?.call(v);}late Future<({Uint8List bytes,int width,int height})> rendered;final transform=TransformationController();
 List get pins=>widget.drawing['pins'] as List;
 @override void initState(){super.initState();final total=(widget.drawing['pages'] as num).toInt();page=(widget.store.prefs.getInt('oldPage76_${widget.drawing['id']}')??0).clamp(0,total-1).toInt();render();}
 @override void dispose(){transform.dispose();super.dispose();}
 void render(){rendered=loadFrame();}
 Future<({Uint8List bytes,int width,int height})> loadFrame()async{final bytes=await filesChannel.invokeMethod<Uint8List>('render',{'id':widget.drawing['id'],'pdf':widget.drawing['pdf'],'dxf':widget.drawing['dxf']==true,'page':page});if(bytes==null)throw StateError('Không tải được trang');final codec=await ui.instantiateImageCodec(bytes);try{final frame=await codec.getNextFrame();try{return (bytes:bytes,width:frame.image.width,height:frame.image.height);}finally{frame.image.dispose();}}finally{codec.dispose();}}
 void change(int n){setState((){page=n;transform.value=Matrix4.identity();render();});widget.store.prefs.setInt('oldPage76_${widget.drawing['id']}',n);}
 Future<void> edit(Map<String,dynamic> pin,{bool fresh=false})async{if(blocked)return;final note=TextEditingController(text:'${pin['note']??''}'),crew=TextEditingController(text:'${pin['team']??''}');bool resolved=pin['resolved']==true;final action=await showDialog<String>(context:context,builder:(ctx)=>StatefulBuilder(builder:(ctx,update)=>AlertDialog(title:Text(fresh?'Ghim mới':'Ghim vị trí'),content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[TextField(controller:note,maxLines:3,maxLength:500,decoration:const InputDecoration(labelText:'Ghi chú lỗi')),TextField(controller:crew,maxLength:80,decoration:const InputDecoration(labelText:'Tổ đội')),SwitchListTile(title:const Text('Đã cải thiện'),value:resolved,onChanged:(v)=>update(()=>resolved=v))])),actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Hủy')),if(!fresh)TextButton(onPressed:()=>Navigator.pop(ctx,'view'),child:const Text('Xem ảnh')),TextButton(onPressed:()=>Navigator.pop(ctx,'capture'),child:const Text('Chụp lỗi')),TextButton(onPressed:()=>Navigator.pop(ctx,'fix'),child:const Text('Ảnh cải thiện')),TextButton(onPressed:()=>Navigator.pop(ctx,'save'),child:const Text('Lưu'))])));if(!mounted){note.dispose();crew.dispose();return;}if(action!=null&&action!='view'){pin['note']=note.text;pin['team']=crew.text;pin['resolved']=resolved;if(fresh)pins.add(pin);try{await widget.store.save();}catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('$e')));note.dispose();crew.dispose();return;}}note.dispose();crew.dispose();if(!mounted)return;if(action=='view'){await Navigator.push(context,MaterialPageRoute(builder:(_)=>PhotoQueue(pinId:pin['id'] as String)));}else if(action=='capture'||action=='fix'){final result=<String,dynamic>{'projectId':widget.project['id'],'project':widget.project['name'],'drawingId':widget.drawing['id'],'pinId':pin['id'],'location':'${widget.drawing['name']} · Trang ${page+1} · ${pin['note']}','kind':action=='fix'?'Ảnh cải thiện':'Ảnh lỗi'};if(widget.onCapture!=null){widget.onCapture!(result);}else{Navigator.pop(context,result);}}else{setState(()=>adding=false);}}
 Future<void> addAt(Offset point,Size size)async{if(blocked)return;if(size.width<=0||size.height<=0)return;await edit({'id':uid(),'page':page,'x':(point.dx/size.width).clamp(0.0,1.0),'y':(point.dy/size.height).clamp(0.0,1.0),'note':'','team':'','resolved':false},fresh:true);}
 Future<void> syncDrawing()async{if(blocked)return;final drive=widget.store.drive;if(drive.account==null||widget.project['driveLink']==null){await Navigator.push<Map<String,dynamic>>(context,MaterialPageRoute(builder:(_)=>DrivePanel(store:widget.store,project:widget.project,allowSwitch:false)));if(mounted)setState((){});return;}setWorking(true);try{final result=await drive.sync(widget.project,widget.store.save,drawingId:widget.drawing['id'] as String);if(mounted)await showSyncResult(context,result);}catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('$e')));}finally{setWorking(false);}}
 Future<void> drawingReport(String mode)async{if(blocked)return;setWorking(true);try{await exportReport(widget.project,mode,context,drawingId:widget.drawing['id'] as String,team:team);}catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('$e')));}finally{setWorking(false);}}
 Future<void> filterTeam()async{if(blocked)return;final teams=pins.map((p)=>'${p['team']??''}').where((v)=>v.isNotEmpty).toSet();final result=await showModalBottomSheet<String>(context:context,builder:(ctx)=>SafeArea(child:ListView(shrinkWrap:true,children:[ListTile(title:const Text('Tất cả tổ đội'),onTap:()=>Navigator.pop(ctx,'')),for(final t in teams)ListTile(title:Text(t),trailing:team==t?const Icon(Icons.check):null,onTap:()=>Navigator.pop(ctx,t))])));if(mounted&&result!=null)setState(()=>team=result);}
 @override Widget build(BuildContext context){
  final total=(widget.drawing['pages'] as num).toInt();
  if(page>=total){page=total-1;render();}
  final body=Column(children:[
   Padding(padding:const EdgeInsets.fromLTRB(8,0,8,4),child:LayoutBuilder(builder:(ctx,b){final w=((b.maxWidth-30)/7).clamp(30.0,58.0).toDouble();return Row(mainAxisAlignment:MainAxisAlignment.spaceBetween,children:[oldTool(Icons.bolt,'Đặt lại khung hình (zoom)',blocked?null:()=>setState(()=>transform.value=Matrix4.identity()),active:true,size:w),oldTool(Icons.description_outlined,'Xuất PDF báo cáo',blocked?null:()=>drawingReport('report'),size:w),oldTool(Icons.image_outlined,'Xuất ảnh báo cáo',blocked?null:()=>drawingReport('reportImages'),size:w),oldTool(Icons.sync,'Đồng bộ bản vẽ hiện tại',blocked?null:syncDrawing,green:true,size:w),oldTool(Icons.sync_alt,'Đồng bộ toàn công trình',blocked?null:widget.onSyncAll,size:w),oldTool(Icons.location_on_outlined,'Thêm ghim',blocked?null:()=>setState(()=>adding=!adding),active:adding,size:w),oldTool(Icons.filter_alt_outlined,'Lọc tổ đội',blocked?null:filterTeam,active:team.isNotEmpty,size:w)]);})),
   Row(mainAxisAlignment:MainAxisAlignment.center,children:[IconButton(visualDensity:VisualDensity.compact,tooltip:'Trang trước',onPressed:!blocked&&page>0?()=>change(page-1):null,icon:const Icon(Icons.chevron_left)),Text('${page+1} / $total',style:const TextStyle(fontSize:16)),IconButton(visualDensity:VisualDensity.compact,tooltip:'Trang sau',onPressed:!blocked&&page+1<total?()=>change(page+1):null,icon:const Icon(Icons.chevron_right)),IconButton(visualDensity:VisualDensity.compact,tooltip:'In báo cáo Wi-Fi',onPressed:blocked?null:()=>drawingReport('print'),icon:const Icon(Icons.print_outlined,size:19))]),
   if(working)const LinearProgressIndicator(minHeight:2),
   if(widget.drawing['dxf']==true)const Padding(padding:EdgeInsets.symmetric(horizontal:8),child:Text('DXF ASCII: xem cơ bản, kiểm tra với bản PDF gốc.',style:TextStyle(fontSize:11,color:Colors.brown))),
   if(adding)const Text('Chạm vị trí cần ghim; dùng hai ngón tay để zoom.',style:TextStyle(fontSize:11)),
   Expanded(child:ColoredBox(color:_oldPaper,child:FutureBuilder<({Uint8List bytes,int width,int height})>(future:rendered,builder:(context,s){
    if(s.hasError)return Center(child:Text('${s.error}',style:const TextStyle(color:Colors.white)));
    if(s.connectionState!=ConnectionState.done||s.data==null)return const Center(child:CircularProgressIndicator());
    final im=s.data!;
    return LayoutBuilder(builder:(context,box){
     final width=(box.maxWidth-20).clamp(1.0,double.infinity).toDouble();final size=Size(width,width*im.height/im.width);
     return InteractiveViewer(transformationController:transform,alignment:Alignment.topLeft,constrained:false,boundaryMargin:const EdgeInsets.all(10),minScale:.7,maxScale:8,child:Padding(padding:const EdgeInsets.all(10),child:SizedBox(width:size.width,height:size.height,child:GestureDetector(
      behavior:HitTestBehavior.opaque,onTapUp:adding&&!blocked?(d)=>addAt(d.localPosition,size):null,onLongPressStart:blocked?null:(d)=>addAt(d.localPosition,size),
      child:Stack(clipBehavior:Clip.hardEdge,children:[Positioned.fill(child:Image.memory(im.bytes,fit:BoxFit.fill)),
       for(final raw in pins.where((p)=>p['page']==page&&(team.isEmpty||p['team']==team)))Positioned(left:(raw['x'] as num).toDouble()*size.width-12,top:(raw['y'] as num).toDouble()*size.height-12,child:GestureDetector(onTap:()=>edit((raw as Map).cast<String,dynamic>()),child:Container(width:24,height:24,alignment:Alignment.center,decoration:BoxDecoration(color:raw['resolved']==true?const Color(0xff139e54):const Color(0xffd9262b),shape:BoxShape.circle,border:Border.all(color:Colors.white,width:1.5)),child:Text('${pins.indexOf(raw)+1}',style:const TextStyle(color:Colors.white,fontSize:12,fontWeight:FontWeight.w700)))))
      ])))));
    });
   })))
  ]);
  if(widget.embedded)return body;
  return PopScope(canPop:!working,child:Scaffold(appBar:AppBar(title:const Text('Mặt bằng & ghim ảnh')),body:body));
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
  const DrivePanel({super.key,required this.store,required this.project,this.allowSwitch=true});
  final LocalWorkspace store;final Map<String,dynamic> project;final bool allowSwitch;
  @override State<DrivePanel> createState()=>_DrivePanelState();
}
class _DrivePanelState extends State<DrivePanel>{
  late final TextEditingController link,client;late Map<String,dynamic> project;bool working=false,manage=false;String result='';
  final names=<String,TextEditingController>{},links=<String,TextEditingController>{};
  DriveSync get drive=>widget.store.drive;
  @override void initState(){super.initState();project=widget.project;link=TextEditingController(text:'${project['driveLink']??''}');client=TextEditingController(text:drive.client);}
  @override void dispose(){link.dispose();client.dispose();for(final c in [...names.values,...links.values]){c.dispose();}super.dispose();}
  Future<void> perform(Future<void> Function() action)async{if(working||drive.busy)return;setState(()=>working=true);try{await action();}catch(e){if(mounted)setState(()=>result='$e');}finally{if(mounted)setState(()=>working=false);}}
  void validateLink(Map<String,dynamic> p,String value){final previous=p['driveLink'];if(value.isEmpty){if(previous!=null)throw StateError('Không bỏ liên kết đã dùng; tạo công trình mới để tránh đồng bộ nhầm.');return;}final target=DriveSync.folder(value);if(previous!=null&&DriveSync.folder('$previous').id!=target.id)throw StateError('Công trình đã gắn thư mục khác. Tạo công trình mới để tránh đồng bộ nhầm.');}
  Future<void> saveLink()async{final value=link.text.trim();validateLink(project,value);if(value.isEmpty){result='Chưa nhập liên kết';return;}final target=DriveSync.folder(value);for(final p in widget.store.projects){if(p['id']!=project['id']&&p['driveLink']!=null&&DriveSync.folder('${p['driveLink']}').id==target.id)throw StateError('Thư mục đã được gắn với công trình khác trên máy');}project['driveLink']=value;await widget.store.save();result='Đã lưu liên kết công trình';}
  void switchProject(String? id){if(id==null||working||!widget.allowSwitch)return;setState((){project=widget.store.projects.firstWhere((p)=>p['id']==id);link.text='${project['driveLink']??''}';result='';});}
  void beginManage(){for(final p in widget.store.projects){final id='${p['id']}';names.putIfAbsent(id,()=>TextEditingController()).text='${p['name']}';links.putIfAbsent(id,()=>TextEditingController()).text='${p['driveLink']??''}';}setState(()=>manage=true);}
  Future<void> saveManagement()async{final used=<String>{};for(final p in widget.store.projects){final id='${p['id']}';final name=names[id]!.text.trim(),value=links[id]!.text.trim();if(name.isEmpty)throw StateError('Tên công trình không được để trống');validateLink(p,value);if(value.isNotEmpty&&!used.add(DriveSync.folder(value).id))throw StateError('Hai công trình không được dùng chung một thư mục đồng bộ Flutter');}for(final p in widget.store.projects){final id='${p['id']}';p['name']=names[id]!.text.trim();final value=links[id]!.text.trim();if(value.isNotEmpty)p['driveLink']=value;}await widget.store.save();link.text='${project['driveLink']??''}';manage=false;result='Đã lưu danh sách công trình';}
  Future<void> addProject()async{final c=TextEditingController();final name=await showDialog<String>(context:context,builder:(ctx)=>AlertDialog(title:const Text('Thêm công trình'),content:TextField(controller:c,autofocus:true,maxLength:100),actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Hủy')),TextButton(onPressed:()=>Navigator.pop(ctx,c.text.trim()),child:const Text('Thêm'))]));c.dispose();if(name==null||name.isEmpty||!mounted)return;await perform(()async{final p=await widget.store.add(name);final id='${p['id']}';names[id]=TextEditingController(text:name);links[id]=TextEditingController();});}
  Future<void> finish()async{if(working)return;await perform(()async{if(manage){await saveManagement();}else{await saveLink();}if(mounted)Navigator.pop(context,{'projectId':project['id'],'project':project['name']});});}
  Future<void> checkFolder()async{await saveLink();if(project['driveLink']==null)throw StateError('Nhập link thư mục chung');result=await drive.checkFolder(project);}
  Future<void> openFolder()async{await saveLink();if(project['driveLink']==null)throw StateError('Nhập link thư mục chung');final f=DriveSync.folder('${project['driveLink']}');await filesChannel.invokeMethod<void>('openDriveFolder',{'id':f.id,'key':f.key});}
  Future<void> imports()async{await saveLink();final found=await drive.legacyDrawings(project);if(!mounted)return;if(found.isEmpty){result='Không tìm thấy PDF/DXF trong thư mục hoặc 01. Bản vẽ';return;}final selected=<String>{};final ok=await showDialog<bool>(context:context,builder:(ctx)=>StatefulBuilder(builder:(ctx,update)=>AlertDialog(title:const Text('Nhập bản vẽ từ Drive (chỉ đọc)'),content:SizedBox(width:400,child:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[TextButton(onPressed:()=>update(()=>selected.addAll(found.map((f)=>f['id'] as String))),child:const Text('Chọn tất cả')),for(final f in found)CheckboxListTile(value:selected.contains(f['id']),title:Text('${f['name']}'),onChanged:(v)=>update(()=>v==true?selected.add(f['id'] as String):selected.remove(f['id'])))]))),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Hủy')),TextButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Nhập'))])));if(ok!=true)return;int done=0;final errors=<String>[];for(final f in found.where((f)=>selected.contains(f['id']))){try{await drive.importLegacyDrawing(project,f,widget.store.save);done++;}catch(e){errors.add('${f['name']}: $e');}}result='Đã xử lý $done/${selected.length} bản vẽ (bỏ qua nội dung đã có).\n${errors.join('\n')}';}
  Widget oldButton(String label,VoidCallback? action)=>Expanded(child:OutlinedButton(onPressed:action,style:OutlinedButton.styleFrom(backgroundColor:const Color(0xffeeeeee),foregroundColor:const Color(0xff202124),minimumSize:const Size(0,56),padding:const EdgeInsets.symmetric(horizontal:5,vertical:8),side:const BorderSide(color:Color(0xffd1d7da)),shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(9))),child:Text(label,textAlign:TextAlign.center,style:const TextStyle(fontSize:14))));
  InputDecoration field(String hint)=>InputDecoration(hintText:hint,isDense:true,contentPadding:const EdgeInsets.all(12),border:OutlineInputBorder(borderRadius:BorderRadius.circular(9),borderSide:const BorderSide(color:Color(0xffcfd8dc))),enabledBorder:OutlineInputBorder(borderRadius:BorderRadius.circular(9),borderSide:const BorderSide(color:Color(0xffcfd8dc))));
  @override Widget build(BuildContext context)=>PopScope(canPop:!working,child:Scaffold(body:SafeArea(child:Column(children:[
    Padding(padding:const EdgeInsets.fromLTRB(13,12,8,4),child:Row(children:[const Expanded(child:Text('Google Drive · Ảnh công trình',style:TextStyle(fontSize:19,fontWeight:FontWeight.w700))),TextButton(onPressed:working?null:()=>Navigator.pop(context),style:TextButton.styleFrom(backgroundColor:_oldPanel,foregroundColor:_oldBlue),child:const Text('Đóng'))])),
    const Divider(height:1),
    Expanded(child:ListView(padding:const EdgeInsets.all(14),children:[
      if(manage)...[
        const Text('Công trình và thư mục Drive',style:TextStyle(fontSize:20,fontWeight:FontWeight.w700)),const SizedBox(height:8),const Text('Tên và link lưu trên máy. Mỗi công trình cần thư mục riêng để đồng bộ an toàn.',style:TextStyle(color:Colors.grey)),
        for(final p in widget.store.projects)...[const SizedBox(height:16),Text('Công trình ${widget.store.projects.indexOf(p)+1}',style:const TextStyle(fontWeight:FontWeight.w600,color:Colors.blueGrey)),const SizedBox(height:6),TextField(controller:names['${p['id']}'],enabled:!working,decoration:field('Tên công trình')),const SizedBox(height:7),TextField(controller:links['${p['id']}'],enabled:!working,decoration:field('Liên kết thư mục Drive')),const SizedBox(height:8),const Divider()],
        TextButton.icon(onPressed:working?null:addProject,icon:const Icon(Icons.add),label:const Text('Thêm công trình')),
        TextButton(onPressed:working?null:()=>setState(()=>manage=false),child:const Text('Quay lại mà không lưu thay đổi')),
      ]else...[
        Row(children:[const Text('Công trình',style:TextStyle(color:_oldBlue,fontWeight:FontWeight.w700)),const SizedBox(width:10),Expanded(child:oldSelect('${project['id']}',widget.store.projects.map((p)=>DropdownMenuItem(value:'${p['id']}',child:Text('${p['name']}',overflow:TextOverflow.ellipsis))).toList(),working||!widget.allowSwitch?null:switchProject)),if(widget.allowSwitch)...[const SizedBox(width:8),TextButton(onPressed:working?null:beginManage,style:TextButton.styleFrom(backgroundColor:const Color(0xffd5eafa)),child:const Text('Quản lý'))]]),const SizedBox(height:14),
        const Text('Link thư mục chung',style:TextStyle(fontSize:17)),const SizedBox(height:6),TextField(controller:link,enabled:!working,decoration:field('https://drive.google.com/drive/folders/...')),
        const SizedBox(height:14),Row(children:[oldButton(drive.account==null?'Kết nối Google':'Đã kết nối',working||drive.account!=null?null:()=>perform(()async{await drive.configure(client.text.trim());await drive.login();result=drive.status;})),const SizedBox(width:7),oldButton('Kiểm tra thư mục',working||drive.account==null?null:()=>perform(checkFolder)),const SizedBox(width:7),oldButton('Mở thư mục',working?null:()=>perform(openFolder))]),
        CheckboxListTile(contentPadding:EdgeInsets.zero,controlAffinity:ListTileControlAffinity.leading,title:const Text('Tự tải ảnh mới và đồng bộ'),value:drive.auto,onChanged:working?null:(v)=>perform(()async{await widget.store.prefs.setBool('drive75auto',v??false);})),
        Text('Tài khoản: ${drive.account?.email??'Chưa đăng nhập'}'),const SizedBox(height:8),SelectableText(result.isEmpty?drive.status:result),const SizedBox(height:8),
        ExpansionTile(tilePadding:EdgeInsets.zero,title:const Text('Chẩn đoán kết nối / OAuth'),children:[TextField(controller:client,enabled:!working,decoration:field('Web OAuth Client ID')),const Text('Đăng ký Android OAuth theo package và SHA-1 APK đang cài. Xem hướng dẫn trong ZIP.'),const Text('Dữ liệu đồng bộ Flutter ở SITECAM_FLUTTER_V75; không sửa gói Sitecam Web. Chỉ tự đồng bộ khi đang ở màn hình camera.')]),
        Row(children:[oldButton('Đồng bộ ngay',working||drive.account==null?null:()=>perform(()async{await saveLink();result=await drive.sync(project,widget.store.save);})),const SizedBox(width:8),oldButton('Tạm ngắt Drive',working||drive.account==null?null:()=>perform(()async{await drive.logout();result=drive.status;}))]),
        const SizedBox(height:8),OutlinedButton.icon(onPressed:working||drive.account==null?null:()=>perform(imports),icon:const Icon(Icons.cloud_download_outlined),label:const Text('Nhập PDF / DXF từ Drive')),
        ExpansionTile(tilePadding:EdgeInsets.zero,title:const Text('Ảnh chờ gửi / ảnh công trình'),children:[ListTile(leading:const Icon(Icons.photo_library_outlined),title:const Text('Xem ảnh và hàng đợi'),onTap:working?null:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>PhotoQueue(projectId:project['id'] as String))))]),
      ],
      if(manage&&result.isNotEmpty)Text(result),if(working)const LinearProgressIndicator(),
    ])),
    Padding(padding:const EdgeInsets.fromLTRB(13,7,13,9),child:SizedBox(width:double.infinity,height:48,child:FilledButton(onPressed:working?null:finish,style:FilledButton.styleFrom(backgroundColor:const Color(0xff088de6),shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(9))),child:const Text('Hoàn tất',style:TextStyle(fontSize:17,fontWeight:FontWeight.w700))))),
  ]))));
}
