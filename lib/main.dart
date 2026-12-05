import 'ui_language.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:math' show Random;
import 'dart:ui' as ui;
import 'dart:typed_data';
import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart' show kIsWeb, defaultTargetPlatform, TargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter/services.dart';
import 'package:gal/gal.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:image_picker/image_picker.dart';
import 'workspace.dart';
import 'stamp_style.dart';
import 'stamp_layout.dart';
import 'backup_screen.dart';
import 'capture_number.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if(!kIsWeb&&defaultTargetPlatform==TargetPlatform.android){
    try{final startup=await backupChannel.invokeMapMethod<String,dynamic>('startup');final storage=await SharedPreferences.getInstance();await storage.reload();if(startup?['workspaceSha']!=backupWorkspaceSha(storage))throw StateError('Workspace preference storage mismatch; editing blocked.');}
    catch(e){runApp(MaterialApp(home:Scaffold(body:SafeArea(child:Padding(padding:const EdgeInsets.all(20),child:Column(mainAxisAlignment:MainAxisAlignment.center,children:[const Text('Sitecam — phục hồi dữ liệu / Recovery',style:TextStyle(fontSize:20,fontWeight:FontWeight.bold)),const SizedBox(height:12),Text('$e'),const Text('Không xóa dữ liệu ứng dụng. Buộc dừng Sitecam trong cài đặt Android rồi mở lại. / Do not clear app data. Force stop and reopen.'),const SizedBox(height:12),FilledButton(onPressed:()=>SystemNavigator.pop(),child:const Text('Đóng / Close'))]))))));return;}
  }
  try { final prefs = await SharedPreferences.getInstance(); uiLanguage.value = safeUiLanguage(prefs.getString(uiLanguageKey)); } catch (_) {}
  runApp(const Sitecam());
}

