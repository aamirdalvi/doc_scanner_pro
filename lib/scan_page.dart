// lib/scan_page.dart
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:camera/camera.dart';
import 'package:cross_file/cross_file.dart';
import 'package:flutter/material.dart';
import 'package:google_mlkit_object_detection/google_mlkit_object_detection.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image/image.dart' as img_pkg;
import 'package:path_provider/path_provider.dart';

import 'crop_page.dart';
import 'edit_info_page.dart';

enum ScanMode { card, pan, document }

class CropArtifacts {
  final File color;
  final File ocr;
  final File thumb;
  CropArtifacts({required this.color, required this.ocr, required this.thumb});
}

class ScanPage extends StatefulWidget {
  final List<CameraDescription> cameras;
  final ScanMode mode;
  const ScanPage({super.key, required this.cameras, required this.mode});

  @override
  State<ScanPage> createState() => _ScanPageState();
}

class _ScanPageState extends State<ScanPage> {
  CameraController? _controller;
  bool _initializing = true;

  final TextRecognizer _textRecognizer = TextRecognizer();
  FlashMode _flash = FlashMode.off;
  String _hud = 'Tap "Scan" to capture';

  final double _guideW = 300;
  final double _guideH = 180;

  @override
  void initState() {
    super.initState();
    _initCamera();
  }

  Future<void> _initCamera() async {
    try {
      final back = widget.cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
        orElse: () => widget.cameras.first,
      );
      _controller = CameraController(
        back,
        ResolutionPreset.medium,
        enableAudio: false,
      );
      await _controller!.initialize();
      await _controller!.setFlashMode(_flash);

      if (!mounted) return;
      setState(() {
        _initializing = false;
        _hud = switch (widget.mode) {
          ScanMode.card => 'Align your card within the frame, then tap Scan',
          ScanMode.pan => 'Align your PAN within the frame, then tap Scan',
          ScanMode.document =>
            'Align the document within the frame, then tap Scan',
        };
      });
    } catch (e) {
      setState(() => _hud = 'Camera init error: $e');
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    _textRecognizer.close();
    super.dispose();
  }

  // ------------------- CAPTURE + CROP + OCR -------------------

  Future<void> _singleShotScan() async {
    if (_controller == null || !_controller!.value.isInitialized) return;
    try {
      setState(() => _hud = 'Capturing…');

      final rawPhoto = await _controller!.takePicture();
      File file = File(rawPhoto.path);
      final bytes = await file.readAsBytes();

      final croppedBytes = await Navigator.push<Uint8List>(
        context,
        MaterialPageRoute(
          builder: (_) => CropPage(imageBytes: bytes),
        ),
      );

      if (croppedBytes == null) {
        setState(() =>
            _hud = 'Scan cancelled. Align and tap Scan again when ready.');
        return;
      }

      final dir = await getTemporaryDirectory();
      final croppedFile = File(
        '${dir.path}/sc_${DateTime.now().millisecondsSinceEpoch}.jpg',
      )..writeAsBytesSync(croppedBytes);
      file = croppedFile;

      Rect? box;
      if (widget.mode != ScanMode.document) {
        try {
          box = await _detectCardBox(file);
        } catch (_) {}
      }

      final art = await _cropAndEnhance(file, box: box);

      final texts = <RecognizedText>[
        await _textRecognizer
            .processImage(InputImage.fromFilePath(art.ocr.path)),
        await _textRecognizer
            .processImage(InputImage.fromFilePath(art.color.path)),
      ];

      final mergedText = texts.map((t) => t.text).join('\n');
      final parsed = _parseByMode(mergedText, widget.mode);
      parsed['__thumb'] = art.thumb.path;

      final docType = switch (widget.mode) {
        ScanMode.card => 'card',
        ScanMode.pan => 'pan',
        ScanMode.document => (parsed['pan']?.isNotEmpty ?? false)
            ? 'pan'
            : ((parsed['card_number']?.isNotEmpty ?? false)
                ? 'card'
                : 'document'),
      };

      if (!mounted) return;

      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => EditInfoPage(
            parsed: parsed,
            photo: XFile(art.color.path),
            docType: docType,
          ),
        ),
      );

