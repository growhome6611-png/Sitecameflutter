import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Layer above the overview and below pins. Its coordinates are page-local;
/// panning/zooming never changes the normalized positions stored for pins.
class PdfDetailLayer extends StatefulWidget {
  const PdfDetailLayer({super.key, required this.channel, required this.id,
    required this.page, required this.transform, required this.pageSize,
    required this.viewport, required this.dpr, required this.enabled});
  final MethodChannel channel;
  final String id;
  final int page;
  final TransformationController transform;
  final Size pageSize, viewport;
  final double dpr;
  final bool enabled;
  @override State<PdfDetailLayer> createState()=>_PdfDetailLayerState();
}

class _PdfDetailLayerState extends State<PdfDetailLayer> {
  Timer? _timer;
  bool _busy=false, _retry=false;
  int _generation=0;
  MemoryImage? _image;
  Rect? _region;
  double _renderZoom=0;
  bool _visible=false;
  static const double _padding=10; // same as DrawingScreen's page padding
  double get _zoom=>widget.transform.value.entry(0,0).abs();
  bool get _needsDetail=>_zoom>=1.6 &&
    math.max(widget.pageSize.width,widget.pageSize.height)*widget.dpr*_zoom>2640;

  @override void initState(){super.initState();widget.transform.addListener(_changed);_schedule();}
  @override void didUpdateWidget(covariant PdfDetailLayer old){
    super.didUpdateWidget(old);
    if(old.transform!=widget.transform){old.transform.removeListener(_changed);widget.transform.addListener(_changed);}
    if(old.id!=widget.id||old.page!=widget.page||old.pageSize!=widget.pageSize){
      _generation++;_release();_visible=false;
    }
    if(old.transform!=widget.transform||old.id!=widget.id||old.page!=widget.page||
       old.pageSize!=widget.pageSize||old.viewport!=widget.viewport||old.dpr!=widget.dpr||old.enabled!=widget.enabled){
      _generation++;_schedule();
    }
  }
  void _release(){final old=_image;_image=null;_region=null;_renderZoom=0;if(old!=null)unawaited(old.evict().then<void>((_){}));}
  @override void dispose(){_timer?.cancel();widget.transform.removeListener(_changed);_release();super.dispose();}
  void _changed(){
    _generation++;_retry=false;
    if(!_needsDetail && _visible){setState((){_visible=false;_release();});}
    _schedule();
  }
  void _schedule([Duration delay=const Duration(milliseconds:220)]){
    _timer?.cancel();
    if(!widget.enabled||!_needsDetail)return;
    _timer=Timer(delay,(){if(mounted)unawaited(_load());});
  }
  Rect? _viewportRegion(){
    final a=widget.transform.toScene(Offset.zero)-const Offset(_padding,_padding);
    final b=widget.transform.toScene(Offset(widget.viewport.width,widget.viewport.height))-const Offset(_padding,_padding);
    final bounds=Offset.zero & widget.pageSize;
    final r=Rect.fromPoints(a,b).intersect(bounds);
    if(r.isEmpty||!r.isFinite)return null;
    return r;
  }
  bool _covers(Rect outer,Rect inner)=>outer.left<=inner.left+.01&&outer.top<=inner.top+.01&&outer.right>=inner.right-.01&&outer.bottom>=inner.bottom-.01;
  Future<void> _load()async{
    if(_busy||!widget.enabled||!_needsDetail||ModalRoute.of(context)?.isCurrent==false)return;
    final visible=_viewportRegion();if(visible==null)return;
    final z=_zoom;
    if(_region!=null&&_image!=null&&_covers(_region!,visible)&&z<=_renderZoom*1.15){
      if(!_visible)setState(()=>_visible=true);return;
    }
    // Overscan reduces refreshes for short pans. Bound the native raster separately.
    final r=visible.inflate(math.min(visible.width,visible.height)*.14).intersect(Offset.zero & widget.pageSize);
    final size=widget.pageSize;
    if(r.width/size.width<.00001||r.height/size.height<.00001)return;
    final edge=(math.max(r.width,r.height)*z*widget.dpr).ceil().clamp(128,2560).toInt();
    final generation=_generation;
    _busy=true;
    try{
      final data=await widget.channel.invokeMapMethod<String,dynamic>('renderDetail',{
        'id':widget.id,'page':widget.page,
        'left':(r.left/size.width).clamp(0.0,1.0).toDouble(),
        'top':(r.top/size.height).clamp(0.0,1.0).toDouble(),
        'right':(r.right/size.width).clamp(0.0,1.0).toDouble(),
        'bottom':(r.bottom/size.height).clamp(0.0,1.0).toDouble(),
        'edge':edge,
      });
      if(!mounted||generation!=_generation||!widget.enabled||!_needsDetail||data?['bytes'] is! Uint8List)return;
      final provider=MemoryImage(data!['bytes'] as Uint8List);
      setState((){_release();_image=provider;_region=r;_renderZoom=z;_visible=true;});
      _retry=false;
    }on PlatformException catch(e){
      // Another page may still be completing its render. Retry once, never queue a stream of requests.
      if(mounted&&generation==_generation&&e.code=='DETAIL_BUSY'&&!_retry){_retry=true;_schedule(const Duration(milliseconds:350));}
    }catch(_){/* Keep the overview usable when native rendering is unsupported or fails. */}
    finally{_busy=false;if(mounted&&generation!=_generation)_schedule();}
  }
  @override Widget build(BuildContext context){
    final r=_region;final image=_image;
    if(!_visible||r==null||image==null||!_needsDetail)return const SizedBox.shrink();
    return IgnorePointer(child:Stack(clipBehavior:Clip.hardEdge,children:[
      Positioned.fromRect(rect:r,child:Image(image:image,fit:BoxFit.fill,filterQuality:FilterQuality.medium,excludeFromSemantics:true,errorBuilder:(_,__,___)=>const SizedBox.shrink())),
    ]));
  }
}
