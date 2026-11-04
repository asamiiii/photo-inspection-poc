import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:camera/camera.dart' as camera;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
import 'package:pro_image_editor/pro_image_editor.dart';
import 'package:share_plus/share_plus.dart';

void main() => runApp(MaterialApp(
      title: 'Inspection Photo POC',
      theme: ThemeData(colorSchemeSeed: const Color(0xff155f52), useMaterial3: true),
      home: const PhotoScreen(),
    ));

class PhotoScreen extends StatefulWidget {
  const PhotoScreen({super.key});

  @override
  State<PhotoScreen> createState() => _PhotoScreenState();
}

class _PhotoScreenState extends State<PhotoScreen> {
  final _picker = ImagePicker();
  Uint8List? _result;
  bool _busy = false;
  String? _stamp;

  @override
  void initState() {
    super.initState();
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      unawaited(_recoverPhoto());
    }
  }

  Future<void> _recoverPhoto() => _run(() async {
        final response = await _picker.retrieveLostData();
        if (response.exception != null) throw response.exception!;
        final files = response.files;
        if (files != null && files.isNotEmpty) await _edit(files.first);
      });

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } catch (error) {
      debugPrint('Photo action failed: $error');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not process the photo. Try a JPG or PNG.')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pick(ImageSource source) => _run(() async {
        final photo = kIsWeb && source == ImageSource.camera
            ? await Navigator.of(context).push<XFile>(
                MaterialPageRoute(builder: (_) => const WebCameraScreen()),
              )
            : await _picker.pickImage(
          source: source,
          maxWidth: 2048,
          maxHeight: 2048,
          requestFullMetadata: false,
        );
        if (photo != null) await _edit(photo);
      });

  Future<void> _edit(XFile photo) async {
    final acquiredAt = DateTime.now();
    final location = _currentLocation();
    final bytes = await _renderPhoto(await photo.readAsBytes());
    final stamp = '${acquiredAt.toIso8601String().substring(0, 19).replaceFirst('T', ' ')} '
        '(${acquiredAt.timeZoneName})\n${await location}';
    if (!mounted) return;
    final edited = await Navigator.of(context).push<Uint8List>(
      MaterialPageRoute(
        builder: (editorContext) => ProImageEditor.memory(
          bytes,
          configs: const ProImageEditorConfigs(
            mainEditor: MainEditorConfigs(
              tools: [SubEditorMode.paint, SubEditorMode.cropRotate],
            ),
            paintEditor: PaintEditorConfigs(
              tools: [
                PaintMode.freeStyle,
                PaintMode.line,
                PaintMode.arrow,
                PaintMode.rect,
                PaintMode.circle,
              ],
            ),
          ),
          callbacks: ProImageEditorCallbacks(
            onImageEditingComplete: (editedBytes) async {
              if (editorContext.mounted) {
                Navigator.of(editorContext).pop(editedBytes);
              }
            },
          ),
        ),
      ),
    );
    if (edited == null || !mounted) return;
    final stamped = await _renderPhoto(edited, stamp: stamp);
    if (mounted) {
      setState(() {
        _result = stamped;
        _stamp = stamp;
      });
    }
  }

  Future<void> _share(BuildContext buttonContext) => _run(() async {
        final renderBox = buttonContext.findRenderObject()! as RenderBox;
        await SharePlus.instance.share(ShareParams(
          files: [XFile.fromData(_result!, mimeType: 'image/png')],
          fileNameOverrides: ['inspection-photo.png'],
          sharePositionOrigin: renderBox.localToGlobal(Offset.zero) & renderBox.size,
          downloadFallbackEnabled: true,
        ));
      });

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Inspection Photo POC')),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 780),
              child: ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  Text('Capture and annotate', style: Theme.of(context).textTheme.headlineSmall),
                  const SizedBox(height: 8),
                  const Text('Choose a photo, crop it or draw on it, then export it with a timestamp and location.'),
                  const SizedBox(height: 16),
                  Wrap(spacing: 12, runSpacing: 8, children: [
                    FilledButton.icon(
                      onPressed: _busy ? null : () => _pick(ImageSource.camera),
                      icon: const Icon(Icons.photo_camera_outlined),
                      label: const Text('Camera'),
                    ),
                    OutlinedButton.icon(
                      onPressed: _busy ? null : () => _pick(ImageSource.gallery),
                      icon: const Icon(Icons.upload_file_outlined),
                      label: const Text('Choose photo'),
                    ),
                  ]),
                  const SizedBox(height: 12),
                  if (_busy) const LinearProgressIndicator(),
                  if (_result != null) ...[
                    const SizedBox(height: 16),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Image.memory(_result!, height: 440, fit: BoxFit.contain),
                    ),
                    const SizedBox(height: 12),
                    SelectableText(_stamp!),
                    const SizedBox(height: 12),
                    Builder(builder: (buttonContext) => FilledButton.tonalIcon(
                      onPressed: _busy ? null : () => _share(buttonContext),
                      icon: const Icon(Icons.ios_share),
                      label: const Text('Export PNG'),
                    )),
                  ],
                ],
              ),
            ),
          ),
        ),
      );
}

