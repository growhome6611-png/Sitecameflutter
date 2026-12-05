import 'dart:ui' as ui;
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

const filesChannel = MethodChannel('sitecam/workspace');
const photosChannel = MethodChannel('sitecam/fast_photos');
String uid() => DateTime.now().microsecondsSinceEpoch.toString();
List<Map<String,dynamic>> maps(dynamic v) => v is List ? v.whereType<Map>().map((e)=>Map<String,dynamic>.from(e)).toList() : [];
Future<List<Map<String,dynamic>>> photoJobs() async => maps(await photosChannel.invokeMethod('jobs'));

class LocalWorkspace {
  LocalWorkspace(this.prefs);
  final SharedPreferences prefs;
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
  Future<void> export()async{final p=selected;if(p==null)return;try{final jobs=await photoJobs();final items=<Map<String,dynamic>>[];for(final d in maps(p['drawings'])){for(final pin in maps(d['pins'])){final pics=jobs.where((j)=>j['pinId']==pin['id']&&j['path']!=null).toList();final base=<String,dynamic>{'drawing':'${d['name']} · Trang ${(pin['page'] as num).toInt()+1}','note':'${pin['note']} · ${pin['resolved']==true?'Đã cải thiện':'Chưa xử lý'}','team':pin['team']};if(pics.isEmpty){items.add(base);}else{for(final j in pics){items.add({...base,'job':j['id'],'time':j['time'],'kind':j['kind']});}}}}for(final j in jobs.where((j)=>j['projectId']==p['id']&&(j['pinId']??'')==''&&j['path']!=null)){items.add({'job':j['id'],'time':j['time'],'kind':j['kind'],'note':j['location']});}if(items.isEmpty){msg('Chưa có ảnh hoặc ghi chú');return;}if(items.length>100){msg('Báo cáo tối đa 100 mục; chưa xuất.');return;}final path=await filesChannel.invokeMethod<String>('report',{'project':p['name'],'items':items});msg('Đã xuất $path');}catch(e){msg(e);}}
  @override Widget build(BuildContext context){final p=selected;return Scaffold(appBar:AppBar(title:const Text('Công trình'),actions:[IconButton(tooltip:'Thêm công trình',onPressed:importing?null:add,icon:const Icon(Icons.add)),IconButton(tooltip:'Đổi tên',onPressed:p==null||importing?null:rename,icon:const Icon(Icons.edit_outlined)),IconButton(tooltip:'Xuất PDF',onPressed:p==null||importing?null:export,icon:const Icon(Icons.picture_as_pdf_outlined))]),body:Column(children:[Padding(padding:const EdgeInsets.all(12),child:DropdownButtonFormField<String>(value:p?['id'] as String?,isExpanded:true,decoration:const InputDecoration(labelText:'Công trình',border:OutlineInputBorder()),items:widget.store.projects.map((x)=>DropdownMenuItem<String>(value:x['id'] as String,child:Text('${x['name']}',overflow:TextOverflow.ellipsis))).toList(),onChanged:importing?null:(v)=>setState(()=>selected=widget.store.projects.firstWhere((x)=>x['id']==v)))),if(p==null)const Expanded(child:Center(child:Text('Bấm + để tạo công trình')))else ...[Row(mainAxisAlignment:MainAxisAlignment.spaceEvenly,children:[TextButton.icon(onPressed:importing?null:()=>Navigator.pop(context,{'projectId':p['id'],'project':p['name'],'drawingId':'','pinId':'','location':'','kind':'Ảnh hiện trường'}),icon:const Icon(Icons.camera_alt_outlined),label:const Text('Chụp ảnh')),TextButton.icon(onPressed:importing?null:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>PhotoQueue(projectId:p['id'] as String))),icon:const Icon(Icons.photo_library_outlined),label:const Text('Ảnh'))]),if(importing)const LinearProgressIndicator(),Expanded(child:ListView(children:[for(final d in (p['drawings'] as List).cast<Map>())ListTile(leading:const Icon(Icons.map_outlined),title:Text('${d['name']}'),subtitle:Text('${d['pages']} trang · ${(d['pins'] as List).length} ghim'),onTap:importing?null:()=>drawing(d.cast<String,dynamic>()))])),Padding(padding:const EdgeInsets.all(12),child:FilledButton.icon(onPressed:importing?null:importDrawing,icon:const Icon(Icons.upload_file),label:const Text('Nhập PDF / ảnh bản vẽ')))],const Padding(padding:EdgeInsets.all(8),child:Text('Dữ liệu lưu nội bộ trên Android · chưa đồng bộ Drive',style:TextStyle(fontSize:12,color:Colors.grey)))]));}
}

