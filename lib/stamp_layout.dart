import 'dart:convert';
import 'package:flutter/material.dart';

/// Device-local style, captured as a compact immutable JSON string per photo.
class StampLayout {
  const StampLayout({this.x=0,this.y=1,this.badgeX=1,this.badgeY=0,this.logoScale=1,this.textScale=1,this.mapScale=1,this.widthScale=1,this.opacity=1,this.bodyOpacity=0,this.color=0,this.logoId='',this.mapManual=false,this.mapX=0,this.mapY=0,this.content='',this.responsible='',this.remark='',this.showContent=false,this.showResponsible=false,this.showRemark=false});
  final double x,y,badgeX,badgeY,logoScale,textScale,mapScale,widthScale,opacity,bodyOpacity,mapX,mapY;
  final int color;
  final String logoId,content,responsible,remark;
  final bool showContent,showResponsible,showRemark;
  int get extraLines => [showContent,showResponsible,showRemark].where((v)=>v).length;
  static const extraFields={'content':'Nội dung thi công','responsible':'Người phụ trách thi công','remark':'Ghi chú'};
  static List<String> extraLabels(String lang)=>switch(lang){'zh'=>['施工内容','施工责任人','备注'],'en'=>['Work description','Person in charge','Remarks'],'ja'=>['施工内容','施工責任者','備考'],'ko'=>['시공 내용','시공 책임자','비고'],_=>extraFields.values.toList()};
  final bool mapManual;
  static const colors=[Color(0xff204b89),Color(0xff222222),Color(0xff176b49),Color(0xffa12d28),Color(0xffa36516)];
  static const defaults=StampLayout();
  static StampLayout decode(String? raw){
    try { final m=jsonDecode(raw??'{}'); if(m is! Map)return defaults;
      double n(String key,double fallback,double lo,double hi){final v=m[key];return v is num&&v.isFinite?v.toDouble().clamp(lo,hi).toDouble():fallback;}
      final c=m['color'],id=m['logoId'];
      String text(String k){final v=m[k];if(v is! String)return '';final clean=v.replaceAll(RegExp(r'[\r\n]+'),' ');return String.fromCharCodes(clean.runes.take(80));}
      return StampLayout(x:n('x',0,0,1),y:n('y',1,0,1),badgeX:n('badgeX',1,0,1),badgeY:n('badgeY',0,0,1),logoScale:n('logoScale',1,.6,1.5),textScale:n('textScale',1,.75,1.3),mapScale:n('mapScale',1,.5,1.4),widthScale:n('widthScale',1,.75,1.35),opacity:n('opacity',1,0,1),bodyOpacity:n('bodyOpacity',0,0,1),color:c is int&&c>=0&&c<colors.length?c:0,logoId:id is String&&RegExp(r'^[a-f0-9]{64}$').hasMatch(id)?id:'',mapManual:m['mapManual']==true,mapX:n('mapX',0,0,1),mapY:n('mapY',0,0,1),content:text('content'),responsible:text('responsible'),remark:text('remark'),showContent:m['showContent']==true,showResponsible:m['showResponsible']==true,showRemark:m['showRemark']==true);
    }catch(_){return defaults;}
  }
  Map<String,dynamic> get values=>{'x':x,'y':y,'badgeX':badgeX,'badgeY':badgeY,'logoScale':logoScale,'textScale':textScale,'mapScale':mapScale,'widthScale':widthScale,'opacity':opacity,'bodyOpacity':bodyOpacity,'color':color,'logoId':logoId,'mapManual':mapManual,'mapX':mapX,'mapY':mapY,'content':content,'responsible':responsible,'remark':remark,'showContent':showContent,'showResponsible':showResponsible,'showRemark':showRemark};
  String encode()=>jsonEncode(values);
  StampLayout change(Map<String,dynamic> fields)=>decode(jsonEncode({...values,...fields}));
  Color get header=>colors[color].withValues(alpha:opacity);
}
