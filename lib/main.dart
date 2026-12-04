import 'dart:typed_data';
import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart' show kIsWeb, defaultTargetPlatform, TargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:gal/gal.dart';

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
    theme: ThemeData.dark(useMaterial3: true).copyWith(
      colorScheme: ColorScheme.fromSeed(seedColor: Colors.amber, brightness: Brightness.dark),
    ),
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
  final Map<String, String> tested = {};

  bool get ready => !busy && !paused && (controller?.value.isInitialized ?? false);
  bool get mobile => !kIsWeb && (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    scan();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    paused = true;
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
      status = 'Sẵn sàng · ${label(camera)}';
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
    status = 'Zoom ${zoom.toStringAsFixed(2)}× (tương đối với camera đang chọn)';
  });

  Future<void> flash() => run(() async {
    await controller!.setFlashMode(torch ? FlashMode.off : FlashMode.torch);
    torch = !torch;
  });

  Future<void> capture() => run(() async {
    if (pendingPath != null) { status = 'Hãy lưu lại ảnh chưa lưu hoặc bỏ qua trước khi chụp tiếp.'; return; }
    final photo = await controller!.takePicture();
    if (mobile) pendingPath = photo.path;
    lastPhoto = await photo.readAsBytes();
    count++;
    if (mobile) {
      await savePending();
    } else {
      status = 'Ảnh thử số $count · bản web chỉ xem trước ảnh mới nhất';
    }
  });

  Future<void> savePending() async {
    final path = pendingPath;
    if (path == null) return;
    try {
      await Gal.putImage(path);
      pendingPath = null;
      status = 'Đã lưu ảnh số $count vào thư viện';
    } catch (e) {
      status = 'Chưa lưu được ảnh: $e. Bấm Lưu lại.';
    }
  }

  String report() => [
    'Sitecam Flutter 7.0.0 - Camera pilot',
    'Platform: ${kIsWeb ? 'web' : defaultTargetPlatform.name}',
    'Cameras: ${cameras.length}',
    for (final c in cameras) '${label(c)} | ID: ${c.name} | rotation: ${c.sensorOrientation} | zoom: ${tested[c.name] ?? 'Chưa thử'}',
    'Status: $status',
  ].join('\n');

  void diagnostics() {
    showDialog<void>(context: context, builder: (context) => AlertDialog(
      title: const Text('Chẩn đoán ống kính'),
      content: SingleChildScrollView(child: SelectableText(report())),
      actions: [TextButton(onPressed: () async { await Clipboard.setData(ClipboardData(text: report())); if (context.mounted) Navigator.pop(context); }, child: const Text('Sao chép')), TextButton(onPressed: () => Navigator.pop(context), child: const Text('Đóng'))],
    ));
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

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Row(children: [Image.asset('assets/sitecam.png', width: 28, height: 28), const SizedBox(width: 8), const Flexible(child: Text('SITECAM · 7.0 thử nghiệm', overflow: TextOverflow.ellipsis))]), actions: [IconButton(tooltip: 'Chẩn đoán', onPressed: diagnostics, icon: const Icon(Icons.info_outline)), IconButton(tooltip: 'Quét camera', onPressed: busy ? null : scan, icon: const Icon(Icons.refresh))]),
    body: SafeArea(child: Column(children: [
      Expanded(child: ColoredBox(color: Colors.black, child: Stack(fit: StackFit.expand, children: [preview(), if (busy && controller != null) const Align(alignment: Alignment.topCenter, child: LinearProgressIndicator())]))),
      Padding(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6), child: Text(status, maxLines: 3, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center)),
      if (cameras.isNotEmpty) SizedBox(height: 48, child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 10), children: [for (final c in cameras) Padding(padding: const EdgeInsets.only(right: 6), child: ChoiceChip(label: Text(label(c)), selected: c.name == selected?.name, onSelected: busy ? null : (_) => choose(c)))])),
      if (maxZoom > minZoom) Padding(padding: const EdgeInsets.symmetric(horizontal: 10), child: Row(children: [
        if (minZoom < 0.99) TextButton(onPressed: ready ? () => changeZoom(minZoom) : null, child: Text('${minZoom.toStringAsFixed(2)}×')),
        if (minZoom <= 1 && maxZoom >= 1) TextButton(onPressed: ready ? () => changeZoom(1) : null, child: const Text('1×')),
        Expanded(child: Slider(min: minZoom, max: maxZoom, value: zoom.clamp(minZoom, maxZoom).toDouble(), onChanged: ready ? (v) { setState(() => zoom = v); } : null, onChangeEnd: ready ? changeZoom : null)),
        Text('${zoom.toStringAsFixed(2)}×'),
      ])),
      if (pendingPath != null) Wrap(children: [TextButton(onPressed: busy ? null : () => run(savePending), child: const Text('Lưu lại')), TextButton(onPressed: busy ? null : () => setState(() { pendingPath = null; status = 'Đã bỏ yêu cầu lưu ảnh'; }), child: const Text('Bỏ qua'))]),
      Padding(padding: const EdgeInsets.fromLTRB(20, 4, 20, 16), child: Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [
        IconButton(tooltip: 'Ảnh vừa chụp', onPressed: lastPhoto == null ? null : viewPhoto, icon: const Icon(Icons.photo_library_outlined), iconSize: 32),
        FilledButton(onPressed: ready && pendingPath == null ? capture : null, style: FilledButton.styleFrom(shape: const CircleBorder(), padding: const EdgeInsets.all(18)), child: const Icon(Icons.camera_alt, size: 32)),
        IconButton(tooltip: 'Đèn pin', onPressed: ready ? flash : null, icon: Icon(torch ? Icons.flashlight_on : Icons.flashlight_off), iconSize: 32),
      ])),
    ])),
  );
}
