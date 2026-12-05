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
  SharedPreferences? prefs;
  final picker = ImagePicker();
  bool get android => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  static const nativeChannel = MethodChannel('sitecam/camera_diagnostics');

  final Map<String, String> tested = {};

  bool get ready => !busy && !paused && (controller?.value.isInitialized ?? false);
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
      });
    } catch (_) { /* settings are optional */ }
    if (mounted && android) {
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
      if (wasPaused && !busy && controller == null) reopen();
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
    final photo = await controller!.takePicture();
    await processPhoto(photo);
  });

  Future<void> processPhoto(XFile photo) async {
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
    'Sitecam Flutter 7.3.0',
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
      ListTile(leading: const Icon(Icons.image_outlined), title: const Text('Xem ảnh vừa chụp'), enabled: lastPhoto != null, onTap: lastPhoto == null ? null : () => Navigator.pop(ctx, 'view')),
      ListTile(leading: const Icon(Icons.photo_library_outlined), title: const Text('Chọn ảnh từ máy'), onTap: () => Navigator.pop(ctx, 'pick')),
    ])));
    if (!mounted) return;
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
    return Center(child: CameraPreview(c));
  }

  String dateText() {
    final n = DateTime.now();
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
      setState(() { project = p.text; location = l.text; stamp = enabled; });
      try {
        await prefs?.setString('project', project);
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

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(titleSpacing: 12, title: Row(children: [Image.asset('assets/sitecam.png', width: 30, height: 30), const SizedBox(width: 9), const Flexible(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('SITECAM', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18)), Text('7.3 · Native', style: TextStyle(fontSize: 11, color: Colors.grey))]))]), actions: [IconButton(tooltip: 'Ống kính', onPressed: diagnostics, icon: const Icon(Icons.info_outline)), IconButton(tooltip: 'Quét lại', onPressed: busy ? null : scan, icon: const Icon(Icons.refresh)), IconButton(tooltip: 'Cài đặt', onPressed: busy ? null : settings, icon: const Icon(Icons.settings_outlined))]),
    body: SafeArea(top: false, child: Column(children: [
      Expanded(child: ColoredBox(color: Colors.black, child: Stack(fit: StackFit.expand, children: [
        Theme(data: ThemeData.dark(), child: preview()),
        if (stamp && controller != null) Positioned(left: 10, right: 10, bottom: 12, child: IgnorePointer(child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [Image.asset('assets/dong_hui_logo.png', width: 48), const Spacer(), Flexible(flex: 4, child: DecoratedBox(decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(4)), child: Padding(padding: const EdgeInsets.all(7), child: Text([if (project.isNotEmpty) project, if (location.isNotEmpty) location, 'Ngày giờ · #${count + 1}'].join('\n'), maxLines: 4, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 11)))))]))),
        if (busy && controller != null) const Align(alignment: Alignment.topCenter, child: LinearProgressIndicator()),
      ]))),
      ConstrainedBox(constraints: const BoxConstraints(minHeight: 22), child: Padding(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3), child: Text(status, style: const TextStyle(fontSize: 12), maxLines: 3, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center))),
      if (cameras.isNotEmpty) SizedBox(height: 43, child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 12), children: [
        for (final c in cameras.where((c) => c.lensDirection != CameraLensDirection.front)) Padding(padding: const EdgeInsets.only(right: 6), child: ChoiceChip(showCheckmark: false, label: Text(shortLabel(c)), labelStyle: TextStyle(color: c.name == selected?.name ? Colors.white : const Color(0xff394a59), fontSize: 12), selectedColor: const Color(0xff202124), backgroundColor: const Color(0xfff4f7fa), selected: c.name == selected?.name, onSelected: busy ? null : (_) => choose(c))),
        if (minZoom < .99) TextButton(onPressed: ready ? () => changeZoom(minZoom) : null, child: Text('${minZoom.toStringAsFixed(2)}×')),
        if (minZoom <= 1 && maxZoom >= 1) TextButton(onPressed: ready ? () => changeZoom(1) : null, child: const Text('1×')),
        if (maxZoom >= 2 && minZoom <= 2) TextButton(onPressed: ready ? () => changeZoom(2) : null, child: const Text('2×')),
      ])),
      if (android) Wrap(alignment: WrapAlignment.center, spacing: 4, children: [
        TextButton.icon(onPressed: busy || paused || pendingPath != null ? null : legacyMenu, icon: const Icon(Icons.camera_outlined, size: 17), label: const Text('Camera1 Native', style: TextStyle(fontSize: 12)), style: TextButton.styleFrom(visualDensity: VisualDensity.compact)),
        TextButton.icon(onPressed: busy || paused || pendingPath != null ? null : () => externalPhoto(ImageSource.camera), icon: const Icon(Icons.camera_alt_outlined, size: 17), label: const Text('Camera máy', style: TextStyle(fontSize: 12)), style: TextButton.styleFrom(visualDensity: VisualDensity.compact)),
      ]),
      if (maxZoom > minZoom) SizedBox(height: 36, child: Padding(padding: const EdgeInsets.symmetric(horizontal: 18), child: Row(children: [Expanded(child: Slider(min: minZoom, max: maxZoom, value: zoom.clamp(minZoom, maxZoom).toDouble(), onChanged: ready ? (v) { setState(() => zoom = v); } : null, onChangeEnd: ready ? changeZoom : null)), Text('${zoom.toStringAsFixed(2)}×', style: const TextStyle(fontSize: 12))]))),
      if (pendingPath != null) Wrap(children: [TextButton(onPressed: busy ? null : () => run(savePending), child: const Text('Lưu lại')), TextButton(onPressed: busy ? null : () => setState(() { pendingPath = null; pendingBytes = null; pendingName = null; status = 'Đã bỏ yêu cầu lưu ảnh'; }), child: const Text('Bỏ qua'))]),
      Padding(padding: const EdgeInsets.fromLTRB(12, 2, 12, 8), child: Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
        IconButton(tooltip: 'Ảnh trên máy', onPressed: busy ? null : galleryMenu, icon: const Icon(Icons.photo_library_outlined), iconSize: 29),
        IconButton(tooltip: 'Đèn pin', onPressed: ready ? flash : null, icon: Icon(torch ? Icons.flashlight_on : Icons.flashlight_off), iconSize: 25),
        Semantics(button: true, label: 'Chụp ảnh', child: InkWell(customBorder: const CircleBorder(), onTap: ready && pendingPath == null ? capture : null, child: Container(width: 74, height: 74, decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white, border: Border.all(color: ready && pendingPath == null ? const Color(0xff242424) : Colors.grey, width: 6))))),
        IconButton(tooltip: 'Dấu ảnh', onPressed: busy ? null : settings, icon: Icon(Icons.text_fields, color: stamp ? const Color(0xff146bb0) : Colors.grey), iconSize: 25),
        IconButton(tooltip: 'Đổi camera', onPressed: busy ? null : flip, icon: const Icon(Icons.flip_camera_ios_outlined), iconSize: 29),
      ])),
      const Padding(padding: EdgeInsets.only(bottom: 8), child: Text('CHỤP ẢNH', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xff253746)))),
    ])),
  );
}
