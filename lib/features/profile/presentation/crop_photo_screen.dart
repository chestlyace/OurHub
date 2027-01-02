import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../../shared/theme/app_theme.dart';
import '../../../shared/widgets/neu_button.dart';

/// Moves and zooms a photo under a circle.
class CropPhotoScreen extends StatefulWidget {
  const CropPhotoScreen(this.photo, {super.key});

  final Uint8List photo;

  /// The square around the circle, or null when it was closed.
  static Future<Uint8List?> show(BuildContext context, Uint8List photo) =>
      Navigator.of(context, rootNavigator: true).push(MaterialPageRoute(
          fullscreenDialog: true, builder: (_) => CropPhotoScreen(photo)));

  @override
  State<CropPhotoScreen> createState() => _CropPhotoScreenState();
}

class _CropPhotoScreenState extends State<CropPhotoScreen> {
  /// Of the window over the photo, which is scaled to the screen as a whole.
  static const _side = 320.0;
  static const _pixels = 640;

  final _view = TransformationController();
  ui.Image? _image;
  bool _failed = false;
  bool _busy = false;

  /// How much larger the photo is shown than it is, to just cover the window.
  late double _scale;

  @override
  void initState() {
    super.initState();
    _open();
  }

  @override
  void dispose() {
    _view.dispose();
    _image?.dispose();
    super.dispose();
  }

  Future<void> _open() async {
    try {
      final codec = await ui.instantiateImageCodec(widget.photo);
      final image = (await codec.getNextFrame()).image;
      codec.dispose();
      if (!mounted) return image.dispose();
      _scale = _side / min(image.width, image.height);
      _view.value = Matrix4.translationValues(
          (_side - image.width * _scale) / 2,
          (_side - image.height * _scale) / 2,
          0);
      setState(() => _image = image);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  Future<void> _use() async {
    setState(() => _busy = true);
    try {
      final square = await _crop();
      if (mounted) Navigator.pop(context, square);
    } catch (_) {
      if (mounted) {
        setState(() {
          _busy = false;
          _failed = true;
        });
      }
    }
  }

  Future<Uint8List> _crop() async {
    final shown = Rect.fromPoints(
        _view.toScene(Offset.zero), _view.toScene(const Offset(_side, _side)));
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)
      ..drawColor(Colors.white, BlendMode.src);
    canvas.drawImageRect(
      _image!,
      Rect.fromLTRB(shown.left / _scale, shown.top / _scale,
          shown.right / _scale, shown.bottom / _scale),
      Offset.zero & Size.square(_pixels.toDouble()),
      Paint()..filterQuality = FilterQuality.medium,
    );
    final picture = recorder.endRecording();
    final square = await picture.toImage(_pixels, _pixels);
    picture.dispose();
    final png = await square.toByteData(format: ui.ImageByteFormat.png);
    square.dispose();
    return png!.buffer.asUint8List();
  }

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: !_busy,
        child: _buildScreen(),
      );

  Widget _buildScreen() => AnnotatedRegion(
        value: systemBars(Colors.black),
        child: Scaffold(
          backgroundColor: Colors.black,
          appBar: AppBar(
            backgroundColor: Colors.black,
            foregroundColor: Colors.white,
            iconTheme: const IconThemeData(color: Colors.white),
            title: const Text('Move and zoom',
                style: TextStyle(color: Colors.white)),
          ),
          body: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(child: Center(child: _buildPhoto())),
                      const SizedBox(height: 16),
                      MainButton(
                        label: 'Use photo',
                        busy: _busy,
                        onTap: _image == null || _failed ? null : _use,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );

  Widget _buildPhoto() {
    if (_failed) {
      return const Text('Could not open that photo.',
          style: TextStyle(color: Colors.white));
    }
    final image = _image;
    if (image == null) return const CircularProgressIndicator();
    return Semantics(
      image: true,
      label: 'Your photo. Drag to move it, pinch to zoom.',
      child: FittedBox(
        child: SizedBox.square(
          dimension: _side,
          child: Stack(
            fit: StackFit.expand,
            children: [
              InteractiveViewer(
                transformationController: _view,
                constrained: false,
                minScale: 1,
                maxScale: 5,
                child: RawImage(
                  image: image,
                  width: image.width * _scale,
                  height: image.height * _scale,
                  fit: BoxFit.fill,
                  filterQuality: FilterQuality.medium,
                ),
              ),
              const IgnorePointer(
                child: CustomPaint(painter: _AroundCircle()),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AroundCircle extends CustomPainter {
  const _AroundCircle();

  @override
  void paint(Canvas canvas, Size size) {
    final window = Offset.zero & size;
    canvas
      ..drawPath(
        Path()
          ..fillType = PathFillType.evenOdd
          ..addRect(window)
          ..addOval(window),
        Paint()..color = Colors.black54,
      )
      ..drawOval(
        window.deflate(1),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = Colors.white,
      );
  }

  @override
  bool shouldRepaint(_AroundCircle old) => false;
}
