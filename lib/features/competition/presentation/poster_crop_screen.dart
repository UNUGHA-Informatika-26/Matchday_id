import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../../../app/theme/app_colors.dart';

/// A lightweight, cross-platform poster cropper that uses Flutter's renderer
/// instead of adding a native image-cropping dependency.
class PosterCropScreen extends StatefulWidget {
  const PosterCropScreen({super.key, required this.imageBytes});

  final Uint8List imageBytes;

  @override
  State<PosterCropScreen> createState() => _PosterCropScreenState();
}

class _PosterCropScreenState extends State<PosterCropScreen> {
  static const _aspectRatio = 16 / 9;

  final _cropKey = GlobalKey();
  final _transform = TransformationController();
  Size? _sourceSize;
  Size? _lastViewportSize;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _readImageSize();
  }

  @override
  void dispose() {
    _transform.dispose();
    super.dispose();
  }

  Future<void> _readImageSize() async {
    try {
      final codec = await ui.instantiateImageCodec(widget.imageBytes);
      final frame = await codec.getNextFrame();
      final size = Size(
        frame.image.width.toDouble(),
        frame.image.height.toDouble(),
      );
      frame.image.dispose();
      codec.dispose();
      if (mounted) setState(() => _sourceSize = size);
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'Foto ini tidak dapat dibuka. Pilih gambar lain.',
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Atur potongan poster'),
      actions: [
        TextButton.icon(
          onPressed: _sourceSize == null || _saving ? null : _resetPosition,
          icon: const Icon(Icons.restart_alt),
          label: const Text('Atur ulang'),
        ),
      ],
    ),
    bottomNavigationBar: SafeArea(
      minimum: const EdgeInsets.fromLTRB(16, 8, 16, 12),
      child: FilledButton.icon(
        onPressed: _sourceSize == null || _saving ? null : _useCrop,
        icon: _saving
            ? const SizedBox.square(
                dimension: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Icon(Icons.check),
        label: Text(_saving ? 'Menyiapkan foto…' : 'Gunakan foto ini'),
      ),
    ),
    body: SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Geser foto untuk memilih bagian terbaik. Cubit untuk memperbesar atau memperkecil.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.secondaryText),
            ),
            const SizedBox(height: 18),
            Expanded(
              child: Center(
                child: _error != null
                    ? Text(
                        _error!,
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: AppColors.error),
                      )
                    : _sourceSize == null
                    ? const CircularProgressIndicator()
                    : LayoutBuilder(
                        builder: (context, constraints) =>
                            _buildCropViewport(constraints, _sourceSize!),
                      ),
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              'Hasil disimpan sebagai poster 16:9.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: AppColors.secondaryText),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _buildCropViewport(BoxConstraints constraints, Size source) {
    final width = math.min(
      constraints.maxWidth,
      constraints.maxHeight * _aspectRatio,
    );
    final height = width / _aspectRatio;
    if (width <= 0 || height <= 0) return const SizedBox.shrink();

    final viewport = Size(width, height);
    final coverScale = math.max(width / source.width, height / source.height);
    final imageWidth = source.width * coverScale;
    final imageHeight = source.height * coverScale;
    if (_lastViewportSize != viewport) {
      _lastViewportSize = viewport;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _transform.value = Matrix4.translationValues(
            (viewport.width - imageWidth) / 2,
            (viewport.height - imageHeight) / 2,
            0,
          );
        }
      });
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: SizedBox.fromSize(
        size: viewport,
        child: Stack(
          fit: StackFit.expand,
          children: [
            RepaintBoundary(
              key: _cropKey,
              child: ClipRect(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    const ColoredBox(color: Colors.black),
                    InteractiveViewer(
                      transformationController: _transform,
                      constrained: false,
                      minScale: 1,
                      maxScale: 4,
                      boundaryMargin: EdgeInsets.zero,
                      clipBehavior: Clip.hardEdge,
                      child: Image.memory(
                        widget.imageBytes,
                        width: imageWidth,
                        height: imageHeight,
                        fit: BoxFit.fill,
                        filterQuality: FilterQuality.medium,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  border: Border.all(color: Colors.white, width: 2),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _resetPosition() {
    _lastViewportSize = null;
    setState(() {});
  }

  Future<void> _useCrop() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final boundary = _cropKey.currentContext?.findRenderObject();
      if (boundary is! RenderRepaintBoundary) {
        throw StateError('Crop canvas is not ready.');
      }
      final image = await boundary.toImage(pixelRatio: 2);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      if (data == null) throw StateError('Unable to encode the crop.');
      if (mounted) {
        Navigator.of(context)
            .pop(Uint8List.fromList(data.buffer.asUint8List()));
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Foto gagal diproses. Coba pilih gambar lain.');
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }
}