Future<String> _currentLocation() async {
  try {
    final position = await _readLocation().timeout(const Duration(seconds: 8));
    if (position != null) {
      return 'GPS ${position.latitude.toStringAsFixed(5)}, '
          '${position.longitude.toStringAsFixed(5)}';
    }
  } catch (error) {
    debugPrint('Location unavailable: $error');
  }
  return 'Location unavailable';
}

Future<Position?> _readLocation() async {
  if (!kIsWeb) {
    if (!await Geolocator.isLocationServiceEnabled()) return null;
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission != LocationPermission.always &&
        permission != LocationPermission.whileInUse) return null;
  }
  return Geolocator.getCurrentPosition();
}

Future<Uint8List> _renderPhoto(Uint8List bytes, {String? stamp}) async {
  final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
  final codec = await ui.instantiateImageCodecWithSize(
    buffer,
    getTargetSize: (width, height) {
      final scale = math.min(1.0, 2048 / math.max(width, height));
      return ui.TargetImageSize(
        width: math.max(1, (width * scale).round()),
        height: math.max(1, (height * scale).round()),
      );
    },
  );
  try {
    final frame = await codec.getNextFrame();
    try {
      return await _encodePhoto(frame.image, stamp);
    } finally {
      frame.image.dispose();
    }
  } finally {
    codec.dispose();
  }
}

Future<Uint8List> _encodePhoto(ui.Image image, String? stamp) async {
  if (stamp == null) return _pngBytes(image);
  final width = image.width.toDouble();
  final height = image.height.toDouble();
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  canvas.drawImage(image, Offset.zero, Paint());
  final fontSize = math.min(width / 29, height / 10).clamp(1.0, 32.0).toDouble();
  final inset = math.min(fontSize / 2, width / 16);
  final text = TextPainter(
    text: TextSpan(
      text: stamp,
      style: TextStyle(color: Colors.white, fontSize: fontSize, fontWeight: FontWeight.w600),
    ),
    textDirection: TextDirection.ltr,
  )..layout(maxWidth: width - inset * 4);
  final origin = Offset(inset * 2, math.max(0.0, height - text.height - inset * 2));
  final bounds = (origin & text.size).inflate(inset);
  canvas.drawRRect(
    RRect.fromRectAndRadius(bounds, Radius.circular(inset)),
    Paint()..color = const Color(0xcc000000),
  );
  text.paint(canvas, origin);
  text.dispose();
  final picture = recorder.endRecording();
  try {
    final output = await picture.toImage(image.width, image.height);
    try {
      return await _pngBytes(output);
    } finally {
      output.dispose();
    }
  } finally {
    picture.dispose();
  }
}

Future<Uint8List> _pngBytes(ui.Image image) async {
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  if (data == null) throw StateError('PNG encoding failed');
  return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
}

class WebCameraScreen extends StatefulWidget {
  const WebCameraScreen({super.key});

  @override
  State<WebCameraScreen> createState() => _WebCameraScreenState();
}

class _WebCameraScreenState extends State<WebCameraScreen> {
  camera.CameraController? _controller;
  bool _ready = false;
  bool _capturing = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_openCamera());
  }

  Future<void> _openCamera() async {
    try {
      final cameras = await camera.availableCameras();
      if (!mounted) return;
      if (cameras.isEmpty) throw StateError('No camera found');
      final selected = cameras.firstWhere(
        (device) => device.lensDirection == camera.CameraLensDirection.back,
        orElse: () => cameras.first,
      );
      final controller = camera.CameraController(
        selected,
        camera.ResolutionPreset.high,
        enableAudio: false,
      );
      _controller = controller;
      await controller.initialize();
      if (mounted) setState(() => _ready = true);
    } catch (error) {
      debugPrint('Could not open camera: $error');
      if (mounted) {
        setState(() => _error = 'Camera unavailable. Check browser permissions or choose a photo.');
      }
    }
  }

  Future<void> _capture() async {
    setState(() => _capturing = true);
    try {
      final photo = await _controller!.takePicture();
      if (mounted) Navigator.of(context).pop(photo);
    } catch (error) {
      debugPrint('Capture failed: $error');
      if (mounted) {
        setState(() {
          _capturing = false;
          _error = 'Could not take a photo. Go back to try again or choose a photo.';
        });
      }
    }
  }

  @override
  void dispose() {
    final controller = _controller;
    if (controller != null) unawaited(controller.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Camera')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: _error != null
                ? Text(_error!, textAlign: TextAlign.center)
                : !_ready
                    ? const CircularProgressIndicator()
                    : Column(
                        children: [
                          Expanded(child: Center(child: camera.CameraPreview(_controller!))),
                          const SizedBox(height: 16),
                          FilledButton.icon(
                            onPressed: _capturing ? null : _capture,
                            icon: const Icon(Icons.photo_camera),
                            label: const Text('Take photo'),
                          ),
                        ],
                      ),
          ),
        ),
      );
}
