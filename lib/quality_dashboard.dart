import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'ui_language.dart';

const _channel=MethodChannel('sitecam/workspace');
List<Map<String,dynamic>> _maps(dynamic v)=>v is List?v.whereType<Map>().map((m)=>Map<String,dynamic>.from(m)).toList():[];
String _date(DateTime d)=>d.toIso8601String().split('T').first;
String _pct(dynamic v)=>v is num?'${v.toStringAsFixed(1)}%':'—';
String _score(dynamic v)=>v is num?v.toStringAsFixed(1):'—';
int _n(Map<String,dynamic> m,String key)=>(m[key] as num?)?.toInt()??0;
String _team(dynamic s)=>'$s'.trim().isEmpty||s==null?tr('Chưa phân nhà thầu'):'$s';

/// Local, read-only quality dashboard. No Drive writes, no image decode.
class QualityDashboardScreen extends StatefulWidget {
  const QualityDashboardScreen({super.key,required this.project,required this.loadJobs,required this.openPhotos});
  final Map<String,dynamic> project;
  final Future<List<Map<String,dynamic>>> Function() loadJobs;
  final void Function(BuildContext,String,String) openPhotos;
  @override State<QualityDashboardScreen> createState()=>_QualityDashboardScreenState();
}
class _QualityDashboardScreenState extends State<QualityDashboardScreen>{
  late final Map<String,dynamic> snapshot;
  late Future<Map<String,dynamic>> result;
  List<Map<String,dynamic>>? jobs;
  String period='all',drawing='',status='all',level='';
  String? team;
  bool exporting=false;
  int generation=0;
  List<String> teams=[];
  @override void initState(){super.initState();snapshot=Map<String,dynamic>.from(jsonDecode(jsonEncode(widget.project)) as Map);result=calculate(refresh:true);}
  Future<Map<String,dynamic>> calculate({bool refresh=false})async{
    final token=++generation;
    final p=period,d=drawing,t=team;
    final loaded=refresh||jobs==null?await widget.loadJobs():jobs!;
    // Only send metadata needed for classification, never image bytes or watermark settings.
    final compact=loaded.map((j)=>{for(final k in ['projectId','drawingId','pinId','state','path'])k:j[k]}).toList();
    final value=await _channel.invokeMapMethod<String,dynamic>('qualityDashboard',{'project':snapshot,'jobs':compact,'today':_date(DateTime.now()),'period':p,'drawingId':d,'team':t});
    if(value==null)throw StateError('Dashboard returned no data');
    if(mounted&&token==generation){jobs=loaded;teams=(value['teams'] as List? ?? []).map((e)=>'$e').toList();}
    return value;
  }
  void change(VoidCallback action){setState((){action();result=calculate();});}
  Widget select(String value,Map<String,String> options,ValueChanged<String?> onChanged)=>DropdownButtonFormField<String>(key:ValueKey('${options.keys.join("|")}:$value'),value:options.containsKey(value)?value:options.keys.first,isExpanded:true,decoration:const InputDecoration(isDense:true,border:OutlineInputBorder(),contentPadding:EdgeInsets.symmetric(horizontal:10,vertical:9)),items:options.entries.map((e)=>DropdownMenuItem(value:e.key,child:Text(e.value,overflow:TextOverflow.ellipsis))).toList(),onChanged:exporting?null:onChanged);
  Widget metric(String label,String value,{Color? color,VoidCallback? tap})=>Card(child:InkWell(onTap:tap,child:Padding(padding:const EdgeInsets.all(12),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[UiText(label,maxLines:2,overflow:TextOverflow.ellipsis,style:const TextStyle(fontSize:12)),const SizedBox(height:4),Text(value,style:TextStyle(fontSize:23,fontWeight:FontWeight.w700,color:color))]))));
  Future<void> export(Map<String,dynamic> data)async{
    if(exporting)return;setState(()=>exporting=true);
    try{
      final prefs=await SharedPreferences.getInstance();
      if(!mounted)return;
      var primary=safeUiLanguage(prefs.getString('report78Primary')??'zh'),secondary=safeUiLanguage(prefs.getString('report78Secondary')??'vi');
      if(primary==secondary)secondary=primary=='vi'?'zh':'vi';
      final ok=await showDialog<bool>(context:context,builder:(ctx)=>StatefulBuilder(builder:(ctx,update)=>AlertDialog(title:const UiText('Xuất báo cáo chất lượng'),content:Column(mainAxisSize:MainAxisSize.min,children:[DropdownButton<String>(isExpanded:true,value:primary,items:uiLanguages.entries.map((e)=>DropdownMenuItem(value:e.key,child:Text(e.value))).toList(),onChanged:(v){if(v!=null)update((){primary=v;if(secondary==primary)secondary=primary=='vi'?'zh':'vi';});}),DropdownButton<String>(isExpanded:true,value:secondary,items:uiLanguages.entries.where((e)=>e.key!=primary).map((e)=>DropdownMenuItem(value:e.key,child:Text(e.value))).toList(),onChanged:(v){if(v!=null)update(()=>secondary=v);}),const UiText('Điểm tham khảo, không phải nghiệm thu.'),const UiText('Báo cáo tổng hợp theo bộ lọc thời gian, bản vẽ, nhà thầu; không lọc theo danh sách lỗi.',style:TextStyle(fontSize:12))]),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const UiText('Hủy')),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const UiText('Xuất PDF'))])));
      if(ok!=true||!mounted)return;
      final report=Map<String,dynamic>.from(data)..remove('issues')..remove('teams')..remove('trend');
      report['drawingLabel']=drawing.isEmpty?'':_maps(snapshot['drawings']).firstWhere((d)=>'${d['id']}'==drawing,orElse:()=>{})['name']??'';
      report['teamLabel']=team; // null is all contractors; empty is unassigned
      final path=await _channel.invokeMethod<String>('report',{'project':'${snapshot['name']??''}','items':[report],'options':{'qualityDashboard':true,'primary':primary,'secondary':secondary,'company':prefs.getString('report78Company')??'DONG HUI','author':prefs.getString('report78Author')??prefs.getString('supervisor76')??''}});
      if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('${tr('Đã xuất')} $path')));
    }catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('$e')));}finally{if(mounted)setState(()=>exporting=false);}
  }
  bool matches(Map<String,dynamic> p){if(level.isNotEmpty&&p['level']!=level)return false;return switch(status){'open'=>p['resolved']!=true,'resolved'=>p['resolved']==true,'overdue'=>p['overdue']==true,'soon'=>p['soon']==true,'repeat'=>_n(p,'repeats')>1,'uncertain'=>p['uncertain']==true,_=>true};}
  void detail(Map<String,dynamic> p){showDialog<void>(context:context,builder:(ctx)=>AlertDialog(title:Text('#${p['code']} · ${p['drawing']}'),content:SingleChildScrollView(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text('${p['note']??''}'),const SizedBox(height:10),Text('${tr('Nhà thầu')}: ${_team(p['team'])}'),Text('${tr('Mức độ lỗi')}: ${p['level']}'),Text('${tr('Ngày phát hiện')}: ${p['found']??'—'}'),Text('${tr('Hạn cải thiện')}: ${p['due']??'—'}'),Text('${tr('Số lần lặp lại')}: ${p['repeats']}'),UiText(p['resolved']==true?'Đã cải thiện':p['overdue']==true?'Quá hạn':'Chưa cải thiện')])),actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const UiText('Đóng')),FilledButton.icon(onPressed:(){Navigator.pop(ctx);widget.openPhotos(context,'${p['drawingId']}','${p['pinId']}');},icon:const Icon(Icons.photo_library_outlined),label:const UiText('Xem ảnh'))]));}
  Widget header(Map<String,dynamic> data){
    final total=_n(data,'total'),fixed=_n(data,'resolved'),late=_n(data,'overdue');
    final theme=Theme.of(context);final colors=theme.colorScheme;
    final trend=_maps(data['trend']);
    final trendMax=trend.fold<int>(1,(m,t){final x=_n(t,'new'),y=_n(t,'resolved');return x>m&&x>=y?x:y>m?y:m;});
    final levels=Map<String,dynamic>.from(data['levels'] as Map? ?? {});
    return Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      Text('${snapshot['name']??''}',style:theme.textTheme.titleLarge),const SizedBox(height:8),
      select(period,{'all':tr('Tất cả'),'day':tr('Hôm nay'),'week':tr('Tuần này'),'month':tr('Tháng này')},(v)=>change(()=>period=v??'all')),
      const SizedBox(height:8),select(drawing,{'':tr('Toàn công trình'),for(final d in _maps(snapshot['drawings']))'${d['id']}':'${d['name']}'},(v)=>change((){drawing=v??'';team=null;teams=[];})),
      const SizedBox(height:8),select(team==null?'a':'t:$team',{'a':tr('Tất cả tổ đội'),for(final t in teams)'t:$t':_team(t)},(v)=>change(()=>team=v==null||v=='a'?null:v.substring(2))),
      const SizedBox(height:8),Text('${data['start']??tr('Tất cả')} → ${data['today']} · ${tr('Theo ngày phát hiện, trạng thái hiện tại')}'),
      LayoutBuilder(builder:(context,c)=>GridView.count(crossAxisCount:c.maxWidth>650?4:2,childAspectRatio:1.65,shrinkWrap:true,physics:const NeverScrollableScrollPhysics(),children:[metric('Tổng lỗi','$total',tap:()=>setState(()=>status='all')),metric('Đã cải thiện','$fixed',color:colors.primary,tap:()=>setState(()=>status='resolved')),metric('Chưa cải thiện','${_n(data,'open')}',tap:()=>setState(()=>status='open')),metric('Quá hạn','$late',color:colors.error,tap:()=>setState(()=>status='overdue')),metric('Sắp đến hạn','${_n(data,'soon')}',tap:()=>setState(()=>status='soon')),metric('Lỗi tái phạm','${_n(data,'repeat')}',tap:()=>setState(()=>status='repeat')),metric('Tỷ lệ cải thiện',_pct(data['rate'])),metric('Thiếu dữ liệu thời hạn','${_n(data,'uncertain')}',tap:()=>setState(()=>status='uncertain'))])),
      const SizedBox(height:8),if(total>0)LinearProgressIndicator(value:fixed/total,minHeight:8),
      Text('${tr('Ghim trống bỏ qua')}: ${data['excluded']} · ${tr('Thiếu ngày phát hiện')}: ${data['unknownFound']}',style:theme.textTheme.bodySmall),
      const SizedBox(height:12),const UiText('Phân bố mức độ lỗi',style:TextStyle(fontWeight:FontWeight.bold)),
      Wrap(spacing:8,children:['A','B','C','D'].map((l)=>ChoiceChip(label:Text('$l: ${levels[l]??0}'),selected:level==l,onSelected:(v)=>setState(()=>level=v?l:''))).toList()),
      const SizedBox(height:12),const UiText('Hoạt động theo ngày',style:TextStyle(fontWeight:FontWeight.bold)),
      const UiText('Lỗi mới / hoàn thành có ngày ghi nhận; không phải lịch sử tồn đọng.',style:TextStyle(fontSize:12)),
      if(trend.isNotEmpty)Text('${trend.first['date']} → ${trend.last['date']}',style:theme.textTheme.bodySmall),
      Wrap(spacing:12,children:[Text(tr('Lỗi mới'),style:TextStyle(color:colors.error)),Text(tr('Đã cải thiện'),style:TextStyle(color:colors.primary))]),
      if(trend.isNotEmpty)SizedBox(height:120,child:ListView.builder(scrollDirection:Axis.horizontal,itemCount:trend.length,itemBuilder:(_,i){final r=trend[i];final a=_n(r,'new'),b=_n(r,'resolved');final max=trendMax;return SizedBox(width:60,child:Column(mainAxisAlignment:MainAxisAlignment.end,children:[Text('$a/$b',style:const TextStyle(fontSize:11)),SizedBox(height:70,child:Row(mainAxisAlignment:MainAxisAlignment.center,crossAxisAlignment:CrossAxisAlignment.end,children:[Container(width:14,height:70*a/max,color:colors.error),const SizedBox(width:3),Container(width:14,height:70*b/max,color:colors.primary)])),Text('${r['date']}'.substring(5),style:const TextStyle(fontSize:11))]));})),
      const SizedBox(height:12),const UiText('Xếp hạng xử lý lỗi theo nhà thầu',style:TextStyle(fontWeight:FontWeight.bold)),
      const UiText('Điểm = 50% cải thiện + 30% đúng hạn + 20% không tái phạm. Thiếu ngày hạn hoặc ngày hoàn thành: không có điểm đúng hạn.',style:TextStyle(fontSize:12)),
      const UiText('Đúng hạn gồm lỗi chưa đến hạn và lỗi đã sửa đúng hạn.',style:TextStyle(fontSize:12)),
      const UiText('Điểm tham khảo, không phải nghiệm thu.',style:TextStyle(fontSize:12)),
      const SizedBox(height:4),
    ]);
  }
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const UiText('Dashboard chất lượng'),actions:[IconButton(tooltip:tr('Làm mới'),onPressed:exporting?null:()=>setState(()=>result=calculate(refresh:true)),icon:const Icon(Icons.refresh))]),body:FutureBuilder<Map<String,dynamic>>(future:result,builder:(context,s){
    if(s.connectionState!=ConnectionState.done)return const Center(child:CircularProgressIndicator());
    if(s.hasError||s.data==null)return Center(child:Column(mainAxisSize:MainAxisSize.min,children:[Text('${s.error??tr('Lỗi')}'),TextButton(onPressed:()=>setState(()=>result=calculate(refresh:true)),child:const UiText('Thử lại'))]));
    final data=s.data!,rows=_maps(data['rows']),issues=_maps(data['issues']).where(matches).toList();
    return Column(children:[Expanded(child:ListView.builder(padding:const EdgeInsets.all(12),itemCount:rows.length+issues.length+2,itemBuilder:(ctx,i){
      if(i==0)return header(data);
      if(i<=rows.length){final row=rows[i-1];return Card(child:ListTile(title:Text('${row['team']==''?'—':i}. ${_team(row['team'])}'),subtitle:Text('${tr('Tổng lỗi')}: ${row['total']} · ${tr('Đã cải thiện')}: ${_pct(row['rate'])}\n${tr('Quá hạn')}: ${row['overdue']} · ${tr('Lỗi tái phạm')}: ${row['repeat']} · ${tr('Thiếu dữ liệu thời hạn')}: ${row['uncertain']}'),isThreeLine:true,trailing:Text(row['team']==''?'—':_score(row['score']),style:const TextStyle(fontSize:21,fontWeight:FontWeight.bold)),onTap:exporting?null:()=>change(()=>team='${row['team']}')));}
      if(i==rows.length+1)return Padding(padding:const EdgeInsets.symmetric(vertical:12),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[Text('${tr('Danh sách lỗi')}: ${issues.length}',style:Theme.of(context).textTheme.titleMedium),const SizedBox(height:6),select(status,{'all':tr('Tất cả'),'open':tr('Chưa cải thiện'),'resolved':tr('Đã cải thiện'),'overdue':tr('Quá hạn'),'soon':tr('Sắp đến hạn'),'repeat':tr('Lỗi tái phạm'),'uncertain':tr('Thiếu dữ liệu thời hạn')},(v)=>setState(()=>status=v??'all')),if(level.isNotEmpty)TextButton(onPressed:()=>setState(()=>level=''),child:Text('${tr('Mức độ lỗi')}: $level ×'))]));
      final p=issues[i-rows.length-2];return ListTile(leading:CircleAvatar(backgroundColor:p['resolved']==true?Theme.of(context).colorScheme.primary:Theme.of(context).colorScheme.error,foregroundColor:Colors.white,child:Text('${p['level']}')),title:Text('#${p['code']} · ${p['drawing']}',maxLines:1,overflow:TextOverflow.ellipsis),subtitle:Text('${p['note']??''}\n${_team(p['team'])} · ${p['due']??'—'}',maxLines:3,overflow:TextOverflow.ellipsis),trailing:const Icon(Icons.chevron_right),onTap:()=>detail(p));
    })),SafeArea(top:false,child:Padding(padding:const EdgeInsets.symmetric(horizontal:12,vertical:6),child:SizedBox(width:double.infinity,child:FilledButton.icon(onPressed:exporting?null:()=>export(data),icon:exporting?const SizedBox(width:16,height:16,child:CircularProgressIndicator(strokeWidth:2)):const Icon(Icons.picture_as_pdf),label:const UiText('Xuất báo cáo chất lượng')))))]);
  }));
}