class Sitecam extends StatelessWidget {
  const Sitecam({super.key});
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<String>(valueListenable:uiLanguage,builder:(context,language,child)=>MaterialApp(
    locale:Locale(language),
    supportedLocales:uiLanguages.keys.map((code)=>Locale(code)).toList(),
    localizationsDelegates:GlobalMaterialLocalizations.delegates,
    debugShowCheckedModeBanner: false,
    title: 'Sitecam Flutter',
    theme: ThemeData(useMaterial3: true, colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xff146bb0)), scaffoldBackgroundColor: Colors.white, appBarTheme: const AppBarTheme(backgroundColor: Colors.white, foregroundColor: Color(0xff253746), elevation: 0, surfaceTintColor: Colors.transparent)),
    home: const CameraScreen(),
  ));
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
  double? requestedZoom, queuedZoom;
  Future<void>? zoomTask, focusTask;
  bool fastShutter=false;
  Map<String,dynamic> shutterStats={}, shutterComparison={};
  double get displayZoom => requestedZoom ?? zoom;
  double get sliderMax => maxZoom.clamp(minZoom, 10.0 < minZoom ? minZoom : 10.0).toDouble();
  double get sliderMin => 1.0.clamp(minZoom, sliderMax).toDouble();
  bool busy = false, paused = false, torch = false;
  String status = 'Đang khởi tạo camera…';
  Uint8List? lastPhoto;
  String? pendingPath;
  Map<String,dynamic>? pendingEnqueue;
  int count = 0;
  String project = '', location = '', supervisor = '', nativeReport = '', deepReport = '';
  List<Map<String, dynamic>> legacyCameras = [];
  bool stamp = true, shutterSound=true;
  bool returnToPin=false;
  int? returnPage;
  List<double>? returnTransform;
  int stampMask=StampStyle.all, stampScale=100;
  String stampLang='vi';
  StampLayout stampLayout=StampLayout.defaults;
  Uint8List? stampLogo;
  static const stampLayoutKey='stampLayout718', stampPresetsKey='stampPresets718';
  String quality = 'standard';
  ResolutionPreset get capturePreset => switch(quality){'fast'=>ResolutionPreset.high,'detail'=>ResolutionPreset.ultraHigh,_=>ResolutionPreset.veryHigh};
  double frameAspect(BuildContext context){final a=controller?.value.aspectRatio??4/3;return MediaQuery.orientationOf(context)==Orientation.landscape?a:1/a;}
  Uint8List? pendingBytes;
  String? pendingName;
  Timer? statusTimer;
  Timer? queueTimer;
  Timer? syncTimer;
  Timer? syncDebounce;
  Future<void> autoSync()async{final store=workspace;if(!mounted||paused||workspaceVisible||busy||store==null||store.loadError!=null||jobSummary['recoveryDone']!=true||!store.drive.auto||store.drive.account==null||store.drive.busy||projectId.isEmpty||waiting>0||pendingEnqueue!=null||recentCapture)return;final candidates=store.projects.where((p)=>p['id']==projectId&&p['driveLink']!=null).toList();if(candidates.isEmpty)return;try{await store.drive.sync(candidates.first,store.save,shouldPause:()=>!mounted||paused||workspaceVisible||busy||waiting>0||pendingEnqueue!=null||recentCapture);}catch(e){store.drive.status='Đồng bộ: $e';}}
  LocalWorkspace? workspace;
  String projectId='', drawingId='', pinId='', photoKind='Ảnh hiện trường';
  ({Map<String,dynamic> drawing,Map<String,dynamic> pin,String code})? get activeCapturePin {
    if(pinId.isEmpty)return null;
    for(final p in workspace?.projects??<Map<String,dynamic>>[]){
      if(p['id']!=projectId)continue;
      for(final d in maps(p['drawings'])){
        if(d['id']!=drawingId)continue;
        final pins=maps(d['pins']);
        for(var i=0;i<pins.length;i++)if(pins[i]['id']==pinId){
          final code='${pins[i]['code']??i+1}';
          return (drawing:d,pin:pins[i],code:code);
        }
      }
    }
    return null;
  }
  String get visiblePhotoNumber=>CaptureNumber.next(count,pinCode:activeCapturePin?.code).label;
  Map<String,dynamic> jobSummary={};
  DateTime? lastCaptureAt;
  bool get recentCapture=>lastCaptureAt!=null&&DateTime.now().difference(lastCaptureAt!).inSeconds<5;
  bool readingJobs=false;
  bool workspaceVisible=false;
  double startZoom=1;
  Future<void> refreshJobs() async {
    if(!android||readingJobs||!mounted)return;
    readingJobs=true;
    try{
      final next=await photosChannel.invokeMapMethod<String,dynamic>('summary');
      if(!mounted||next==null||(next['revision']==jobSummary['revision']&&next['recoveryDone']==jobSummary['recoveryDone']&&next['recoveredCount']==jobSummary['recoveredCount']&&next['orphanCount']==jobSummary['orphanCount']&&next['corruptCount']==jobSummary['corruptCount']))return;
      final old=(jobSummary['completed'] as num?)?.toInt()??0;
      final current=(next['completed'] as num?)?.toInt()??0;
      setState((){jobSummary=next;final n=(next['maxCount'] as num?)?.toInt()??0;if(n>count)count=n;});
      if(current>old&&waiting==0){syncDebounce?.cancel();syncDebounce=Timer(const Duration(seconds:6),()=>unawaited(autoSync()));}
    }catch(_){}finally{readingJobs=false;}
  }
  int get waiting => (jobSummary['pending'] as num?)?.toInt()??0;
  int get failures => (jobSummary['errors'] as num?)?.toInt()??0;
  Map<String,dynamic> get latestJob => jobSummary['latest'] is Map ? Map<String,dynamic>.from(jobSummary['latest'] as Map) : {};
  Future<void> showWorkspace({bool afterCapture=false}) async {
    if(!android||workspace==null||busy||workspaceVisible||pendingPath!=null)return;
    if(workspace!.loadError!=null){await showDialog<void>(context:context,builder:(ctx)=>AlertDialog(title:const Text('Workspace recovery'),content:Text(workspace!.loadError!),actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('OK'))]));return;}
    if(workspace!.drive.busy){setState(()=>status='Đang đồng bộ Drive, mở công trình sau khi hoàn tất.');return;}
    workspaceVisible=true;
    await release();
    if(!mounted)return;
    final result=await Navigator.push<Map<String,dynamic>>(context,MaterialPageRoute(builder:(_)=>WorkspaceScreen(store:workspace!,currentId:projectId,currentDrawingId:drawingId,returnPinId:afterCapture?pinId:null,returnPage:afterCapture?((activeCapturePin?.pin['page'] as num?)?.toInt()??returnPage):null,returnTransform:afterCapture?returnTransform:null)));
    workspaceVisible=false;
    if(!mounted)return;
    if(result!=null){returnToPin='${result['pinId']??''}'.isNotEmpty;returnPage=(result['page'] as num?)?.toInt();returnTransform=(result['transform'] as List?)?.map((v)=>(v as num).toDouble()).toList();setState((){projectId='${result['projectId']??''}';project='${result['project']??''}';drawingId='${result['drawingId']??''}';pinId='${result['pinId']??''}';photoKind='${result['kind']??'Ảnh hiện trường'}';});await prefs?.setString('project',project);await prefs?.setString('location',location);await saveCaptureContext();}
    if(result==null&&afterCapture){returnToPin=false;returnPage=null;returnTransform=null;setState((){pinId='';photoKind='Ảnh hiện trường';});await saveCaptureContext();}
    if(result==null){for(final p in workspace!.projects){if(p['id']==projectId&&project!=p['name']){setState(()=>project='${p['name']}');await prefs?.setString('project',project);break;}}}
    if(!paused&&!busy&&controller==null)await reopen();
    unawaited(autoSync());
  }
  Future<void> showDrive() async {
    final store=workspace;
    if(!android||store==null||busy||workspaceVisible||store.drive.busy)return;
    final projects=store.projects;
    if(projects.isEmpty){await showWorkspace();return;}
    final matches=projects.where((p)=>p['id']==projectId).toList();
    final target=matches.isNotEmpty?matches.first:projects.first;
    workspaceVisible=true;await release();if(!mounted)return;
    final result=await Navigator.push<Map<String,dynamic>>(context,MaterialPageRoute(builder:(_)=>DrivePanel(store:store,project:target)));
    workspaceVisible=false;if(!mounted)return;
    if(result!=null){setState((){final id='${result['projectId']??''}';if(projectId!=id){returnToPin=false;returnPage=null;returnTransform=null;drawingId='';pinId='';photoKind='Ảnh hiện trường';}projectId=id;project='${result['project']??''}';});await prefs?.setString('project',project);await saveCaptureContext();}
    if(!paused&&!busy&&controller==null)await reopen();unawaited(autoSync());
  }
  Future<void> saveCaptureContext() async {await prefs?.setString('projectId',projectId);await prefs?.setString('drawingId',drawingId);await prefs?.setString('pinId',pinId);await prefs?.setString('photoKind',photoKind);await prefs?.setString('location',location);}
  Future<void> clearPin()async{returnToPin=false;returnPage=null;returnTransform=null;setState((){pinId='';drawingId='';photoKind='Ảnh hiện trường';});await saveCaptureContext();}
  Future<void> showQueue() async {if(!android||busy)return;await Navigator.push(context,MaterialPageRoute(builder:(_)=>const PhotoQueue()));await refreshJobs();}
  Future<void> identity() async {
    try{final data=await photosChannel.invokeMapMethod<String,dynamic>('identity');if(!mounted)return;final text='Package: ${data?['package']}\nSHA-1: ${(data?['sha1'] as List?)?.join('\n')??''}\nSHA-256: ${(data?['sha256'] as List?)?.join('\n')??''}';await showDialog<void>(context:context,builder:(ctx)=>AlertDialog(title:const UiText('Thông tin đăng ký Xiaomi'),content:SelectableText(text),actions:[TextButton(onPressed:()async{await Clipboard.setData(ClipboardData(text:text));if(ctx.mounted)Navigator.pop(ctx);},child:const UiText('Sao chép')),TextButton(onPressed:()=>Navigator.pop(ctx),child:const UiText('Đóng'))]));}catch(e){if(mounted)setState(()=>status='$e');}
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
        supervisor = prefs?.getString('supervisor76') ?? '';
        stamp = prefs?.getBool('stamp') ?? true;
        shutterSound=prefs?.getBool('shutterSound831')??true;
        stampMask=StampStyle.safeMask(prefs?.getInt('stampMask715')??StampStyle.all);
        stampScale=StampStyle.safeScale(prefs?.getInt('stampScale715')??100);
        stampLang=StampStyle.safeLanguage(prefs?.getString('stampLang715')??'vi');
        stampLayout=StampLayout.decode(prefs?.getString(stampLayoutKey));
        quality=prefs?.getString('photoQuality77')??'standard';
        fastShutter=prefs?.getBool('adaptiveShutter711')??false;
        if(!['fast','standard','detail'].contains(quality))quality='standard';
        count = prefs?.getInt('count') ?? 0;
        projectId=prefs?.getString('projectId')??'';
        drawingId=prefs?.getString('drawingId')??'';pinId=prefs?.getString('pinId')??'';photoKind=prefs?.getString('photoKind')??'Ảnh hiện trường';
        if(android&&prefs!=null){workspace=LocalWorkspace(prefs!);workspace!.load();returnToPin=pinId.isNotEmpty;
          if(prefs!.getBool('manualArea832')!=true&&pinId.isNotEmpty){for(final p in workspace!.projects.where((p)=>p['id']==projectId)){for(final d in maps(p['drawings']).where((d)=>d['id']==drawingId)){final pins=maps(d['pins']);final i=pins.indexWhere((p)=>p['id']==pinId);if(i>=0){final pin=pins[i];final legacy="${d['name']} · Trang ${(pin['page'] as num).toInt()+1} · Ghim ${pin['code']??i+1}";if(location==legacy)location='';}}}}}
      });
    } catch (_) { /* settings are optional */ }
    if (mounted && android) {
      try{await prefs?.setString('location',location);await prefs?.setBool('manualArea832',true);}catch(_){}
      if(stampLayout.logoId.isNotEmpty){
        try {final bytes=await photosChannel.invokeMethod<Uint8List>('readStampLogo',{'id':stampLayout.logoId});if(mounted)setState(()=>stampLogo=bytes);}
        catch (_) {if(mounted)setState(()=>status=tr('Không đọc được logo đã lưu'));}
      }
      await applyFastShutter(fastShutter);
      await refreshJobs();
      if(workspace!=null){unawaited(workspace!.drive.restore());syncTimer=Timer.periodic(const Duration(seconds:30),(_)=>unawaited(autoSync()));}
      if(mounted){final n=(jobSummary['maxCount'] as num?)?.toInt()??0;if(n>count)count=n;}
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
    queuedZoom=null;
    await zoomTask;
    await focusTask;
    requestedZoom=null;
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
      await zoomTask;
      await focusTask;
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
    final next = CameraController(camera, capturePreset, enableAudio: false);
    try {
      await next.initialize();
      if (!mounted || paused) { await next.dispose(); return; }
      controller = next;
      // The old interface shows flash OFF at startup: explicitly match hardware state.
      if(android){try{await next.setFlashMode(FlashMode.off);}catch(_){} }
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
    return '${tr(side)} · ${tr(lens)} · #${cameras.indexOf(c) + 1}';
  }

  Future<void> changeZoom(double value) {
    final c=controller;
    if(!ready||c==null)return Future.value();
    final target=value.clamp(minZoom,sliderMax).toDouble();
    setState((){requestedZoom=target;queuedZoom=target;});
    return zoomTask ??= drainZoom(c);
  }
  Future<void> drainZoom(CameraController c) async {
    // Yield once so zoomTask is assigned before the drain can complete.
    await Future<void>.delayed(Duration.zero);
    try{
      while(identical(c,controller)&&queuedZoom!=null){
        final target=queuedZoom!;queuedZoom=null;
        await c.setZoomLevel(target);
        if(identical(c,controller))zoom=target;
      }
    }catch(e){queuedZoom=null;if(mounted&&identical(c,controller))status='Không chỉnh được zoom: $e';}
    finally{requestedZoom=null;zoomTask=null;if(mounted)setState((){});}
  }

  Future<void> applyFastShutter(bool enabled) async {
    if(!android)return;
    try{
      shutterStats=await nativeChannel.invokeMapMethod<String,dynamic>('setFastShutter',{'enabled':enabled})??{};
      fastShutter=shutterStats['enabled']==true;
    }catch(_){fastShutter=false;shutterStats={};}
  }

  Future<void> focusAt(CameraController c,Offset point) async {
    if(!ready||!identical(c,controller)||focusTask!=null)return;
    final task=(()async{
      try{await c.setFocusPoint(point);if(identical(c,controller))await c.setExposurePoint(point);}catch(_){}
    })();
    focusTask=task;
    try{await task;}finally{if(identical(focusTask,task))focusTask=null;}
  }

  Future<void> flash() => run(() async {
    final c=controller;if(c==null)return;
    try{await c.setFlashMode(torch ? FlashMode.off : FlashMode.torch);torch=!torch;status='';}
    catch(_){status='Camera này không hỗ trợ đèn flash liên tục.';}
  });

  Widget zoomBar(){
    final lo=sliderMin,hi=sliderMax;
    return Padding(padding:const EdgeInsets.fromLTRB(10,2,10,0),child:Row(children:[
      IconButton(tooltip:tr('Về 1×'),onPressed:ready?()=>changeZoom(1):null,icon:const Icon(Icons.zoom_out,color:Color(0xff365c75),size:21)),
      Expanded(child:SliderTheme(data:SliderTheme.of(context).copyWith(trackHeight:3,thumbShape:const RoundSliderThumbShape(enabledThumbRadius:8),overlayShape:const RoundSliderOverlayShape(overlayRadius:15)),child:Slider(min:lo,max:hi>lo?hi:lo+1,value:displayZoom.clamp(lo,hi).toDouble(),onChanged:ready&&hi>lo?(v)=>changeZoom(v):null))),
      SizedBox(width:55,child:Text('${displayZoom.toStringAsFixed(1)}×',textAlign:TextAlign.right,style:const TextStyle(fontSize:13,fontWeight:FontWeight.w700))),
      IconButton(tooltip:tr('Zoom tối đa'),onPressed:ready&&hi>lo?()=>changeZoom(hi):null,icon:const Icon(Icons.zoom_in,color:Color(0xff365c75),size:21)),
    ]));
  }

  Future<void> capture() async {
    bool accepted=false;
    await run(() async {
    if (pendingPath != null) { status = 'Hãy lưu lại ảnh chưa lưu hoặc bỏ qua trước khi chụp tiếp.'; return; }
    if(android&&jobSummary['recoveryDone']!=true){status='Đang kiểm tra phục hồi ảnh. Thử lại sau.';return;}
    if(android&&waiting>=20){status='Hàng đợi đầy (20 ảnh). Mở ảnh để kiểm tra.';return;}
    if(pinId.isNotEmpty&&workspace?.drive.busy==true){status='Đang đồng bộ. Chờ hoàn tất trước khi chụp từ ghim.';return;}
    if(pinId.isNotEmpty&&activeCapturePin==null){status='Không tìm thấy ghim. Chọn lại vị trí trên mặt bằng.';return;}
    final taken=DateTime.now();lastCaptureAt=taken;
    final watch=Stopwatch()..start();
    final photo = await controller!.takePicture();
    final elapsed=watch.elapsedMilliseconds;
    if(android&&shutterSound)unawaited(playShutter());
    await processPhoto(photo,taken: taken,captureMs:elapsed,ownedCapture:true);
    accepted=android&&pendingPath==null&&pendingEnqueue==null;
    });
    if(accepted&&returnToPin&&pinId.isNotEmpty&&mounted&&!paused)await showWorkspace(afterCapture:true);
  }
  Future<void> playShutter() async {try{await nativeChannel.invokeMethod<void>('playShutter831');}catch(_){}}
  Future<void> retryPhoto() async {
    final fromPin=returnToPin&&pinId.isNotEmpty&&pendingEnqueue!=null;
    await run(android?enqueueAndroid:savePending);
    if(fromPin&&pendingPath==null&&pendingEnqueue==null&&mounted&&!paused)await showWorkspace(afterCapture:true);
  }

  String captureId(){
    final r=Random.secure();final hex=List.generate(16,(_)=>r.nextInt(256).toRadixString(16).padLeft(2,'0')).join();
    return '${hex.substring(0,8)}-${hex.substring(8,12)}-${hex.substring(12,16)}-${hex.substring(16,20)}-${hex.substring(20)}';
  }

  Future<void> processPhoto(XFile photo,{DateTime? taken,int? captureMs,bool ownedCapture=false}) async {
    if(android){
      final pin=activeCapturePin;
      if(pinId.isNotEmpty&&pin==null){status='Không tìm thấy ghim. Chọn lại vị trí trên mặt bằng.';return;}
      final number=CaptureNumber.next(count,pinCode:pin?.code);
      final mapInfo=<String,dynamic>{};
      if(stamp&&pin!=null){mapInfo.addAll({'mapPage':pin.pin['page'],'mapPdf':pin.drawing['pdf']==true,'mapDxf':pin.drawing['dxf']==true,'mapX':pin.pin['x'],'mapY':pin.pin['y']});}
      pendingEnqueue={'requestId':captureId(),'path':photo.path,'project':project,'location':location,'supervisor':supervisor,'time':dateText(taken),'count':number.count,'stampNumber':number.label,'captureSequence':number.sequence,'projectId':projectId,'drawingId':drawingId,'pinId':pinId,'kind':photoKind,'stamp':stamp,'stampMask':stampMask,'stampScale':stampScale,'stampLang':stampLang,'stampLayout718':stampLayout.encode(),'quality':quality,'captureMs':captureMs,if(captureMs!=null)'capturePolicy':quality=='fast'&&fastShutter?'adaptive':'normal','ownedCapture':ownedCapture,...mapInfo};
      pendingPath=photo.path;
      await enqueueAndroid();return;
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

  Future<void> enqueueAndroid() async {
    final data=pendingEnqueue;if(data==null)return;
    try{
      final id=await photosChannel.invokeMethod<String>('enqueue',data);
      if(id==null)throw StateError('Không ghi được ảnh gốc');
      final n=(data['captureSequence']??data['count']) as int;if(n>count)count=n;pendingPath=null;pendingEnqueue=null;
      // Count is already persisted in the native journal, so preferences need not block the next shot.
      unawaited(persistCount());
      lastCaptureAt=DateTime.now();status='';unawaited(refreshJobs());
    }catch(e){status='Chưa nhận được ảnh: $e. Bấm Lưu lại.';unawaited(refreshJobs());}
  }
  Future<void> persistCount() async {try{await prefs?.setInt('count',count);}catch(_){}}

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

  Map<String,dynamic> performanceMetrics={};
  String trialMetrics(String key){
    final m=shutterComparison[key];
    if(m is! Map)return '—';
    return '${m['samples']??0} ảnh · p50 ${m['captureP50']??"—"} / p90 ${m['captureP90']??"—"} ms';
  }
  String report() => [
    'Sitecam Flutter 8.3.3',
    if(android) 'Phục hồi ảnh: ${jobSummary["recoveryDone"]==true?"hoàn tất":"đang kiểm tra"} · đã phục hồi ${jobSummary["recoveredCount"]??0} · thư mục thiếu nhật ký ${jobSummary["orphanCount"]??0} · nhật ký hỏng ${jobSummary["corruptCount"]??0}',
    if(workspace?.loadError!=null) 'Workspace: ${workspace!.loadError}',
    if(android) 'Màn trập thích ứng (chỉ Siêu nhanh): ${fastShutter?"Bật":"Tắt"} · chọn nhánh nhanh ${shutterStats["direct"]??0} / thường ${shutterStats["normal"]??0} · gần nhất ${shutterStats["last"]??"—"}',
    if(android&&shutterComparison.isNotEmpty) 'So sánh Siêu nhanh (ảnh V7.11): tắt ${trialMetrics("normal")} · bật ${trialMetrics("adaptive")} ',
    'Chất lượng: $quality | Preview: ${controller?.value.previewSize} | Zoom: $zoom',
    if(latestJob.isNotEmpty) 'Ảnh gần nhất: nguồn ${latestJob['rawWidth']}×${latestJob['rawHeight']} / xuất ${latestJob['outWidth']}×${latestJob['outHeight']}',
    if(latestJob.isNotEmpty) 'Thời gian (ms): camera ${latestJob['captureMs']??"—"} · nhận ảnh ${latestJob['stageMs']??"—"} · đóng dấu ${latestJob['renderMs']??"—"} · xử lý/lưu ${latestJob['processMs']??"—"}',
    if(latestJob.isNotEmpty) 'Ghi ảnh gốc: ${latestJob['stageMode']??"—"} · chờ xử lý ${latestJob['queueWaitMs']??"—"} ms',
    if(performanceMetrics.isNotEmpty) 'Mẫu gần nhất ($quality): ${performanceMetrics["samples"]} ảnh · camera p50 ${performanceMetrics["captureP50"]??"—"} ms / p90 ${performanceMetrics["captureP90"]??"—"} ms · nhận ảnh p50 ${performanceMetrics["stageP50"]??"—"} ms · xử lý p50 ${performanceMetrics["processP50"]??"—"} ms',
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
      try { performanceMetrics=await photosChannel.invokeMapMethod<String,dynamic>('metrics',{'quality':quality})??{}; }catch(_){performanceMetrics={};}
      try { shutterStats=await nativeChannel.invokeMapMethod<String,dynamic>('fastShutterStats')??{}; }catch(_){shutterStats={};}
      try { shutterComparison=await photosChannel.invokeMapMethod<String,dynamic>('metricsCompare')??{}; }catch(_){shutterComparison={};}
      try { nativeReport = await nativeChannel.invokeMethod<String>('scan') ?? ''; }
      catch (e) { nativeReport = 'Native scan error: $e'; }
    }
    if (!mounted) return;
    showDialog<void>(context: context, builder: (context) => AlertDialog(
      title: const UiText('Chẩn đoán ống kính'),
      content: SizedBox(width: 520, child: SingleChildScrollView(child: SelectableText(report(), style: const TextStyle(fontSize: 13)))),
      actions: [if (android) TextButton(onPressed: () { Navigator.pop(context); nativeTest(); }, child: const UiText('Quét chuyên sâu')), TextButton(onPressed: () async { await Clipboard.setData(ClipboardData(text: report())); if (context.mounted) Navigator.pop(context); }, child: const UiText('Sao chép')), TextButton(onPressed: () => Navigator.pop(context), child: const UiText('Đóng'))],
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
      const ListTile(title: UiText('Chọn camera native Camera1'), subtitle: UiText('Góc nhìn do driver báo; chưa xác nhận là camera siêu rộng.')),
      Flexible(child: ListView(shrinkWrap: true, children: [
        for (final c in legacyCameras) ListTile(leading: const Icon(Icons.camera_alt_outlined), title: Text('Camera1 #${c['id']} · ${c['side'] == 'back' ? 'Sau' : 'Trước'}'), subtitle: Text('HFOV ${c['fov']}° · Tiêu cự ${c['focal']} mm'), onTap: () => Navigator.pop(ctx, (c['id'] as num).toInt())),
      ])),
    ])));
    if (id == null || !mounted || paused || busy) return;
    bool accepted=false;
    await run(() async {
      if(pinId.isNotEmpty&&(activeCapturePin==null||workspace?.drive.busy==true)){status='Kiểm tra ghim hoặc chờ đồng bộ trước khi chụp.';return;}
      await release();
      if (paused || !mounted) return;
      final path = await nativeChannel.invokeMethod<String>('captureLegacy', {'id': id});
      if (path != null && mounted){if(shutterSound)unawaited(playShutter());await processPhoto(XFile(path));accepted=pendingPath==null&&pendingEnqueue==null;}
    });
    if(accepted&&returnToPin&&pinId.isNotEmpty&&mounted&&!paused){await showWorkspace(afterCapture:true);return;}
    if (mounted && !paused && !busy && controller == null) {
      final message = status;
      await reopen();
      if (mounted && message.isNotEmpty) setState(() => status = message);
    }
  }

  Future<void> galleryMenu() async {
    final action = await showModalBottomSheet<String>(context: context, builder: (ctx) => SafeArea(child: Column(mainAxisSize: MainAxisSize.min, children: [
      if(android) ListTile(leading: const Icon(Icons.photo_library_outlined), title: const UiText('Ảnh đã chụp / hàng đợi'), onTap:()=>Navigator.pop(ctx,'queue')) else ListTile(leading: const Icon(Icons.image_outlined), title: const UiText('Xem ảnh vừa chụp'), enabled: lastPhoto != null, onTap: lastPhoto == null ? null : () => Navigator.pop(ctx, 'view')),
      ListTile(leading: const Icon(Icons.photo_library_outlined), title: const UiText('Chọn ảnh từ máy'), onTap: () => Navigator.pop(ctx, 'pick')),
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
    bool accepted=false;
    await run(() async {
      if (pendingPath != null) {
        status = 'Hãy xử lý ảnh chưa lưu trước.';
        return;
      }
      if(pinId.isNotEmpty&&(activeCapturePin==null||workspace?.drive.busy==true)){status='Kiểm tra ghim hoặc chờ đồng bộ trước khi chọn ảnh.';return;}
      status = '';
      await release();
      final photo = await picker.pickImage(source: source);
      if (!mounted) return;
      if (photo != null){if(android&&source==ImageSource.camera&&shutterSound)unawaited(playShutter());await processPhoto(photo);accepted=android&&pendingPath==null&&pendingEnqueue==null;}
    });
    if(accepted&&returnToPin&&pinId.isNotEmpty&&mounted&&!paused){await showWorkspace(afterCapture:true);return;}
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
      appBar: AppBar(title: const UiText('Ảnh vừa chụp')),
      body: Center(child: InteractiveViewer(child: Image.memory(bytes, fit: BoxFit.contain))),
    )));
  }

  Widget preview() {
    final c = controller;
    if (c == null || !c.value.isInitialized) {
      return Center(child: busy ? const CircularProgressIndicator() : const UiText('Bấm quét camera để bắt đầu', textAlign: TextAlign.center));
    }
    return LayoutBuilder(builder:(context,b){
      final landscape=MediaQuery.orientationOf(context)==Orientation.landscape;
      final aspect=frameAspect(context);
      final w=b.maxWidth, h=b.maxHeight;
      final pw=w/h>aspect?h*aspect:w, ph=pw/aspect;
      final sourceAspect=landscape?c.value.aspectRatio:1/c.value.aspectRatio;
      return Center(child:SizedBox(width:pw,height:ph,child:ClipRect(child:Stack(fit:StackFit.expand,children:[
        FittedBox(fit:BoxFit.contain,child:SizedBox(width:sourceAspect*400,height:400,child:CameraPreview(c))),
        GestureDetector(behavior:HitTestBehavior.translucent,onTapUp:(d){final point=Offset((d.localPosition.dx/pw).clamp(0.0,1.0).toDouble(),(d.localPosition.dy/ph).clamp(0.0,1.0).toDouble());unawaited(focusAt(c,point));},onScaleStart:(_)=>startZoom=displayZoom,onScaleUpdate:(d){if(!ready||d.pointerCount<2)return;unawaited(changeZoom(startZoom*d.scale));}),
        if(stamp&&android) stampOverlay(pw,ph,stampLayout,stampLogo,onOpen:busy?null:quickStampSettings),
        if(stamp&&!android) ...[
          Positioned(right:10,top:10,child:IgnorePointer(child:Container(padding:const EdgeInsets.symmetric(horizontal:14,vertical:5),decoration:BoxDecoration(color:const Color(0xffe0000a),borderRadius:BorderRadius.circular(8)),child:Text('${count+1}',style:const TextStyle(color:Colors.white,fontSize:28,fontWeight:FontWeight.w700))))),
          Positioned(left:0,right:0,bottom:4,child:GestureDetector(onTap:busy?null:settings,child:oldStamp(pw,StampLayout.defaults,null))),
        ],

      ]))));
    });
  }

  String dateText([DateTime? taken]) {
    final n = taken ?? DateTime.now();
    String two(int v) => v.toString().padLeft(2, '0');
    return '${n.year}.${two(n.month)}.${two(n.day)} ${two(n.hour)}:${two(n.minute)}';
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
    final p = TextEditingController(text: project), l = TextEditingController(text: location), u=TextEditingController(text:supervisor);
    bool enabled = stamp;
    String chosenQuality=quality;
    bool adaptive=fastShutter, sound=shutterSound;
    int chosenMask=stampMask, chosenScale=stampScale;
    String chosenLang=stampLang;
    TransitionRoute<dynamic>? settingsRoute;
    final result = await showDialog<bool>(context: context, builder: (ctx) {settingsRoute=ModalRoute.of(ctx);return StatefulBuilder(builder: (ctx, update) => AlertDialog(
      title: const UiText('Cài đặt dấu ảnh'),
      content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: p, readOnly:projectId.isNotEmpty, maxLength: 80, decoration: InputDecoration(labelText:tr('Tên công trình'))),
        TextField(controller: l, maxLength: 80, decoration: InputDecoration(labelText:tr('Khu vực thi công'))),
        TextField(controller: u,maxLength:80,decoration:InputDecoration(labelText:tr('Người giám sát'))),
        DropdownButtonFormField<String>(initialValue:chosenQuality,isExpanded:true,decoration:InputDecoration(labelText:tr('Chất lượng ảnh')),items:const [DropdownMenuItem(value:'fast',child:UiText('Siêu nhanh · 1280 × 960')),DropdownMenuItem(value:'standard',child:UiText('Tiêu chuẩn · 1920 × 1440')),DropdownMenuItem(value:'detail',child:UiText('Chi tiết · 3840 × 2880'))],onChanged:(v){if(v!=null)update(()=>chosenQuality=v);}),
        const UiText('Kích thước mục tiêu; ưu tiên 4:3, không cắt ảnh nguồn.',style:TextStyle(fontSize:12)),
        if(android)SwitchListTile(contentPadding:EdgeInsets.zero,title:const UiText('Màn trập thích ứng (thử nghiệm)'),subtitle:const UiText('Chỉ chế độ Siêu nhanh. Dùng kết quả nét và sáng mới nhất nếu ổn định; còn lại chụp thường.'),value:adaptive,onChanged:(v)=>update(()=>adaptive=v)),
        if(android)SwitchListTile(contentPadding:EdgeInsets.zero,title:const UiText('Tiếng chụp ảnh'),value:sound,onChanged:(v)=>update(()=>sound=v)),
        SwitchListTile(contentPadding: EdgeInsets.zero, title: const UiText('Đóng dấu ảnh'), value: enabled, onChanged: (v) => update(() => enabled = v)),
        if(android&&enabled)...[
          DropdownButtonFormField<String>(initialValue:chosenLang,decoration:InputDecoration(labelText:tr('Ngôn ngữ dấu ảnh')),items:StampStyle.languages.entries.map((e)=>DropdownMenuItem(value:e.key,child:Text(e.value))).toList(),onChanged:(v){if(v!=null)update(()=>chosenLang=v);}),
          const SizedBox(height:8),Row(children:[const UiText('Kích thước dấu'),const Spacer(),Text('$chosenScale%')]),
          Slider(min:70,max:120,divisions:10,value:chosenScale.toDouble(),label:'$chosenScale%',onChanged:(v)=>update(()=>chosenScale=v.round())),
          for(final field in StampStyle.fields.entries)CheckboxListTile(dense:true,contentPadding:EdgeInsets.zero,title:UiText(field.value),value:StampStyle.has(chosenMask,field.key),onChanged:(v)=>update(()=>chosenMask=v==true?chosenMask|field.key:chosenMask&~field.key)),
          TextButton(onPressed:()=>update((){chosenMask=StampStyle.all;chosenScale=100;chosenLang='vi';}),child:const UiText('Khôi phục mặc định')),
          const UiText('Mặt bằng chỉ xuất hiện trên ảnh đã lưu khi chụp từ ghim. Tắt một trường chỉ ẩn dấu, không xóa dữ liệu công trình.',style:TextStyle(fontSize:12)),
        ],
        const UiText('Thông tin nhập được lưu trên thiết bị này.', style: TextStyle(fontSize: 12)),
      ])),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const UiText('Hủy')), FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const UiText('Lưu'))],
    ));});
    await settingsRoute?.completed;
    if (mounted && result == true) {
      final changeQuality=quality!=chosenQuality;
      setState((){quality=chosenQuality;shutterSound=sound;});
      await prefs?.setBool('shutterSound831',sound);
      setState(() { if(project!=p.text){returnToPin=false;returnPage=null;returnTransform=null;projectId='';drawingId='';pinId='';photoKind='Ảnh hiện trường';} project = p.text; location = l.text; supervisor=u.text; stamp = enabled; if(android){stampMask=chosenMask;stampScale=chosenScale;stampLang=chosenLang;} });
      try {
        await prefs?.setString('project', project);
        await saveCaptureContext();
        await prefs?.setString('location', location);
        await prefs?.setBool('stamp', stamp);
        if(android){await prefs?.setInt('stampMask715',stampMask);await prefs?.setInt('stampScale715',stampScale);await prefs?.setString('stampLang715',stampLang);}
        await prefs?.setString('supervisor76',supervisor);
        await prefs?.setString('photoQuality77',quality);
        if(android){await applyFastShutter(adaptive);await prefs?.setBool('adaptiveShutter711',fastShutter);if(mounted)setState((){if(adaptive&&!fastShutter)status='Chưa bật được màn trập thích ứng; dùng chế độ thường.';});}
        if(changeQuality&&selected!=null&&!busy)await choose(selected!);
      } catch (_) { if (mounted) setState(() => status = 'Không lưu được cài đặt vào máy'); }
    }
    p.dispose(); l.dispose(); u.dispose();
  }

  String shortLabel(CameraDescription c) => switch (c.lensType) {
    CameraLensType.ultraWide => tr('Siêu rộng'),
    CameraLensType.telephoto => 'Tele',
    CameraLensType.wide => '1×',
    _ => c.lensDirection == CameraLensDirection.back ? '${tr('Sau')} #${c.name}' : '${tr('Ngoài')} #${c.name}',
  };

  Future<void> flip() async {
    final side = selected?.lensDirection == CameraLensDirection.front ? CameraLensDirection.back : CameraLensDirection.front;
    final options = cameras.where((c) => c.lensDirection == side).toList();
    if (options.isNotEmpty) await choose(options.first);
  }

  Future<void> chooseUiLanguage() async {
    final code = await showDialog<String>(context:context,builder:(ctx)=>AlertDialog(
      title:const UiText('Chọn ngôn ngữ'),
      content:Column(mainAxisSize:MainAxisSize.min,children:[for(final item in uiLanguages.entries)
        ListTile(title:Text(item.value),trailing:uiLanguage.value==item.key?const Icon(Icons.check):null,onTap:()=>Navigator.pop(ctx,item.key))]),
      actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const UiText('Hủy'))],
    ));
    if(code==null||!mounted)return;
    try { final storage=await SharedPreferences.getInstance(); if(!await storage.setString(uiLanguageKey,code))throw StateError('settings'); }
    catch (_) { if(mounted)setState(()=>status='Không lưu được cài đặt vào máy');return; }
    if(!mounted)return;
    uiLanguage.value=code;
    setState((){});
  }

  Future<void> showBackup() async {
    if(!android||busy||workspaceVisible||!mounted)return;
    if(workspace==null||workspace!.drive.busy||pendingPath!=null||pendingEnqueue!=null){setState(()=>status='Hoàn tất lưu ảnh hoặc đồng bộ trước khi sao lưu.');return;}
    workspaceVisible=true;
    if(mounted)setState((){});
    await release();
    if(!mounted)return;
    await Navigator.push<void>(context,MaterialPageRoute(builder:(_)=>const BackupScreen()));
    workspaceVisible=false;
    if(mounted){setState((){});await refreshJobs();if(!paused&&!busy&&controller==null)await reopen();}
  }
  Future<void> menu(String choice) async {
    switch(choice){case 'backup':await showBackup();break;case 'language':await chooseUiLanguage();break;case 'stampQuick':await quickStampSettings();break;case 'settings':await settings();break;case 'stampAdvanced':await advancedStampSettings();break;case 'stampPresets':await quickStampPresets();break;case 'scan':await scan();break;case 'diagnostics':await diagnostics();break;case 'native':await legacyMenu();break;case 'system':await externalPhoto(ImageSource.camera);break;case 'identity':await identity();break;}
  }
  Widget oldStamp(double width,StampLayout style,Uint8List? logoBytes,{int? maskOverride,int? scaleOverride,String? langOverride}) {
    final mask=maskOverride??(android?stampMask:StampStyle.all);
    final scale=(scaleOverride??(android?stampScale:100))/100;
    final effectiveLang=langOverride??(android?stampLang:'vi');
    final labels=StampStyle.labels(effectiveLang),extra=StampLayout.extraLabels(effectiveLang);
    final size=width/28*scale*style.textScale;
    final headerW=width*.58*style.widthScale, headerH=width*.09*scale*style.logoScale;
    final pad=width*.018;
    bool has(int bit)=>StampStyle.has(mask,bit);
    Widget line(String label,String value)=>SizedBox(height:size*1.34,child:Text('$label: $value',maxLines:1,overflow:TextOverflow.ellipsis,style:TextStyle(fontSize:size,color:style.bodyOpacity>=.5?Colors.black:Colors.white,fontWeight:FontWeight.w700,shadows:style.bodyOpacity>=.5?const []:const [Shadow(color:Colors.black,offset:Offset(1,1),blurRadius:2),Shadow(color:Colors.black,offset:Offset(-1,-1),blurRadius:2)])));
    return Column(crossAxisAlignment:CrossAxisAlignment.start,mainAxisSize:MainAxisSize.min,children:[
      if(has(StampStyle.logo)||has(StampStyle.project))Container(width:has(StampStyle.project)?headerW:headerH,height:headerH,decoration:BoxDecoration(gradient:LinearGradient(colors:[style.header,style.bodyOpacity>0?style.header:style.header.withValues(alpha:0)])),child:Row(children:[if(has(StampStyle.logo))Container(color:Colors.white,width:headerH,child:logoBytes!=null?Image.memory(logoBytes,fit:BoxFit.contain,gaplessPlayback:true):style.logoId.isEmpty?Image.asset('assets/dong_hui_logo.png',fit:BoxFit.contain):const Icon(Icons.broken_image_outlined)),if(has(StampStyle.project))... [SizedBox(width:pad),Expanded(child:Text(project.isEmpty?labels[0]:project,maxLines:1,overflow:TextOverflow.ellipsis,style:TextStyle(color:Colors.white,fontSize:size*1.15,fontWeight:FontWeight.w700)))]])),
      if(has(StampStyle.location)||has(StampStyle.supervisor)||has(StampStyle.time)||style.extraLines>0)Container(width:style.bodyOpacity>0?headerW:null,color:Colors.white.withValues(alpha:style.bodyOpacity),padding:EdgeInsets.fromLTRB(pad,pad,pad,0),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[if(has(StampStyle.location))line(labels[1],location),if(style.showContent)line(extra[0],style.content),if(style.showResponsible)line(extra[1],style.responsible),if(has(StampStyle.supervisor))line(labels[2],supervisor),if(style.showRemark)line(extra[2],style.remark),if(has(StampStyle.time))line(labels[3],dateText())]))
    ]);
  }

  // Overlay uses the same relative anchors as Kotlin. The editor map is only a sample.
  Widget stampOverlay(double w,double h,StampLayout style,Uint8List? logoBytes,{VoidCallback? onOpen,void Function(Map<String,dynamic>)? onDrag,bool sampleMap=false,int? maskOverride,int? scaleOverride,String? langOverride}){
    final mask=maskOverride??stampMask,scale=(scaleOverride??stampScale)/100;
    bool has(int bit)=>StampStyle.has(mask,bit);
    final p=w*.018, font=w/28*scale*style.textScale;
    final headerH=has(StampStyle.logo)||has(StampStyle.project)?w*.09*scale*style.logoScale:0.0;
    final lines=[StampStyle.location,StampStyle.supervisor,StampStyle.time].where(has).length+style.extraLines;
    final blockH=headerH+font*1.34*lines+p*2;
    final x=w*(1-.58*style.widthScale)*style.x;
    double anchor(double start,double end,double f)=>start+(end-start).clamp(0.0,double.infinity).toDouble()*f;
    final top=anchor(p,h-blockH,style.y);
    final badge=visiblePhotoNumber,badgeFont=w*.085*scale;
    final tp=TextPainter(text:TextSpan(text:badge,style:TextStyle(fontSize:badgeFont,fontWeight:FontWeight.w700)),textDirection:TextDirection.ltr)..layout();
    final bw=(tp.width+p*2).clamp(w*.13*scale,w-p*2).toDouble(),bh=w*.115*scale;tp.dispose();
    final bx=anchor(p,w-bw-p,style.badgeX),by=anchor(p,h-bh-p,style.badgeY);
    final mw=w*.32*style.mapScale,mh=h*.23*style.mapScale;
    final mx=style.mapManual?anchor(p,w-mw-p,style.mapX):p;
    final my=style.mapManual?anchor(p,h-mh-p,style.mapY):(top-mh-p).clamp(p,h-mh).toDouble();
    double fraction(double v,double start,double end)=>end>start?((v-start)/(end-start)).clamp(0.0,1.0).toDouble():0;
    Widget interactive(String id,Widget child){if(onDrag!=null)return GestureDetector(behavior:HitTestBehavior.opaque,onPanUpdate:(d){
      if(id=='main'){onDrag({'x':fraction(x+d.delta.dx,0,w*(1-.58*style.widthScale)),'y':fraction(top+d.delta.dy,p,h-blockH)});}
      else if(id=='badge'){onDrag({'badgeX':fraction(bx+d.delta.dx,p,w-bw-p),'badgeY':fraction(by+d.delta.dy,p,h-bh-p)});}
      else{onDrag({'mapManual':true,'mapX':fraction(mx+d.delta.dx,p,w-mw-p),'mapY':fraction(my+d.delta.dy,p,h-mh-p)});}
    },child:child);if(onOpen!=null&&(id=='main'||id=='badge'))return GestureDetector(behavior:HitTestBehavior.opaque,onTap:onOpen,child:child);return IgnorePointer(child:child);}
    return Stack(fit:StackFit.expand,clipBehavior:Clip.hardEdge,children:[
      if((mask&31)!=0||style.extraLines>0)Positioned(left:x,top:top,right:0,child:interactive('main',oldStamp(w,style,logoBytes,maskOverride:mask,scaleOverride:scaleOverride,langOverride:langOverride))),
      if(has(StampStyle.count))Positioned(left:bx,top:by,width:bw,height:bh,child:interactive('badge',Container(alignment:Alignment.center,decoration:BoxDecoration(color:const Color(0xffe0000a),borderRadius:BorderRadius.circular(w*.018)),child:CustomPaint(size:Size(bw,bh),painter:_CenteredBadge(badge,badgeFont))))),
      if(sampleMap&&has(StampStyle.map))Positioned(left:mx,top:my,width:mw,height:mh,child:interactive('map',Container(color:Colors.white,child:const CustomPaint(painter:_StampMapSample())))),
    ]);
  }

  Future<void> quickStampSettings() async {
    if(!android||busy||!mounted||pendingPath!=null)return;
    final p=TextEditingController(text:project),l=TextEditingController(text:location),u=TextEditingController(text:supervisor);
    final c=TextEditingController(text:stampLayout.content),r=TextEditingController(text:stampLayout.responsible),n=TextEditingController(text:stampLayout.remark);
    var mask=stampMask,lang=stampLang;
    var contentOn=stampLayout.showContent,responsibleOn=stampLayout.showResponsible,remarkOn=stampLayout.showRemark;
    TransitionRoute<dynamic>? stampRoute;
    final action=await showModalBottomSheet<String>(context:context,isScrollControlled:true,useSafeArea:true,showDragHandle:true,builder:(ctx){stampRoute=ModalRoute.of(ctx);return StatefulBuilder(builder:(ctx,update){
      Widget field(int bit,String title,TextEditingController? c,{Widget? trailing,bool locked=false})=>SwitchListTile(
        controlAffinity:ListTileControlAffinity.leading,contentPadding:const EdgeInsets.symmetric(horizontal:16),value:StampStyle.has(mask,bit),
        onChanged:(v)=>update(()=>mask=v?mask|bit:mask&~bit),title:UiText(title),
        subtitle:c==null?null:TextField(controller:c,readOnly:locked,decoration:InputDecoration(isDense:true,border:InputBorder.none,hintText:tr(title)),maxLength:80,buildCounter:(_, {required currentLength,required isFocused,maxLength})=>null),
        secondary:trailing);
      Widget extraField(String title,TextEditingController controller,bool enabled,ValueChanged<bool> change)=>SwitchListTile(controlAffinity:ListTileControlAffinity.leading,contentPadding:const EdgeInsets.symmetric(horizontal:16),value:enabled,onChanged:change,title:UiText(title),subtitle:TextField(controller:controller,maxLength:80,decoration:const InputDecoration(isDense:true,border:InputBorder.none,counterText:'')));
      return Padding(padding:EdgeInsets.only(bottom:MediaQuery.viewInsetsOf(ctx).bottom),child:SizedBox(height:(MediaQuery.sizeOf(ctx).height*.69-MediaQuery.viewInsetsOf(ctx).bottom*.55).clamp(180.0,MediaQuery.sizeOf(ctx).height*.69).toDouble(),child:Column(children:[
        Padding(padding:const EdgeInsets.symmetric(horizontal:16),child:Row(children:[const Expanded(child:UiText('Cài đặt dấu ảnh',style:TextStyle(fontSize:22,fontWeight:FontWeight.w700))),IconButton(tooltip:tr('Mẫu dấu nâng cao'),onPressed:()=>Navigator.pop(ctx,'style'),icon:const Icon(Icons.tune)),IconButton(onPressed:()=>Navigator.pop(ctx),icon:const Icon(Icons.close))])),
        const Divider(height:1),Expanded(child:ListView(children:[
          field(StampStyle.logo,'Logo công ty',null,trailing:SizedBox(width:44,height:44,child:stampLogo!=null?Image.memory(stampLogo!,fit:BoxFit.contain):Image.asset('assets/dong_hui_logo.png',fit:BoxFit.contain))),
          field(StampStyle.project,'Tên công trình',p,locked:projectId.isNotEmpty),
          field(StampStyle.location,'Khu vực thi công',l),extraField('Nội dung thi công',c,contentOn,(v)=>update(()=>contentOn=v)),extraField('Người phụ trách thi công',r,responsibleOn,(v)=>update(()=>responsibleOn=v)),field(StampStyle.supervisor,'Người giám sát',u),extraField('Ghi chú',n,remarkOn,(v)=>update(()=>remarkOn=v)),
          field(StampStyle.time,'Thời gian chụp',null,trailing:const Icon(Icons.schedule)),field(StampStyle.count,'Số thứ tự ảnh',null),field(StampStyle.map,'Mặt bằng định vị',null),
          Padding(padding:const EdgeInsets.symmetric(horizontal:16),child:DropdownButtonFormField<String>(initialValue:lang,decoration:InputDecoration(labelText:tr('Ngôn ngữ dấu ảnh')),items:StampStyle.languages.entries.map((e)=>DropdownMenuItem(value:e.key,child:Text(e.value))).toList(),onChanged:(v){if(v!=null)update(()=>lang=v);}))
        ])),SafeArea(top:false,child:Padding(padding:const EdgeInsets.all(12),child:Row(children:[OutlinedButton(onPressed:()=>Navigator.pop(ctx,'style'),child:const UiText('Mẫu dấu nâng cao')),const SizedBox(width:4),IconButton(tooltip:tr('Chọn mẫu dấu nhanh'),onPressed:()=>Navigator.pop(ctx,'presets'),icon:const Icon(Icons.dashboard_customize_outlined)),const SizedBox(width:4),Expanded(child:FilledButton(onPressed:()=>Navigator.pop(ctx,'done'),child:const UiText('Lưu')))])))
      ])));
    });});
    await stampRoute?.completed;
    if(action!=null&&mounted){
      setState((){if(projectId.isEmpty)project=p.text.trim();location=l.text.trim();supervisor=u.text.trim();stampMask=mask;stampLang=lang;stampLayout=stampLayout.change({'content':c.text,'responsible':r.text,'remark':n.text,'showContent':contentOn,'showResponsible':responsibleOn,'showRemark':remarkOn});});
      try{await prefs?.setString('project',project);await saveCaptureContext();await prefs?.setString('supervisor76',supervisor);await prefs?.setInt('stampMask715',mask);await prefs?.setString('stampLang715',lang);await prefs?.setString(stampLayoutKey,stampLayout.encode());}catch(_){if(mounted)setState(()=>status=tr('Không lưu được cài đặt vào máy'));}
    }
    p.dispose();l.dispose();u.dispose();c.dispose();r.dispose();n.dispose();
    if(action=='style'&&mounted)await advancedStampSettings();
    if(action=='presets'&&mounted)await quickStampPresets();
  }

  List<Map<String,dynamic>> loadStampPresets(){
    try{final list=jsonDecode(prefs?.getString(stampPresetsKey)??'[]');if(list is List)return list.whereType<Map>().map((e)=>Map<String,dynamic>.from(e)).where((e)=>e['name'] is String&&e['layout'] is String).take(10).toList();}catch(_){}
    return [];
  }
  Future<void> quickStampPresets() async {
    if(!android||busy||!mounted||pendingPath!=null)return;
    final presets=loadStampPresets();
    final chosen=await showModalBottomSheet<int>(context:context,isScrollControlled:true,useSafeArea:true,showDragHandle:true,builder:(ctx)=>SizedBox(height:MediaQuery.sizeOf(ctx).height*.55,child:Column(children:[
      Padding(padding:const EdgeInsets.symmetric(horizontal:16),child:Row(children:[const Expanded(child:UiText('Chọn mẫu dấu nhanh',style:TextStyle(fontSize:21,fontWeight:FontWeight.w700))),IconButton(onPressed:()=>Navigator.pop(ctx),icon:const Icon(Icons.close))])),
      Expanded(child:GridView.count(crossAxisCount:2,childAspectRatio:1.45,crossAxisSpacing:8,mainAxisSpacing:8,padding:const EdgeInsets.all(12),children:[
        for(var i=0;i<presets.length;i++)Builder(builder:(ctx){final index=i;final preset=presets[index],style=StampLayout.decode(preset['layout'] as String);final current=style.encode()==stampLayout.encode()&&(preset['mask'] as num?)?.toInt()==stampMask&&(preset['scale'] as num?)?.toInt()==stampScale&&preset['lang']==stampLang;
          return Card(clipBehavior:Clip.antiAlias,shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(10),side:BorderSide(color:current?const Color(0xff087db5):Colors.transparent,width:2)),child:InkWell(onTap:()=>Navigator.pop(ctx,index),child:Column(children:[
            Container(width:double.infinity,padding:const EdgeInsets.all(8),color:StampLayout.colors[style.color],child:Text('${preset['name']}',maxLines:1,overflow:TextOverflow.ellipsis,textAlign:TextAlign.center,style:const TextStyle(color:Colors.white,fontWeight:FontWeight.w700))),
            Expanded(child:Padding(padding:const EdgeInsets.all(6),child:Align(alignment:Alignment.centerLeft,child:Text([if('${preset['locationText']??''}'.isNotEmpty)'${preset['locationText']}',if('${preset['supervisorText']??''}'.isNotEmpty)'${preset['supervisorText']}',if(style.showContent)style.content].join('\n'),maxLines:3,overflow:TextOverflow.ellipsis)))),
            if(current)const Icon(Icons.check_circle,color:Color(0xff087db5),size:18),
          ])));}),
        Card(color:const Color(0xffe9f4fb),child:InkWell(onTap:()=>Navigator.pop(ctx,-1),child:const Center(child:Column(mainAxisSize:MainAxisSize.min,children:[Icon(Icons.add_circle_outline,color:Color(0xff087db5),size:30),UiText('Lưu thành mẫu')]))))
      ])),const Padding(padding:EdgeInsets.all(10),child:UiText('Chạm để đổi mẫu dấu. Công trình và ghim đang chọn được giữ nguyên.',textAlign:TextAlign.center,style:TextStyle(fontSize:12)))
    ])));
    if(chosen==null||!mounted)return;
    if(chosen<0){await advancedStampSettings();return;}
    if(chosen>=presets.length)return;
    try{final preset=presets[chosen],style=StampLayout.decode(preset['layout'] as String);
      final logo=style.logoId.isEmpty?null:await photosChannel.invokeMethod<Uint8List>('readStampLogo',{'id':style.logoId});if(!mounted)return;
      setState((){stampLayout=style;stampLogo=logo;stampMask=StampStyle.safeMask((preset['mask'] as num?)?.toInt()??StampStyle.all);stampScale=StampStyle.safeScale((preset['scale'] as num?)?.toInt()??100);stampLang=StampStyle.safeLanguage(preset['lang']?.toString()??'vi');
        if(projectId.isEmpty&&preset['projectText'] is String)project=preset['projectText'] as String;
        if(preset['locationText'] is String)location=preset['locationText'] as String;
        if(preset['supervisorText'] is String)supervisor=preset['supervisorText'] as String;
      });
      await prefs?.setString('project',project);await saveCaptureContext();await prefs?.setString('supervisor76',supervisor);await prefs?.setString(stampLayoutKey,style.encode());await prefs?.setInt('stampMask715',stampMask);await prefs?.setInt('stampScale715',stampScale);await prefs?.setString('stampLang715',stampLang);
    }catch(e){if(mounted)setState(()=>status='${tr('Không lưu được cài đặt vào máy')}: $e');}
  }

  Future<void> advancedStampSettings() async {
    if(!android||busy||!mounted)return;
    var draft=stampLayout,bytes=stampLogo;
    var mask=stampMask,scale=stampScale,lang=stampLang;
    final presets=loadStampPresets();
    var working=false,landscapePreview=false;String message='';
    Future<Uint8List?> loadLogo(StampLayout value)async=>value.logoId.isEmpty?null:await photosChannel.invokeMethod<Uint8List>('readStampLogo',{'id':value.logoId});
    final ok=await showDialog<bool>(context:context,barrierDismissible:false,builder:(ctx)=>StatefulBuilder(builder:(ctx,update){
      void set(Map<String,dynamic> values)=>update(()=>draft=draft.change(values));
      Widget range(String label,String key,double value,double min,double max)=>Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text('${tr(label)}: ${(value*100).round()}%'),Slider(min:min,max:max,value:value,onChanged:working?null:(v)=>set({key:v}))]);
      return AlertDialog(insetPadding:const EdgeInsets.symmetric(horizontal:12,vertical:24),title:const UiText('Mẫu dấu nâng cao'),content:SizedBox(width:460,child:SingleChildScrollView(child:Column(crossAxisAlignment:CrossAxisAlignment.start,mainAxisSize:MainAxisSize.min,children:[
        const UiText('Kéo dấu, số ảnh hoặc mặt bằng để đổi vị trí. Mặt bằng chỉ là mẫu.',style:TextStyle(fontSize:12)),
        SwitchListTile(dense:true,contentPadding:EdgeInsets.zero,title:const UiText('Xem trước ảnh ngang'),value:landscapePreview,onChanged:working?null:(v)=>update(()=>landscapePreview=v)),
        AspectRatio(aspectRatio:landscapePreview?4/3:3/4,child:LayoutBuilder(builder:(context,b){final w=b.maxWidth,h=b.maxHeight;return ColoredBox(color:const Color(0xff556878),child:stampOverlay(w,h,draft,bytes,maskOverride:mask,scaleOverride:scale,langOverride:lang,sampleMap:true,onDrag:working?null:set));})),
        const SizedBox(height:8),Wrap(spacing:6,children:[
          OutlinedButton.icon(onPressed:working?null:()async{update(()=>working=true);try{final result=await photosChannel.invokeMapMethod<String,dynamic>('pickStampLogo');if(!ctx.mounted)return;if(result!=null){final id=result['id'],data=result['bytes'];if(id is! String||data is! Uint8List)throw StateError('Invalid logo');update((){draft=draft.change({'logoId':id});bytes=data;message='';});}}catch(e){if(ctx.mounted)update(()=>message='$e');}finally{if(ctx.mounted)update(()=>working=false);}},icon:const Icon(Icons.image_outlined),label:const UiText('Chọn logo riêng')),
          TextButton(onPressed:working?null:()=>update((){draft=draft.change({'logoId':''});bytes=null;}),child:const UiText('Logo mặc định')),
        ]),
        const UiText('Kiểu nền dấu'),Wrap(spacing:6,children:[for(final item in [('Đậm',1.0,1.0),('Bán trong suốt',.6,.55),('Trong suốt',.85,0.0)]) ChoiceChip(label:UiText(item.$1),selected:(draft.bodyOpacity-item.$3).abs()<.01,onSelected:working?null:(_)=>set({'opacity':item.$2,'bodyOpacity':item.$3}))]),
        range('Chiều rộng dấu','widthScale',draft.widthScale,.75,1.35),
        range('Kích thước logo','logoScale',draft.logoScale,.6,1.5),range('Kích thước chữ','textScale',draft.textScale,.75,1.3),range('Kích thước mặt bằng','mapScale',draft.mapScale,.5,1.4),range('Độ đậm nền dấu','opacity',draft.opacity,0,1),
        const UiText('Màu nền dấu'),Wrap(spacing:8,children:[for(var i=0;i<StampLayout.colors.length;i++)ChoiceChip(label:Container(width:25,height:20,color:StampLayout.colors[i]),selected:draft.color==i,onSelected:working?null:(_)=>set({'color':i}))]),
        TextButton(onPressed:working?null:()=>set({'x':0,'y':1,'badgeX':1,'badgeY':0,'mapManual':false,'mapX':0,'mapY':0}),child:const UiText('Đặt lại vị trí')),
        TextButton(onPressed:working?null:()=>update((){draft=StampLayout.defaults;bytes=null;mask=StampStyle.all;scale=100;lang='vi';}),child:const UiText('Khôi phục mặc định')),
        ExpansionTile(tilePadding:EdgeInsets.zero,title:const UiText('Thành phần và ngôn ngữ dấu'),children:[
          DropdownButtonFormField<String>(key:ValueKey(lang),initialValue:lang,isExpanded:true,decoration:InputDecoration(labelText:tr('Ngôn ngữ dấu ảnh')),items:StampStyle.languages.entries.map((e)=>DropdownMenuItem(value:e.key,child:Text(e.value))).toList(),onChanged:working?null:(v){if(v!=null)update(()=>lang=v);}),
          Row(children:[const UiText('Kích thước dấu'),const Spacer(),Text('$scale%')]),
          Slider(min:70,max:120,divisions:10,value:scale.toDouble(),onChanged:working?null:(v)=>update(()=>scale=v.round())),
          for(final field in StampStyle.fields.entries)CheckboxListTile(dense:true,contentPadding:EdgeInsets.zero,title:UiText(field.value),value:StampStyle.has(mask,field.key),onChanged:working?null:(v)=>update(()=>mask=v==true?mask|field.key:mask&~field.key)),
        ]),
        const Divider(),const UiText('Mẫu dấu đã lưu'),
        LayoutBuilder(builder:(context,box){final tileWidth=(box.maxWidth-8)/2;
          return Wrap(spacing:8,runSpacing:8,children:[
            for(final preset in presets)SizedBox(width:tileWidth,child:Card(clipBehavior:Clip.antiAlias,margin:EdgeInsets.zero,child:InkWell(onTap:working?null:()async{
              update(()=>working=true);try{final next=StampLayout.decode(preset['layout'] as String);final logo=await loadLogo(next);if(ctx.mounted)update((){draft=next;bytes=logo;mask=StampStyle.safeMask((preset['mask'] as num?)?.toInt()??StampStyle.all);scale=StampStyle.safeScale((preset['scale'] as num?)?.toInt()??100);lang=StampStyle.safeLanguage(preset['lang']?.toString()??'vi');message='';});}catch(e){if(ctx.mounted)update(()=>message='$e');}finally{if(ctx.mounted)update(()=>working=false);}},child:Column(mainAxisSize:MainAxisSize.min,children:[
              Container(width:double.infinity,color:StampLayout.colors[StampLayout.decode(preset['layout'] as String).color],padding:const EdgeInsets.all(10),child:Text('${preset['name']}',maxLines:2,overflow:TextOverflow.ellipsis,textAlign:TextAlign.center,style:const TextStyle(color:Colors.white,fontWeight:FontWeight.w700))),
              Row(children:[Expanded(child:Padding(padding:const EdgeInsets.all(6),child:Text('${StampStyle.languages[StampStyle.safeLanguage(preset['lang']?.toString()??'vi')]}',maxLines:1,overflow:TextOverflow.ellipsis))),IconButton(onPressed:working?null:()=>update(()=>presets.remove(preset)),icon:const Icon(Icons.delete_outline,size:19),tooltip:tr('Xóa'))])
            ])))),
            SizedBox(width:tileWidth,child:OutlinedButton.icon(onPressed:working||presets.length>=10?null:()async{final name=await showDialog<String>(context:ctx,builder:(_)=>const _StampPresetName());if(name==null||!ctx.mounted)return;update((){final item={'name':name,'layout':draft.encode(),'mask':mask,'scale':scale,'lang':lang,'projectText':project,'locationText':location,'supervisorText':supervisor};final i=presets.indexWhere((e)=>e['name']==name);if(i>=0)presets[i]=item;else presets.add(item);});},icon:const Icon(Icons.add),label:const UiText('Lưu thành mẫu')))
          ]);}),
        if(working)const LinearProgressIndicator(),if(message.isNotEmpty)Text(message,style:const TextStyle(color:Colors.red)),
      ]))),actions:[TextButton(onPressed:working?null:()=>Navigator.pop(ctx,false),child:const UiText('Hủy')),FilledButton(onPressed:working?null:()=>Navigator.pop(ctx,true),child:const UiText('Lưu'))]);
    }));
    if(ok!=true||!mounted)return;
    try{
      final storage=prefs??await SharedPreferences.getInstance();
      if(!await storage.setString(stampLayoutKey,draft.encode())||!await storage.setString(stampPresetsKey,jsonEncode(presets))||!await storage.setInt('stampMask715',mask)||!await storage.setInt('stampScale715',scale)||!await storage.setString('stampLang715',lang))throw StateError('settings');
      if(mounted)setState((){stampLayout=draft;stampLogo=bytes;stampMask=mask;stampScale=scale;stampLang=lang;});
    }catch(_){if(mounted)setState(()=>status=tr('Không lưu được cài đặt vào máy'));}
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    resizeToAvoidBottomInset:false,
    backgroundColor:Colors.black,
    body:SafeArea(child:Column(children:[
      SizedBox(height:48,child:Row(children:[
        if(pinId.isNotEmpty)IconButton(tooltip:tr('Thoát ghim'),onPressed:busy?null:clearPin,icon:const Icon(Icons.location_off_outlined,color:Colors.white70)),
        const Spacer(),
        if(((jobSummary['orphanCount'] as num?)??0)>0||((jobSummary['corruptCount'] as num?)??0)>0)TextButton(onPressed:busy?null:diagnostics,child:const Text('Kiểm tra dữ liệu phục hồi / Recovery check',style:TextStyle(color:Colors.orangeAccent,fontSize:12))),
        if(failures>0||waiting>0)TextButton(onPressed:busy?null:showQueue,child:Text(failures>0?'${tr('Ảnh lỗi trong hàng đợi')}: $failures':'${tr('Ảnh chờ')}: $waiting',style:TextStyle(color:failures>0?Colors.redAccent:Colors.white70,fontSize:12))),
        PopupMenuButton<String>(tooltip:tr('Công cụ'),enabled:!busy,onSelected:menu,itemBuilder:(ctx)=>[
          if(android)const PopupMenuItem(value:'backup',child:UiText('Sao lưu & dung lượng')),const PopupMenuItem(value:'language',child:UiText('Ngôn ngữ giao diện')),const PopupMenuItem(value:'settings',child:UiText('Cài đặt dấu ảnh')),if(android)const PopupMenuItem(value:'stampQuick',child:UiText('Thông số hiển thị dấu')),if(android)const PopupMenuItem(value:'stampAdvanced',child:UiText('Mẫu dấu nâng cao')),if(android)const PopupMenuItem(value:'stampPresets',child:UiText('Chọn mẫu dấu nhanh')),const PopupMenuItem(value:'diagnostics',child:UiText('Chẩn đoán camera')),const PopupMenuItem(value:'scan',child:UiText('Quét lại camera')),
          if(android)const PopupMenuItem(value:'native',child:Text('Camera1 Native')),if(android)const PopupMenuItem(value:'system',child:UiText('Camera máy')),if(android)const PopupMenuItem(value:'identity',child:UiText('Thông tin đăng ký Xiaomi')),
        ],icon:const Icon(Icons.settings_outlined,color:Colors.white70,size:21)),
      ])),
      Expanded(child:LayoutBuilder(builder:(context,b){final aspect=frameAspect(context);final w=b.maxWidth, h=b.maxHeight;final pw=w/h>aspect?h*aspect:w, ph=pw/aspect;return Align(alignment:Alignment.bottomCenter,child:SizedBox(width:pw,height:ph,child:Stack(fit:StackFit.expand,children:[
        Theme(data:ThemeData.dark(),child:preview()),
        Positioned(left:5,top:5,child:IconButton(tooltip:tr(torch?'Tắt đèn flash':'Bật đèn flash'),onPressed:ready?flash:null,style:IconButton.styleFrom(backgroundColor:Colors.black38,foregroundColor:Colors.white),icon:Icon(torch?Icons.flash_on:Icons.flash_off,color:torch?Colors.amber:Colors.white,size:23))),
        if(ready)Positioned(right:5,top:ph*.36,child:Column(mainAxisSize:MainAxisSize.min,children:[
          for(final c in cameras.where((c)=>c.lensDirection==CameraLensDirection.back&&c.name!=selected?.name))Padding(padding:const EdgeInsets.only(bottom:3),child:InkWell(onTap:()=>choose(c),child:Container(padding:const EdgeInsets.all(6),decoration:const BoxDecoration(color:Colors.black54,shape:BoxShape.circle),child:Text(shortLabel(c),style:const TextStyle(color:Colors.white,fontSize:10))))),
          for(final v in [if(sliderMax>=5&&minZoom<=5)5.0,if(sliderMax>=2&&minZoom<=2)2.0,if(minZoom<=1&&maxZoom>=1)1.0,if(minZoom<.99)minZoom])Padding(padding:const EdgeInsets.only(bottom:4),child:InkWell(onTap:()=>changeZoom(v),child:Container(width:30,height:30,alignment:Alignment.center,decoration:BoxDecoration(shape:BoxShape.circle,color:Colors.black54,border:Border.all(color:(displayZoom-v).abs()<.05?Colors.white:Colors.transparent,width:1.5)),child:Text(v.toStringAsFixed(v==1||v==2?0:1),style:const TextStyle(color:Colors.white,fontSize:12))))),
        ])),
      ])));})),
      ColoredBox(color:Colors.white,child:Column(mainAxisSize:MainAxisSize.min,children:[
        if(status.isNotEmpty)Padding(padding:const EdgeInsets.fromLTRB(12,2,12,0),child:UiText(status,maxLines:2,overflow:TextOverflow.ellipsis,style:const TextStyle(fontSize:11))),
        if(pendingPath!=null)Wrap(children:[TextButton(onPressed:busy?null:retryPhoto,child:const UiText('Lưu lại')),TextButton(onPressed:busy?null:()async{final yes=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(title:const UiText('Bỏ qua ảnh chưa lưu?'),content:const UiText('Nếu ảnh đã được ghi vào nhật ký, Sitecam vẫn giữ và có thể phục hồi ảnh. Thao tác này chỉ bỏ yêu cầu lưu lại trên màn hình.'),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const UiText('Hủy')),TextButton(onPressed:()=>Navigator.pop(ctx,true),child:const UiText('Bỏ qua'))]));if(yes==true&&mounted)setState((){pendingPath=null;pendingBytes=null;pendingName=null;pendingEnqueue=null;status='';});},child:const UiText('Bỏ qua'))]),
        if(controller?.value.isInitialized==true)zoomBar(),
        Padding(padding:const EdgeInsets.fromLTRB(14,8,14,4),child:Row(children:[
          Expanded(child:IconButton(tooltip:tr('Mặt bằng & ghim'),onPressed:android&&!busy?showWorkspace:null,icon:Image.asset('assets/old_plan.png',width:36,height:36))),
          Semantics(button:true,label:tr('Chụp ảnh'),child:InkWell(customBorder:const CircleBorder(),onTap:ready&&pendingPath==null?capture:(!busy&&controller==null?scan:null),child:Container(width:80,height:80,decoration:BoxDecoration(shape:BoxShape.circle,color:Colors.white,border:Border.all(color:ready?const Color(0xff242424):Colors.grey,width:7))))),
          Expanded(child:IconButton(tooltip:'Google Drive',onPressed:android&&!busy?showDrive:null,icon:Image.asset('assets/old_drive.png',width:36,height:36))),
        ])),
        Padding(padding:const EdgeInsets.fromLTRB(4,0,4,8),child:Row(children:[
          Expanded(child:TextButton(onPressed:busy?null:galleryMenu,child:const UiText('Chọn ảnh',style:TextStyle(fontSize:13,color:Colors.grey,fontWeight:FontWeight.w600)))),
          SizedBox(width:94,child:TextButton(onPressed:ready?capture:null,child:const UiText('Chụp ảnh',maxLines:2,textAlign:TextAlign.center,style:TextStyle(fontSize:13,fontWeight:FontWeight.w700,color:Colors.black)))),
          Expanded(child:TextButton(onPressed:busy?null:flip,child:const UiText('Đổi camera',style:TextStyle(fontSize:13,color:Colors.grey,fontWeight:FontWeight.w600)))),
        ])),
      ])),
    ])),
  );
}

