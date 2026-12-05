import 'dart:async';
import 'dart:ui' as ui;
import 'dart:typed_data';
import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart' show kIsWeb, defaultTargetPlatform, TargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:gal/gal.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:image_picker/image_picker.dart';
import 'workspace.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const Sitecam());
}

class Sitecam extends StatelessWidget {
  const Sitecam({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: 'Sitecam Flutter',
    theme: ThemeData(useMaterial3: true, colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xff146bb0)), scaffoldBackgroundColor: Colors.white, appBarTheme: const AppBarTheme(backgroundColor: Colors.white, foregroundColor: Color(0xff253746), elevation: 0, surfaceTintColor: Colors.transparent)),
    home: const CameraScreen(),
  );
}

class CameraScreen extends StatefulWidget {
  const CameraScreen({super.key});
  @override
  State<CameraScreen> createState() => _CameraScreenState();
}

class _CameraScreenState extends State<CameraScreen> with WidgetsBindingObserver {
  List<CameraDescription> cameras = [];
  CameraController? controller;
  CameraDescription? selected;
  double minZoom = 1, maxZoom = 1, zoom = 1;
  bool busy = false, paused = false, torch = false;
  String status = 'Đang khởi tạo camera…';
  Uint8List? lastPhoto;
  String? pendingPath;
  int count = 0;
  String project = '', location = '', nativeReport = '', deepReport = '';
  List<Map<String, dynamic>> legacyCameras = [];
  bool stamp = true;
  Uint8List? pendingBytes;
  String? pendingName;
  Timer? statusTimer;
  Timer? queueTimer;
  Timer? syncTimer;
  Timer? syncDebounce;
  Future<void> autoSync()async{final store=workspace;if(!mounted||paused||workspaceVisible||busy||store==null||!store.drive.auto||store.drive.account==null||store.drive.busy||projectId.isEmpty||waiting>0)return;final candidates=store.projects.where((p)=>p['id']==projectId&&p['driveLink']!=null).toList();if(candidates.isEmpty)return;try{await store.drive.sync(candidates.first,store.save);}catch(e){store.drive.status='Đồng bộ: $e';}}
  LocalWorkspace? workspace;
  String projectId='', drawingId='', pinId='', photoKind='Ảnh hiện trường';
  List<Map<String,dynamic>> jobs=[];
  bool readingJobs=false;
  bool workspaceVisible=false;
  double startZoom=1;
  Future<void> refreshJobs() async {
    if(!android||readingJobs||!mounted)return;
    readingJobs=true;
    try{final rows=await photoJobs();if(mounted){final old=jobs.where((j)=>['saved','local'].contains(j['state'])).length;final current=rows.where((j)=>['saved','local'].contains(j['state'])).length;setState(()=>jobs=rows);if(current>old&&waiting==0){syncDebounce?.cancel();syncDebounce=Timer(const Duration(seconds:2),()=>unawaited(autoSync()));}}}catch(_){}finally{readingJobs=false;}
  }
  int get waiting => jobs.where((j)=>j['state']=='pending').length;
  int get failures => jobs.where((j)=>j['state']=='error').length;
  Future<void> showWorkspace() async {
    if(!android||workspace==null||busy||workspaceVisible)return;
    if(workspace!.drive.busy){setState(()=>status='Đang đồng bộ Drive, mở công trình sau khi hoàn tất.');return;}
    workspaceVisible=true;
    await release();
    if(!mounted)return;
    final result=await Navigator.push<Map<String,dynamic>>(context,MaterialPageRoute(builder:(_)=>WorkspaceScreen(store:workspace!,currentId:projectId)));
    workspaceVisible=false;
    if(!mounted)return;
    if(result!=null){setState((){projectId='${result['projectId']??''}';project='${result['project']??''}';drawingId='${result['drawingId']??''}';pinId='${result['pinId']??''}';location='${result['location']??''}';photoKind='${result['kind']??'Ảnh hiện trường'}';});await prefs?.setString('project',project);await prefs?.setString('location',location);await saveCaptureContext();}
    if(!paused&&!busy&&controller==null)await reopen();
    unawaited(autoSync());
  }
  Future<void> saveCaptureContext() async {await prefs?.setString('projectId',projectId);await prefs?.setString('drawingId',drawingId);await prefs?.setString('pinId',pinId);await prefs?.setString('photoKind',photoKind);await prefs?.setString('location',location);}
  Future<void> clearPin()async{setState((){pinId='';drawingId='';location='';photoKind='Ảnh hiện trường';});await saveCaptureContext();}
  Future<void> showQueue() async {if(!android||busy)return;await Navigator.push(context,MaterialPageRoute(builder:(_)=>const PhotoQueue()));await refreshJobs();}
  Future<void> identity() async {
    try{final data=await photosChannel.invokeMapMethod<String,dynamic>('identity');if(!mounted)return;final text='Package: ${data?['package']}\nSHA-1: ${(data?['sha1'] as List?)?.join('\n')??''}\nSHA-256: ${(data?['sha256'] as List?)?.join('\n')??''}';await showDialog<void>(context:context,builder:(ctx)=>AlertDialog(title:const Text('Thông tin đăng ký Xiaomi'),content:SelectableText(text),actions:[TextButton(onPressed:()async{await Clipboard.setData(ClipboardData(text:text));if(ctx.mounted)Navigator.pop(ctx);},child:const Text('Sao chép')),TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Đóng'))]));}catch(e){if(mounted)setState(()=>status='$e');}
  }

  SharedPreferences? prefs;
  final picker = ImagePicker();
  bool get android => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  static const nativeChannel = MethodChannel('sitecam/camera_diagnostics');

  final Map<String, String> tested = {};

  bool get ready => !busy && !workspaceVisible && !paused && (controller?.value.isInitialized ?? false);
  bool get mobile => !kIsWeb && (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    start();
  }

  Future<void> start() async {
    try {
      prefs = await SharedPreferences.getInstance();
      if (!mounted) return;
      setState(() {
        project = prefs?.getString('project') ?? '';
        location = prefs?.getString('location') ?? '';
        stamp = prefs?.getBool('stamp') ?? true;
        count = prefs?.getInt('count') ?? 0;
        projectId=prefs?.getString('projectId')??'';
        drawingId=prefs?.getString('drawingId')??'';pinId=prefs?.getString('pinId')??'';photoKind=prefs?.getString('photoKind')??'Ảnh hiện trường';
        if(android&&prefs!=null){workspace=LocalWorkspace(prefs!);workspace!.load();}
      });
    } catch (_) { /* settings are optional */ }
    if (mounted && android) {
      await refreshJobs();
      if(workspace!=null){unawaited(workspace!.drive.restore());syncTimer=Timer.periodic(const Duration(seconds:30),(_)=>unawaited(autoSync()));}
      if(mounted&&jobs.isNotEmpty){for(final j in jobs){final n=j['count'];if(n is int&&n>count)count=n;}}
      queueTimer=Timer.periodic(const Duration(seconds:2),(_)=>refreshJobs());
      await run(() async {
        final lost = await picker.retrieveLostData();
        if (!mounted || lost.isEmpty) return;
        final files = lost.files;
        if (files != null && files.isNotEmpty) {
          await processPhoto(files.first);
        } else if (lost.exception != null) {
          status = 'Không khôi phục được ảnh: ${lost.exception}';
        }
      });
    }
    if (mounted) await scan();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    paused = true;
    statusTimer?.cancel();
    queueTimer?.cancel();
    syncTimer?.cancel();
    syncDebounce?.cancel();
    controller?.dispose();
    controller = null;
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused || state == AppLifecycleState.detached) {
      paused = true;
      if (!busy) release();
    } else if (state == AppLifecycleState.resumed) {
      final wasPaused = paused;
      paused = false;
      if (wasPaused && !busy && !workspaceVisible && controller == null) reopen();
    }
  }

  Future<void> release() async {
    final old = controller;
    controller = null;
    if (mounted) setState(() {});
    await old?.dispose();
  }

  Future<void> reopen() async {
    if (selected != null) {
      await choose(selected!);
    } else {
      await scan();
    }
  }

  Future<void> run(Future<void> Function() job) async {
    if (busy || paused || !mounted) return;
    setState(() => busy = true);
    try {
      await job();
    } catch (e) {
      status = 'Lỗi: $e';
    } finally {
      if (paused || !mounted) {
        await release();
      }
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> scan() => run(() async {
    await release();
    cameras = await availableCameras();
    if (cameras.isEmpty) {
      selected = null;
      status = 'Không tìm thấy camera. Kiểm tra quyền camera rồi quét lại.';
      return;
    }
    final back = cameras.where((c) => c.lensDirection == CameraLensDirection.back).toList();
    final wide = back.where((c) => c.lensType == CameraLensType.wide).toList();
    final previous = cameras.where((c) => c.name == selected?.name).toList();
    await open(previous.isNotEmpty ? previous.first : wide.isNotEmpty ? wide.first : back.isNotEmpty ? back.first : cameras.first);
  });

  Future<void> choose(CameraDescription camera) => run(() => open(camera));

  Future<void> open(CameraDescription camera) async {
    await release();
    if (paused || !mounted) return;
    selected = camera;
    torch = false;
    final next = CameraController(camera, ResolutionPreset.high, enableAudio: false);
    try {
      await next.initialize();
      if (!mounted || paused) { await next.dispose(); return; }
      controller = next;
      minZoom = 1; maxZoom = 1; zoom = 1;
      try {
        final low = await next.getMinZoomLevel();
        final high = await next.getMaxZoomLevel();
        if (low.isFinite && high.isFinite && low > 0 && high >= low) {
          minZoom = low; maxZoom = high;
          zoom = 1.0.clamp(minZoom, maxZoom).toDouble();
          await next.setZoomLevel(zoom);
        }
      } catch (_) { minZoom = 1; maxZoom = 1; zoom = 1; }
      tested[camera.name] = '${minZoom.toStringAsFixed(2)} – ${maxZoom.toStringAsFixed(2)}×';
      if (pendingPath == null && !status.startsWith('Đã lưu ảnh') && !status.startsWith('Không khôi phục')) status = '';
    } catch (e) {
      controller = null;
      await next.dispose();
      tested[camera.name] = 'Không mở được: $e';
      rethrow;
    }
  }

  String label(CameraDescription c) {
    final side = switch (c.lensDirection) {
      CameraLensDirection.back => 'Sau',
      CameraLensDirection.front => 'Trước',
      CameraLensDirection.external => 'Ngoài',
    };
    final lens = switch (c.lensType) {
      CameraLensType.ultraWide => 'Siêu rộng',
      CameraLensType.wide => 'Góc thường',
      CameraLensType.telephoto => 'Tele',
      CameraLensType.unknown => 'Chưa xác định',
    };
    return '$side · $lens · #${cameras.indexOf(c) + 1}';
  }

  Future<void> changeZoom(double value) => run(() async {
    final target = value.clamp(minZoom, maxZoom).toDouble();
    await controller!.setZoomLevel(target);
    zoom = target;
    status = '';
  });

  Future<void> flash() => run(() async {
    await controller!.setFlashMode(torch ? FlashMode.off : FlashMode.torch);
    torch = !torch;
  });

  Future<void> capture() => run(() async {
    if (pendingPath != null) { status = 'Hãy lưu lại ảnh chưa lưu hoặc bỏ qua trước khi chụp tiếp.'; return; }
    if(android&&waiting>=20){status='Hàng đợi đầy (20 ảnh). Mở ảnh để kiểm tra.';return;}
    final taken=DateTime.now();
    final photo = await controller!.takePicture();
    await processPhoto(photo,taken: taken);
  });

  Future<void> processPhoto(XFile photo,{DateTime? taken}) async {
    if(android){
      final n=count+1;
      final mapInfo=<String,dynamic>{};
      if(stamp&&drawingId.isNotEmpty&&pinId.isNotEmpty){for(final p in workspace?.projects??<Map<String,dynamic>>[]){if(p['id']!=projectId)continue;for(final d in maps(p['drawings'])){if(d['id']!=drawingId)continue;for(final pin in maps(d['pins'])){if(pin['id']!=pinId)continue;mapInfo.addAll({'mapPage':pin['page'],'mapPdf':d['pdf']==true,'mapDxf':d['dxf']==true,'mapX':pin['x'],'mapY':pin['y']});}}}}
      final id=await photosChannel.invokeMethod<String>('enqueue',{'path':photo.path,'project':project,'location':location,'time':dateText(taken),'count':n,'projectId':projectId,'drawingId':drawingId,'pinId':pinId,'kind':photoKind,'stamp':stamp,...mapInfo});
      if(id==null)throw StateError('Không ghi được ảnh gốc');
      count=n;try{await prefs?.setInt('count',count);}catch(_){}
      status='';unawaited(refreshJobs());return;
    }
    if (mobile) pendingPath = photo.path;
    final raw = await photo.readAsBytes();
    lastPhoto = raw;
    count++;
    try { await prefs?.setInt('count', count); } catch (_) {}
    pendingName = 'Sitecam_${DateTime.now().millisecondsSinceEpoch}';
    if (stamp) {
      try { lastPhoto = await stampPhoto(raw); if (mobile) pendingBytes = lastPhoto; }
      catch (e) { status = 'Không đóng được dấu: $e. Có thể lưu ảnh gốc bằng Lưu lại.'; if (mobile) return; }
    }
    if (mobile) { await savePending(); }
    else { status = 'Web: chỉ xem trước ảnh mới nhất'; }
  }

  Future<void> savePending() async {
    final path = pendingPath;
    if (path == null) return;
    try {
      if (pendingBytes != null) { await Gal.putImageBytes(pendingBytes!, name: pendingName ?? 'Sitecam'); }
      else { await Gal.putImage(path); }
      pendingPath = null; pendingBytes = null; pendingName = null;
      status = 'Đã lưu ảnh $count';
      statusTimer?.cancel();
      statusTimer = Timer(const Duration(milliseconds: 1500), () { if (mounted && status.startsWith('Đã lưu ảnh')) setState(() => status = ''); });
    } catch (e) {
      status = 'Chưa lưu được ảnh: $e. Bấm Lưu lại.';
    }
  }

  String report() => [
    'Sitecam Flutter 7.5.0',
    if (android) 'Camera máy: có thể thử qua ứng dụng camera hệ thống; không bảo đảm 0.5×/0.6×.',
    'Backend: ${android ? 'Camera2' : 'camera mặc định'}',
    'Platform: ${kIsWeb ? 'web' : defaultTargetPlatform.name}',
    'Cameras: ${cameras.length}',
    for (final c in cameras) '${label(c)} | ID: ${c.name} | rotation: ${c.sensorOrientation} | zoom: ${tested[c.name] ?? 'Chưa thử'}',
    'Status: $status',
    if (nativeReport.isNotEmpty) nativeReport,
    if (deepReport.isNotEmpty) deepReport,
  ].join('\n');

  Future<void> diagnostics() async {
    if (busy || paused) return;
    if (android) {
      try { nativeReport = await nativeChannel.invokeMethod<String>('scan') ?? ''; }
      catch (e) { nativeReport = 'Native scan error: $e'; }
    }
    if (!mounted) return;
    showDialog<void>(context: context, builder: (context) => AlertDialog(
      title: const Text('Chẩn đoán ống kính'),
      content: SizedBox(width: 520, child: SingleChildScrollView(child: SelectableText(report(), style: const TextStyle(fontSize: 13)))),
      actions: [if (android) TextButton(onPressed: () { Navigator.pop(context); nativeTest(); }, child: const Text('Quét chuyên sâu')), TextButton(onPressed: () async { await Clipboard.setData(ClipboardData(text: report())); if (context.mounted) Navigator.pop(context); }, child: const Text('Sao chép')), TextButton(onPressed: () => Navigator.pop(context), child: const Text('Đóng'))],
    ));
  }

  Future<void> nativeTest() async {
    if (!android || busy || paused || pendingPath != null) return;
    await run(() async {
      legacyCameras = [];
      deepReport = '';
      await release();
      if (paused || !mounted) return;
      status = 'Đang kiểm tra từng camera native…';
      if (mounted) setState(() {});
      nativeReport = await nativeChannel.invokeMethod<String>('scan') ?? '';
      final result = await nativeChannel.invokeMapMethod<String, dynamic>('deepScan');
      deepReport = result?['report']?.toString() ?? 'Không có kết quả';
      final entries = result?['legacy'];
      if (entries is List) {
        legacyCameras = entries.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
      }
      status = 'Đã quét native';
    });
    if (mounted && !paused && !busy && controller == null) await reopen();
    if (!mounted || paused || busy) return;
    await diagnostics();
  }

  Future<void> legacyMenu() async {
    if (!android || busy || paused || pendingPath != null) return;
    if (legacyCameras.isEmpty) { await nativeTest(); return; }
    final id = await showModalBottomSheet<int>(context: context, builder: (ctx) => SafeArea(child: Column(mainAxisSize: MainAxisSize.min, children: [
      const ListTile(title: Text('Chọn camera native Camera1'), subtitle: Text('Góc nhìn do driver báo; chưa xác nhận là camera siêu rộng.')),
      Flexible(child: ListView(shrinkWrap: true, children: [
        for (final c in legacyCameras) ListTile(leading: const Icon(Icons.camera_alt_outlined), title: Text('Camera1 #${c['id']} · ${c['side'] == 'back' ? 'Sau' : 'Trước'}'), subtitle: Text('HFOV ${c['fov']}° · Tiêu cự ${c['focal']} mm'), onTap: () => Navigator.pop(ctx, (c['id'] as num).toInt())),
      ])),
    ])));
    if (id == null || !mounted || paused || busy) return;
    await run(() async {
      await release();
      if (paused || !mounted) return;
      final path = await nativeChannel.invokeMethod<String>('captureLegacy', {'id': id});
      if (path != null && mounted) await processPhoto(XFile(path));
    });
    if (mounted && !paused && !busy && controller == null) {
      final message = status;
      await reopen();
      if (mounted && message.isNotEmpty) setState(() => status = message);
    }
  }

  Future<void> galleryMenu() async {
    final action = await showModalBottomSheet<String>(context: context, builder: (ctx) => SafeArea(child: Column(mainAxisSize: MainAxisSize.min, children: [
      if(android) ListTile(leading: const Icon(Icons.photo_library_outlined), title: const Text('Ảnh đã chụp / hàng đợi'), onTap:()=>Navigator.pop(ctx,'queue')) else ListTile(leading: const Icon(Icons.image_outlined), title: const Text('Xem ảnh vừa chụp'), enabled: lastPhoto != null, onTap: lastPhoto == null ? null : () => Navigator.pop(ctx, 'view')),
      ListTile(leading: const Icon(Icons.photo_library_outlined), title: const Text('Chọn ảnh từ máy'), onTap: () => Navigator.pop(ctx, 'pick')),
    ])));
    if (!mounted) return;
    if(action=='queue') await showQueue();
    if (action == 'view') viewPhoto();
    if (action == 'pick') await externalPhoto(ImageSource.gallery);
  }

  // Android uses the system image-capture intent, not a fake zoom level.
  // Release our camera first, so the external camera can acquire it.
  Future<void> externalPhoto(ImageSource source) async {
    if (busy || paused || !mounted) return;
    await run(() async {
      if (pendingPath != null) {
        status = 'Hãy xử lý ảnh chưa lưu trước.';
        return;
      }
      status = '';
      await release();
      final photo = await picker.pickImage(source: source);
      if (!mounted) return;
      if (photo != null) await processPhoto(photo);
    });
    // If Android has not resumed us yet, the lifecycle observer reopens it.
    if (mounted && !paused && controller == null && !busy) {
      final message = status;
      await reopen();
      if (mounted && message.isNotEmpty && !busy && controller != null) {
        setState(() => status = message);
      }
    }
  }


  void viewPhoto() {
    final bytes = lastPhoto;
    if (bytes == null) return;
    showDialog<void>(context: context, builder: (context) => Dialog.fullscreen(child: Scaffold(
      appBar: AppBar(title: const Text('Ảnh vừa chụp')),
      body: Center(child: InteractiveViewer(child: Image.memory(bytes, fit: BoxFit.contain))),
    )));
  }

  Widget preview() {
    final c = controller;
    if (c == null || !c.value.isInitialized) {
      return Center(child: busy ? const CircularProgressIndicator() : const Text('Bấm quét camera để bắt đầu', textAlign: TextAlign.center));
    }
    return LayoutBuilder(builder:(context,b){
      final landscape=MediaQuery.orientationOf(context)==Orientation.landscape;
      final aspect=landscape?4/3:3/4;
      final w=b.maxWidth, h=b.maxHeight;
      final pw=w/h>aspect?h*aspect:w, ph=pw/aspect;
      final sourceAspect=landscape?c.value.aspectRatio:1/c.value.aspectRatio;
      return Center(child:SizedBox(width:pw,height:ph,child:ClipRect(child:Stack(fit:StackFit.expand,children:[
        FittedBox(fit:BoxFit.cover,child:SizedBox(width:sourceAspect*400,height:400,child:CameraPreview(c))),
        GestureDetector(behavior:HitTestBehavior.translucent,onTapDown:(d)async{if(!ready)return;try{final point=Offset((d.localPosition.dx/pw).clamp(0.0,1.0).toDouble(),(d.localPosition.dy/ph).clamp(0.0,1.0).toDouble());await c.setFocusPoint(point);await c.setExposurePoint(point);}catch(_){}},onScaleStart:(_)=>startZoom=zoom,onScaleUpdate:(d){if(!ready||d.pointerCount<2)return;final target=(startZoom*d.scale).clamp(minZoom,maxZoom).toDouble();setState(()=>zoom=target);},onScaleEnd:(_){if(ready)unawaited(changeZoom(zoom));}),
        if(stamp)Positioned(left:9,right:9,bottom:9,child:IgnorePointer(child:Row(crossAxisAlignment:CrossAxisAlignment.end,children:[Image.asset('assets/dong_hui_logo.png',width:pw*.16),const SizedBox(width:5),Expanded(child:DecoratedBox(decoration:BoxDecoration(color:Colors.black54,borderRadius:BorderRadius.circular(4)),child:Padding(padding:const EdgeInsets.all(6),child:Text([if(project.isNotEmpty)project,if(location.isNotEmpty)location,'${dateText()} · #${count+1}'].join('\n'),maxLines:4,overflow:TextOverflow.ellipsis,style:const TextStyle(color:Colors.white,fontSize:11)))))]))),
      ]))));
    });
  }

  String dateText([DateTime? taken]) {
    final n = taken ?? DateTime.now();
    String two(int v) => v.toString().padLeft(2, '0');
    return '${two(n.day)}/${two(n.month)}/${n.year} ${two(n.hour)}:${two(n.minute)}:${two(n.second)}';
  }

  Future<Uint8List> stampPhoto(Uint8List raw) async {
    final codec = await ui.instantiateImageCodec(raw);
    final image = (await codec.getNextFrame()).image;
    codec.dispose();
    final logoData = await rootBundle.load('assets/dong_hui_logo.png');
    final logoCodec = await ui.instantiateImageCodec(logoData.buffer.asUint8List(logoData.offsetInBytes, logoData.lengthInBytes));
    final logo = (await logoCodec.getNextFrame()).image;
    logoCodec.dispose();
    try {
      final w = image.width.toDouble(), h = image.height.toDouble();
      final unit = (w < h ? w : h) / 720;
      final pad = 16 * unit;
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      canvas.drawImage(image, Offset.zero, Paint());
      final text = [if (project.trim().isNotEmpty) project.trim(), if (location.trim().isNotEmpty) location.trim(), '${dateText()}  |  #$count'].join('\n');
      final maxW = w * .77;
      final painter = TextPainter(text: TextSpan(text: text, style: TextStyle(color: Colors.white, fontSize: 20 * unit, height: 1.3, fontWeight: FontWeight.w600)), textDirection: TextDirection.ltr, maxLines: 5, ellipsis: '…')..layout(maxWidth: maxW - 2 * pad);
      final boxH = painter.height + 2 * pad;
      final left = w - maxW - pad, top = h - boxH - pad;
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(left, top, maxW, boxH), Radius.circular(8 * unit)), Paint()..color = const Color(0xb3000000));
      painter.paint(canvas, Offset(left + pad, top + pad));
      final logoW = w * .16;
      final logoH = logoW * logo.height / logo.width;
      canvas.drawImageRect(logo, Rect.fromLTWH(0, 0, logo.width.toDouble(), logo.height.toDouble()), Rect.fromLTWH(pad, h - logoH - pad, logoW, logoH), Paint()..filterQuality = FilterQuality.medium);
      painter.dispose();
      final picture = recorder.endRecording();
      final rendered = await picture.toImage(image.width, image.height);
      picture.dispose();
      try {
        final data = await rendered.toByteData(format: ui.ImageByteFormat.png);
        if (data == null) throw StateError('Không mã hóa được ảnh');
        return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
      } finally { rendered.dispose(); }
    } finally { image.dispose(); logo.dispose(); }
  }

  Future<void> settings() async {
    final p = TextEditingController(text: project), l = TextEditingController(text: location);
    bool enabled = stamp;
    final result = await showDialog<bool>(context: context, builder: (ctx) => StatefulBuilder(builder: (ctx, update) => AlertDialog(
      title: const Text('Cài đặt dấu ảnh'),
      content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: p, maxLength: 80, decoration: const InputDecoration(labelText: 'Tên công trình')),
        TextField(controller: l, maxLength: 80, decoration: const InputDecoration(labelText: 'Vị trí / khu vực')),
        SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Đóng dấu ảnh'), value: enabled, onChanged: (v) => update(() => enabled = v)),
        const Text('Logo, ngày giờ và STT ảnh. Thông tin nhập được lưu trên thiết bị này.', style: TextStyle(fontSize: 12)),
      ])),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Hủy')), FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Lưu'))],
    )));
    if (mounted && result == true) {
      setState(() { if(project!=p.text){projectId='';drawingId='';pinId='';photoKind='Ảnh hiện trường';} project = p.text; location = l.text; stamp = enabled; });
      try {
        await prefs?.setString('project', project);
        await saveCaptureContext();
        await prefs?.setString('location', location);
        await prefs?.setBool('stamp', stamp);
      } catch (_) { if (mounted) setState(() => status = 'Không lưu được cài đặt vào máy'); }
    }
    p.dispose(); l.dispose();
  }

  String shortLabel(CameraDescription c) => switch (c.lensType) {
    CameraLensType.ultraWide => 'Siêu rộng',
    CameraLensType.telephoto => 'Tele',
    CameraLensType.wide => '1×',
    _ => c.lensDirection == CameraLensDirection.back ? 'Sau #${c.name}' : 'Ngoài #${c.name}',
  };

  Future<void> flip() async {
    final side = selected?.lensDirection == CameraLensDirection.front ? CameraLensDirection.back : CameraLensDirection.front;
    final options = cameras.where((c) => c.lensDirection == side).toList();
    if (options.isNotEmpty) await choose(options.first);
  }

  Future<void> menu(String choice) async {
    switch(choice){case 'settings':await settings();break;case 'scan':await scan();break;case 'diagnostics':await diagnostics();break;case 'native':await legacyMenu();break;case 'system':await externalPhoto(ImageSource.camera);break;case 'identity':await identity();break;}
  }
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(titleSpacing:8,toolbarHeight:50,title:Row(children:[Image.asset('assets/sitecam.png',width:28,height:28),const SizedBox(width:8),const Expanded(child:Text('SITECAM',style:TextStyle(fontWeight:FontWeight.w800,fontSize:17)))]),actions:[
      IconButton(tooltip:'Đèn flash',onPressed:ready?flash:null,icon:Icon(torch?Icons.flash_on:Icons.flash_off)),
      IconButton(tooltip:'Đổi camera',onPressed:busy?null:flip,icon:const Icon(Icons.flip_camera_ios_outlined)),
      PopupMenuButton<String>(tooltip:'Công cụ',onSelected:busy?null:menu,itemBuilder:(ctx)=>[
        const PopupMenuItem(value:'settings',child:Text('Cài đặt dấu ảnh')),const PopupMenuItem(value:'diagnostics',child:Text('Chẩn đoán camera')),const PopupMenuItem(value:'scan',child:Text('Quét lại camera')),
        if(android)const PopupMenuItem(value:'native',child:Text('Camera1 Native')),if(android)const PopupMenuItem(value:'system',child:Text('Camera máy')),if(android)const PopupMenuItem(value:'identity',child:Text('Thông tin đăng ký Xiaomi')),
      ],icon:const Icon(Icons.settings_outlined)),
    ]),
    body:SafeArea(top:false,child:Column(children:[
      if(android)SizedBox(height:36,child:Row(children:[const SizedBox(width:12),const Icon(Icons.business_outlined,size:18),const SizedBox(width:6),Expanded(child:Text(project.isEmpty?'Chọn công trình':project,maxLines:1,overflow:TextOverflow.ellipsis,style:const TextStyle(fontSize:13,fontWeight:FontWeight.w600))),IconButton(tooltip:'Công trình',onPressed:busy?null:showWorkspace,icon:const Icon(Icons.unfold_more,size:19)),if(pinId.isNotEmpty)IconButton(tooltip:'Thoát ghim',onPressed:busy?null:clearPin,icon:const Icon(Icons.location_off_outlined,size:19))])),
      Expanded(child:ColoredBox(color:Colors.black,child:Stack(fit:StackFit.expand,children:[
        Theme(data:ThemeData.dark(),child:preview()),
        if(ready)Positioned(right:8,bottom:56,child:Column(children:[
          for(final c in cameras.where((c)=>c.lensDirection==CameraLensDirection.back&&c.name!=selected?.name))Padding(padding:const EdgeInsets.only(bottom:4),child:FilledButton.tonal(onPressed:()=>choose(c),style:FilledButton.styleFrom(minimumSize:const Size(42,36),padding:const EdgeInsets.symmetric(horizontal:8)),child:Text(shortLabel(c),style:const TextStyle(fontSize:11)))),
          for(final v in [if(minZoom<.99)minZoom,if(minZoom<=1&&maxZoom>=1)1.0,if(maxZoom>=2&&minZoom<=2)2.0]) Padding(padding:const EdgeInsets.only(bottom:4),child:InkWell(onTap:()=>changeZoom(v),child:Container(width:38,height:38,alignment:Alignment.center,decoration:BoxDecoration(shape:BoxShape.circle,color:Colors.black54,border:Border.all(color:(zoom-v).abs()<.05?Colors.white:Colors.transparent,width:2)),child:Text('${v.toStringAsFixed(v==1||v==2?0:1)}×',style:const TextStyle(color:Colors.white,fontSize:12))))),
        ])),
        if(ready)Positioned(top:8,right:10,child:Text('${zoom.toStringAsFixed(1)}×',style:const TextStyle(color:Colors.white,backgroundColor:Colors.black54))),
      ]))),
      if(android)SizedBox(height:26,child:Row(mainAxisAlignment:MainAxisAlignment.center,children:[Text(failures>0?'$failures ảnh lỗi · kiểm tra':waiting>0?'$waiting ảnh đang xử lý':'',style:TextStyle(fontSize:11,color:failures>0?Colors.red:Colors.grey)),if(waiting>0||failures>0)InkWell(onTap:showQueue,child:const Padding(padding:EdgeInsets.symmetric(horizontal:8),child:Icon(Icons.photo_library_outlined,size:16)))])),
      if(status.isNotEmpty)Padding(padding:const EdgeInsets.symmetric(horizontal:10,vertical:2),child:Text(status,maxLines:2,overflow:TextOverflow.ellipsis,style:const TextStyle(fontSize:11))),
      if(pendingPath!=null&&!android)Wrap(children:[TextButton(onPressed:busy?null:()=>run(savePending),child:const Text('Lưu lại')),TextButton(onPressed:busy?null:()=>setState((){pendingPath=null;pendingBytes=null;pendingName=null;}),child:const Text('Bỏ qua'))]),
      Padding(padding:const EdgeInsets.symmetric(horizontal:20,vertical:4),child:Row(mainAxisAlignment:MainAxisAlignment.spaceAround,children:[
        IconButton(tooltip:'Mặt bằng & ghim',onPressed:android&&!busy?showWorkspace:null,icon:const Icon(Icons.map_outlined,size:32)),
        Semantics(button:true,label:'Chụp ảnh',child:InkWell(customBorder:const CircleBorder(),onTap:ready&&pendingPath==null?capture:(!busy&&controller==null?scan:null),child:Container(width:80,height:80,decoration:BoxDecoration(shape:BoxShape.circle,color:Colors.white,border:Border.all(color:ready?const Color(0xff242424):Colors.grey,width:7))))),
        IconButton(tooltip:'Ảnh / thư viện',onPressed:busy?null:galleryMenu,icon:const Icon(Icons.photo_library_outlined,size:30)),
      ])),
      SizedBox(height:41,child:Row(mainAxisAlignment:MainAxisAlignment.spaceEvenly,children:[TextButton(onPressed:busy?null:()=>externalPhoto(ImageSource.gallery),child:const Text('Chọn ảnh',style:TextStyle(fontSize:12,color:Colors.grey))),TextButton(onPressed:ready?capture:null,child:const Text('CHỤP ẢNH',style:TextStyle(fontSize:12,fontWeight:FontWeight.bold,color:Colors.black))),TextButton(onPressed:busy?null:settings,child:const Text('Dấu ảnh',style:TextStyle(fontSize:12,color:Colors.grey)))])),
      Container(width:5,height:5,decoration:const BoxDecoration(shape:BoxShape.circle,color:Colors.black)),const SizedBox(height:5),
    ])),
  );
}
