import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:crypto/crypto.dart';
import 'dart:convert';
import 'ui_language.dart';

const backupChannel=MethodChannel('sitecam/backup');
String backupWorkspaceSha(SharedPreferences prefs)=>sha256.convert(utf8.encode(prefs.getString('workspace74')??'[]')).toString();
class BackupScreen extends StatefulWidget {
  const BackupScreen({super.key});
  @override State<BackupScreen> createState()=>_BackupScreenState();
}
class _BackupScreenState extends State<BackupScreen>{
  Map<String,dynamic> stats={};
  bool busy=false,staged=false;
  String message='';
  @override void initState(){super.initState();refresh();}
  Future<void> refresh()async{try{final data=await backupChannel.invokeMapMethod<String,dynamic>('stats');if(mounted&&data!=null)setState((){stats=data;staged=data['pending']==true;});}catch(e){if(mounted)setState(()=>message='$e');}}
  String size(Object? v){final n=(v is num?v:0).toDouble();return n>=1073741824?'${(n/1073741824).toStringAsFixed(2)} GiB':'${(n/1048576).toStringAsFixed(1)} MiB';}
  Future<void> run(String action)async{
    if(busy||staged)return;
    setState((){busy=true;message='';});
    try{
      if(action=='restore'||action=='clearThumbs'){
        final restore=action=='restore';
        final yes=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(title:UiText(restore?'Khôi phục từ bản sao lưu':'Xóa bộ nhớ đệm ảnh?'),content:UiText(restore?'Chỉ khôi phục trên bộ dữ liệu trống. Không xóa dữ liệu hiện tại để khôi phục. Sau khi chuẩn bị xong, buộc dừng ứng dụng và mở lại.':'Chỉ xóa ảnh thu nhỏ có thể tạo lại. Không xóa ảnh gốc, bản vẽ hoặc ghi chú.'),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const UiText('Hủy')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const UiText('Tiếp tục'))]));
        if(yes!=true||!mounted)return;
      }
      final prefs=await SharedPreferences.getInstance();
      final data=await backupChannel.invokeMapMethod<String,dynamic>(action,{'workspaceSha':backupWorkspaceSha(prefs)});
      if(!mounted||data==null)return;
      setState((){
        if(action=='restore'){staged=true;message=tr('Bản sao đã được kiểm tra và chuẩn bị. Buộc dừng Sitecam rồi mở lại để hoàn tất.');}
        else if(action=='clearThumbs'){message='${tr('Đã dọn bộ nhớ đệm')}: ${size(data['removed'])}';}
        else {message='${tr(action=='export'?'Đã sao lưu và xác minh file đích':'Đã xác minh SHA-256')}: ${data['files']} ${tr('file')} · ${size(data['bytes'])}';}
      });
      await refresh();
    }catch(e){if(mounted)setState(()=>message='${tr('Lỗi')}: $e');}
    finally{if(mounted)setState(()=>busy=false);}
  }
  Widget metric(String title,String key)=>ListTile(dense:true,contentPadding:EdgeInsets.zero,title:UiText(title),trailing:Text(stats.containsKey(key)?size(stats[key]):'—',style:const TextStyle(fontWeight:FontWeight.w600)));
  @override Widget build(BuildContext context)=>PopScope(canPop:!busy&&!staged,child:Scaffold(appBar:AppBar(automaticallyImplyLeading:!busy&&!staged,title:const UiText('Sao lưu & dung lượng'),actions:[IconButton(onPressed:busy||staged?null:refresh,icon:const Icon(Icons.refresh))]),body:ListView(padding:const EdgeInsets.all(16),children:[
    const UiText('Dung lượng nội bộ',style:TextStyle(fontSize:18,fontWeight:FontWeight.w600)),
    metric('Ảnh và nhật ký','photos'),metric('Bản vẽ','drawings'),metric('Logo riêng','logos'),metric('Ảnh thu nhỏ','thumbs'),metric('Dung lượng còn trống','free'),
    const Divider(),
    if(staged)...[const UiText('Bản sao đã được kiểm tra và chuẩn bị. Buộc dừng Sitecam rồi mở lại để hoàn tất.'),const SizedBox(height:8),FilledButton(onPressed:()=>SystemNavigator.pop(),child:const UiText('Đóng ứng dụng'))]
    else ...[
      FilledButton.icon(onPressed:busy?null:()=>run('export'),icon:const Icon(Icons.save_alt),label:const UiText('Tạo bản sao lưu ZIP')),
      OutlinedButton.icon(onPressed:busy?null:()=>run('verify'),icon:const Icon(Icons.verified_outlined),label:const UiText('Kiểm tra bản sao lưu')),
      OutlinedButton.icon(onPressed:busy?null:()=>run('restore'),icon:const Icon(Icons.restore),label:const UiText('Khôi phục từ bản sao lưu')),
      const SizedBox(height:8),OutlinedButton.icon(onPressed:busy?null:()=>run('clearThumbs'),icon:const Icon(Icons.cleaning_services_outlined),label:const UiText('Dọn bộ nhớ đệm ảnh')),
      const SizedBox(height:8),const UiText('Sao lưu cục bộ, không chứa tài khoản Google. Hãy lưu file ở nơi an toàn. Cần hoàn tất hàng đợi ảnh trước khi sao lưu. Khôi phục chỉ trên bộ dữ liệu trống.'),
    ],
    if(busy)...[const SizedBox(height:12),const LinearProgressIndicator(),const SizedBox(height:8),const UiText('Đang xử lý, không đóng ứng dụng.')],
    if(message.isNotEmpty)...[const SizedBox(height:12),SelectableText(message)],
  ])));
}