      setState(() => _hud = 'Done. You can scan again.');
    } catch (e) {
      setState(() => _hud = 'Scan error: $e');
    }
  }

  Future<Rect?> _detectCardBox(File photoFile) async {
    final options = ObjectDetectorOptions(
      mode: DetectionMode.single,
      classifyObjects: false,
      multipleObjects: true,
    );
    final detector = ObjectDetector(options: options);
    final input = InputImage.fromFilePath(photoFile.path);

    try {
      final objects = await detector.processImage(input);
      if (objects.isEmpty) return null;

      Rect? best;
      double bestScore = 0;
      for (final obj in objects) {
        final r = obj.boundingBox;
        final area = r.width * r.height;
        final ar = (r.width / r.height).abs();
        if (ar > 0.5 && ar < 2.7) {
          final arScore = (1.7 - (ar - 1.7).abs()).clamp(0.0, 1.0);
          final score = area * (0.6 + 0.4 * arScore);
          if (score > bestScore) {
            bestScore = score;
            best = r;
          }
        }
      }
      return best;
    } finally {
      detector.close();
    }
  }

  Future<CropArtifacts> _cropAndEnhance(File f, {Rect? box}) async {
    final bytes = await f.readAsBytes();
    final src = img_pkg.decodeImage(bytes);
    if (src == null) {
      return CropArtifacts(color: f, ocr: f, thumb: f);
    }

    img_pkg.Image base;
    if (box != null) {
      final padW = (box.width * 0.06).toInt();
      final padH = (box.height * 0.06).toInt();
      final left = (box.left - padW).clamp(0, src.width - 1).toInt();
      final top = (box.top - padH).clamp(0, src.height - 1).toInt();
      final right = (box.right + padW).clamp(1, src.width).toInt();
      final bottom = (box.bottom + padH).clamp(1, src.height).toInt();
      final w = (right - left).clamp(1, src.width);
      final h = (bottom - top).clamp(1, src.height);
      base = img_pkg.copyCrop(src, x: left, y: top, width: w, height: h);
    } else {
      const targetAr = 1.585;
      int w = src.width;
      int h = (w / targetAr).round();
      if (h > src.height) {
        h = src.height;
        w = (h * targetAr).round();
      }
      final left = ((src.width - w) / 2).round();
      final top = ((src.height - h) / 2).round();
      base = img_pkg.copyCrop(src, x: left, y: top, width: w, height: h);
    }

    final colorResized = img_pkg.copyResize(base, width: 1400);

    final gray = img_pkg.grayscale(colorResized);
    final binary = _globalThreshold(gray, 150);

    final dir = await getTemporaryDirectory();
    final ts = DateTime.now().millisecondsSinceEpoch;

    final colorFile = File('${dir.path}/c_$ts.jpg')
      ..writeAsBytesSync(img_pkg.encodeJpg(colorResized, quality: 92));

    final ocrFile = File('${dir.path}/o_$ts.jpg')
      ..writeAsBytesSync(img_pkg.encodeJpg(binary, quality: 92));

    final thumbImg = img_pkg.copyResize(colorResized, width: 600);
    final thumbFile = File('${dir.path}/t_$ts.jpg')
      ..writeAsBytesSync(img_pkg.encodeJpg(thumbImg, quality: 88));

    return CropArtifacts(color: colorFile, ocr: ocrFile, thumb: thumbFile);
  }

  img_pkg.Image _globalThreshold(img_pkg.Image src, int t) {
    final out = img_pkg.Image.from(src);
    for (int y = 0; y < out.height; y++) {
      for (int x = 0; x < out.width; x++) {
        final p = out.getPixel(x, y);
        final r = p.r, g = p.g, b = p.b;
        final lum = ((0.299 * r) + (0.587 * g) + (0.114 * b)).toInt();
        final v = lum >= t ? 255 : 0;
        out.setPixelRgba(x, y, v, v, v, 255);
      }
    }
    return out;
  }

  Map<String, String> _parseByMode(String text, ScanMode mode) {
    final out = <String, String>{};
    final upper = text.replaceAll('\n', ' ').toUpperCase();

    String fixDigits(String s) => s
        .replaceAll('O', '0')
        .replaceAll('Q', '0')
        .replaceAll('D', '0')
        .replaceAll('I', '1')
        .replaceAll('L', '1')
        .replaceAll('|', '1')
        .replaceAll('S', '5')
        .replaceAll('\$', '5')
        .replaceAll('B', '8')
        .replaceAll('Z', '2');

    if (mode == ScanMode.card || mode == ScanMode.document) {
      final fixed = fixDigits(upper);
      final cardReg = RegExp(r'\b(?:\d[ -]?){13,19}\b');
      final mCard = cardReg.firstMatch(fixed);
      if (mCard != null) {
        final digits = mCard.group(0)!.replaceAll(RegExp(r'[^0-9]'), '');
        if (digits.length >= 13 && digits.length <= 19) {
          out['card_number'] = digits;
        }
      }

      final expReg = RegExp(r'\b(0[1-9]|1[0-2])[/\-\.](\d{2}|\d{4})\b');
      final mExp = expReg.firstMatch(upper);
      if (mExp != null) {
        final mm = mExp.group(1)!.padLeft(2, '0');
        final yyRaw = mExp.group(2)!;
        final yy = yyRaw.length == 4 ? yyRaw.substring(2) : yyRaw.padLeft(2, '0');
        out['expiry'] = '$mm/$yy';
      }
    }

    if (mode == ScanMode.pan || mode == ScanMode.document) {
      final noSpace = upper.replaceAll(' ', '');
      final panStrict = RegExp(r'\b([A-Z]{5}\d{4}[A-Z])\b');
      final mPanStrict = panStrict.firstMatch(noSpace);
      if (mPanStrict != null) {
        out['pan'] = mPanStrict.group(0)!;
      } else {
        final panLoose = RegExp(r'\b([A-Z]{5})\s*(\d{4})\s*([A-Z])\b');
        final mPanLoose = panLoose.firstMatch(upper);
        if (mPanLoose != null) {
          out['pan'] =
              '${mPanLoose.group(1)}${mPanLoose.group(2)}${mPanLoose.group(3)}';
        }
      }

      final dobReg =
          RegExp(r'\b(0[1-9]|[12]\d|3[01])[/\-\.](0[1-9]|1[0-2])[/\-\.](\d{4})\b');
      final mDob = dobReg.firstMatch(upper);
      if (mDob != null) {
        out['dob'] = '${mDob.group(1)}/${mDob.group(2)}/${mDob.group(3)}';
      }
    }

    final name = RegExp(r'\b[A-Z][A-Z ]{3,30}\b').firstMatch(upper);
    if (name != null) out['name'] = name.group(0)!.trim();

    return out;
  }

  Future<void> _toggleFlash() async {
    if (_controller == null) return;
    final next = _flash == FlashMode.off ? FlashMode.torch : FlashMode.off;
    try {
      await _controller!.setFlashMode(next);
      setState(() => _flash = next);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    if (_initializing || _controller == null || !_controller!.value.isInitialized) {
      return const Scaffold(
        backgroundColor: Colors.black,
        body: Center(child: CircularProgressIndicator(color: Colors.white)),
      );
    }

    final title = switch (widget.mode) {
      ScanMode.card => 'Scan Card',
      ScanMode.pan => 'Scan PAN',
      ScanMode.document => 'Scan Document',
    };

    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          Positioned.fill(
            child: CameraPreview(_controller!),
          ),

          // Dark gradient overlay
          Positioned.fill(
            child: Container(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    Colors.black54,
                    Colors.transparent,
                    Colors.black87,
                  ],
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                ),
              ),
            ),
          ),

          // Top app bar overlay
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
              child: Row(
                children: [
                  IconButton(
                    icon: const Icon(Icons.arrow_back_rounded,
                        color: Colors.white),
                    onPressed: () => Navigator.pop(context),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    title,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    tooltip: _flash == FlashMode.off ? 'Flash On' : 'Flash Off',
                    icon: Icon(
                      _flash == FlashMode.off
                          ? Icons.flash_off_rounded
                          : Icons.flash_on_rounded,
                      color: Colors.white,
                    ),
                    onPressed: _toggleFlash,
                  ),
                ],
              ),
            ),
          ),

          // Center scan frame (glass-like border)
          Center(
            child: Container(
              width: _guideW,
              height: _guideH,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: Colors.white.withOpacity(0.9),
                  width: 1.6,
                ),
                color: Colors.black.withOpacity(0.15),
              ),
            ),
          ),

          // HUD text above button
          Positioned(
            bottom: 140,
            left: 24,
            right: 24,
            child: Text(
              _hud,
              style: TextStyle(
                color: Colors.white.withOpacity(0.9),
                fontSize: 13,
              ),
              textAlign: TextAlign.center,
            ),
          ),

          // Bottom glass control bar
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: SafeArea(
              top: false,
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                  decoration: BoxDecoration(
                    color: Colors.black.withOpacity(0.55),
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(
                      color: Colors.white.withOpacity(0.2),
                    ),
                  ),
                  child: Row(
                    children: [
                      // Mode label
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Mode',
                            style: TextStyle(
                              color: Colors.white.withOpacity(0.5),
                              fontSize: 11,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            switch (widget.mode) {
                              ScanMode.card => 'Card scanning',
                              ScanMode.pan => 'PAN scanning',
                              ScanMode.document => 'Document scanning',
                            },
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                      const Spacer(),
                      ElevatedButton.icon(
                        onPressed: _singleShotScan,
                        icon: const Icon(Icons.camera_alt_rounded, size: 20),
                        label: const Text(
                          'Scan',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.white,
                          foregroundColor: Colors.black,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(28),
                          ),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 24,
                            vertical: 10,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}