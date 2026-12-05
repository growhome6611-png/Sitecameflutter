import 'dart:convert';
import 'package:flutter/material.dart';

/// Device-local style, captured as a compact immutable JSON string per photo.
class StampLayout {
  const StampLayout({this.x=0,this.y=1,this.badgeX=1,this.badgeY=0,this.logoScale=1,this.textScale=1,this.mapScale=1,this.opacity=1,this.color=0,this.logoId='',this.mapManual=false,this.mapX=0,this.mapY=0});
  final double x,y,badgeX,badgeY,logoScale,textScale,mapScale,opacity,mapX,mapY;
  final int color;
  final String logoId;
  final bool mapManual;
  static const colors=[Color(0xff204b89),Color(0xff222222),Color(0xff176b49),Color(0xffa12d28),Color(0xffa36516)];
  static const defaults=StampLayout();
  static StampLayout decode(String? raw){
    try { final m=jsonDecode(raw??'{}'); if(m is! Map)return defaults;
      double n(String key,double fallback,double lo,double hi){final v=m[key];return v is num&&v.isFinite?v.toDouble().clamp(lo,hi).toDouble():fallback;}
      final c=m['color'],id=m['logoId'];
      return StampLayout(x:n('x',0,0,1),y:n('y',1,0,1),badgeX:n('badgeX',1,0,1),badgeY:n('badgeY',0,0,1),logoScale:n('logoScale',1,.6,1.5),textScale:n('textScale',1,.75,1.3),mapScale:n('mapScale',1,.5,1.4),opacity:n('opacity',1,0,1),color:c is int&&c>=0&&c<colors.length?c:0,logoId:id is String&&RegExp(r'^[a-f0-9]{64}$').hasMatch(id)?id:'',mapManual:m['mapManual']==true,mapX:n('mapX',0,0,1),mapY:n('mapY',0,0,1));
    }catch(_){return defaults;}
  }
  Map<String,dynamic> get values=>{'x':x,'y':y,'badgeX':badgeX,'badgeY':badgeY,'logoScale':logoScale,'textScale':textScale,'mapScale':mapScale,'opacity':opacity,'color':color,'logoId':logoId,'mapManual':mapManual,'mapX':mapX,'mapY':mapY};
  String encode()=>jsonEncode(values);
  StampLayout change(Map<String,dynamic> fields)=>decode(jsonEncode({...values,...fields}));
  Color get header=>colors[color].withValues(alpha:opacity);
}