class _StampPresetName extends StatefulWidget {
  const _StampPresetName();
  @override State<_StampPresetName> createState()=>_StampPresetNameState();
}
class _StampPresetNameState extends State<_StampPresetName>{
  final controller=TextEditingController();
  @override void dispose(){controller.dispose();super.dispose();}
  @override Widget build(BuildContext context)=>AlertDialog(title:const UiText('Tên mẫu dấu'),content:TextField(controller:controller,autofocus:true,maxLength:40,onChanged:(_)=>setState((){})),actions:[TextButton(onPressed:()=>Navigator.pop(context),child:const UiText('Hủy')),FilledButton(onPressed:controller.text.trim().isEmpty?null:()=>Navigator.pop(context,controller.text.trim()),child:const UiText('Lưu'))]);
}
class _StampMapSample extends CustomPainter{
  const _StampMapSample();
  @override void paint(Canvas canvas,Size s){final p=Paint()..color=Colors.black54..strokeWidth=.6;for(var i=1;i<5;i++){canvas.drawLine(Offset(s.width*i/5,2),Offset(s.width*i/5,s.height-2),p);canvas.drawLine(Offset(2,s.height*i/5),Offset(s.width-2,s.height*i/5),p);}canvas.drawCircle(Offset(s.width*.5,s.height*.5),s.shortestSide*.07,Paint()..color=Colors.red);}
  @override bool shouldRepaint(covariant CustomPainter oldDelegate)=>false;
}

class _CenteredBadge extends CustomPainter {
  const _CenteredBadge(this.value,this.fontSize);
  final String value; final double fontSize;
  @override void paint(Canvas canvas,Size size){
    final p=TextPainter(text:TextSpan(text:value,style:TextStyle(color:Colors.white,fontSize:fontSize,fontWeight:FontWeight.w700,height:1)),textDirection:TextDirection.ltr)..layout();
    final baseline=p.computeDistanceToActualBaseline(TextBaseline.alphabetic);
    // Digits sit on the alphabetic baseline and have no descenders.
    p.paint(canvas,Offset((size.width-p.width)/2,size.height/2+fontSize*.355-baseline));p.dispose();
  }
  @override bool shouldRepaint(covariant _CenteredBadge oldDelegate)=>oldDelegate.value!=value||oldDelegate.fontSize!=fontSize;
}