class DrawingScreen extends StatefulWidget{
 const DrawingScreen({super.key,required this.store,required this.project,required this.drawing});
 final LocalWorkspace store;final Map<String,dynamic> project,drawing;
 @override State<DrawingScreen> createState()=>_DrawingScreenState();
}
class _DrawingScreenState extends State<DrawingScreen>{
 int page=0;String team='';bool adding=false;late Future<({Uint8List bytes,int width,int height})> rendered;final transform=TransformationController();
 List get pins=>widget.drawing['pins'] as List;
 @override void initState(){super.initState();render();}
 @override void dispose(){transform.dispose();super.dispose();}
 void render(){rendered=loadFrame();}
 Future<({Uint8List bytes,int width,int height})> loadFrame()async{final bytes=await filesChannel.invokeMethod<Uint8List>('render',{'id':widget.drawing['id'],'pdf':widget.drawing['pdf'],'page':page});if(bytes==null)throw StateError('Không tải được trang');final codec=await ui.instantiateImageCodec(bytes);try{final frame=await codec.getNextFrame();try{return (bytes:bytes,width:frame.image.width,height:frame.image.height);}finally{frame.image.dispose();}}finally{codec.dispose();}}
 void change(int n){setState((){page=n;transform.value=Matrix4.identity();render();});}
 Future<void> edit(Map<String,dynamic> pin,{bool fresh=false})async{final note=TextEditingController(text:'${pin['note']??''}'),crew=TextEditingController(text:'${pin['team']??''}');bool resolved=pin['resolved']==true;final action=await showDialog<String>(context:context,builder:(ctx)=>StatefulBuilder(builder:(ctx,update)=>AlertDialog(title:Text(fresh?'Ghim mới':'Ghim vị trí'),content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[TextField(controller:note,maxLines:3,maxLength:500,decoration:const InputDecoration(labelText:'Ghi chú lỗi')),TextField(controller:crew,maxLength:80,decoration:const InputDecoration(labelText:'Tổ đội')),SwitchListTile(title:const Text('Đã cải thiện'),value:resolved,onChanged:(v)=>update(()=>resolved=v))])),actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Hủy')),if(!fresh)TextButton(onPressed:()=>Navigator.pop(ctx,'view'),child:const Text('Xem ảnh')),TextButton(onPressed:()=>Navigator.pop(ctx,'capture'),child:const Text('Chụp lỗi')),TextButton(onPressed:()=>Navigator.pop(ctx,'fix'),child:const Text('Ảnh cải thiện')),TextButton(onPressed:()=>Navigator.pop(ctx,'save'),child:const Text('Lưu'))])));if(!mounted){note.dispose();crew.dispose();return;}if(action!=null&&action!='view'){pin['note']=note.text;pin['team']=crew.text;pin['resolved']=resolved;if(fresh)pins.add(pin);try{await widget.store.save();}catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('$e')));note.dispose();crew.dispose();return;}}note.dispose();crew.dispose();if(!mounted)return;if(action=='view'){await Navigator.push(context,MaterialPageRoute(builder:(_)=>PhotoQueue(pinId:pin['id'] as String)));}else if(action=='capture'||action=='fix'){Navigator.pop(context,{'projectId':widget.project['id'],'project':widget.project['name'],'drawingId':widget.drawing['id'],'pinId':pin['id'],'location':'${widget.drawing['name']} · Trang ${page+1} · ${pin['note']}','kind':action=='fix'?'Ảnh cải thiện':'Ảnh lỗi'});}else{setState(()=>adding=false);}}
 Future<void> addAt(Offset point,Size size)async{if(size.width<=0||size.height<=0)return;await edit({'id':uid(),'page':page,'x':(point.dx/size.width).clamp(0.0,1.0),'y':(point.dy/size.height).clamp(0.0,1.0),'note':'','team':'','resolved':false},fresh:true);}
 @override Widget build(BuildContext context){
  final total=(widget.drawing['pages'] as num).toInt();
  final teams=pins.map((p)=>'${p['team']??''}').where((v)=>v.isNotEmpty).toSet();
  return Scaffold(appBar:AppBar(title:Text('${widget.drawing['name']}',overflow:TextOverflow.ellipsis),actions:[IconButton(tooltip:'Thêm ghim',onPressed:()=>setState(()=>adding=!adding),icon:Icon(adding?Icons.add_location:Icons.add_location_alt_outlined,color:adding?Colors.red:null))]),body:Column(children:[
   Row(children:[IconButton(onPressed:page>0?()=>change(page-1):null,icon:const Icon(Icons.chevron_left)),Text('${page+1}/$total'),IconButton(onPressed:page+1<total?()=>change(page+1):null,icon:const Icon(Icons.chevron_right)),Expanded(child:DropdownButton<String>(isExpanded:true,value:teams.contains(team)?team:'',items:[const DropdownMenuItem(value:'',child:Text('Tất cả tổ đội')),for(final t in teams)DropdownMenuItem(value:t,child:Text(t,overflow:TextOverflow.ellipsis))],onChanged:(v)=>setState(()=>team=v??'')))]),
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
  ]));
 }
}
