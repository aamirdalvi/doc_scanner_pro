// lib/crop_page.dart
import 'dart:typed_data';

import 'package:crop_your_image/crop_your_image.dart';
import 'package:flutter/material.dart';

class CropPage extends StatefulWidget {
  final Uint8List imageBytes;

  const CropPage({super.key, required this.imageBytes});

  @override
  State<CropPage> createState() => _CropPageState();
}

class _CropPageState extends State<CropPage> {
  final CropController _controller = CropController();
  bool _cropping = false;

  void _startCrop() {
    if (_cropping) return;
    setState(() => _cropping = true);
    _controller.crop(); // triggers onCropped
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        elevation: 0,
        title: const Text(
          'Adjust crop',
          style: TextStyle(
            fontWeight: FontWeight.w600,
          ),
        ),
        centerTitle: true,
      ),
      body: Stack(
        children: [
          Column(
            children: [
              const SizedBox(height: 12),

              // ==== CENTERED CROP AREA (NOT TOUCHING SCREEN EDGES) ====
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final boxWidth = constraints.maxWidth * 0.85;
                    final boxHeight = constraints.maxHeight * 0.65;

                    return Center(
                      child: SizedBox(
                        width: boxWidth,
                        height: boxHeight,
                        child: Crop(
                          image: widget.imageBytes,
                          controller: _controller,

                          // Visual styling
                          baseColor: Colors.black,
                          maskColor: Colors.black.withOpacity(0.6),
                          radius: 20,

                          // 🔓 Freeform crop (no fixed aspectRatio)
                          interactive: true, // pinch + drag + resize

                          onCropped: (result) {
                            setState(() => _cropping = false);

                            if (result is CropSuccess) {
                              Navigator.of(context)
                                  .pop<Uint8List>(result.croppedImage);
                            } else if (result is CropFailure) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('Crop failed. Please try again.'),
                                ),
                              );
                            }
                          },
                        ),
                      ),
                    );
                  },
                ),
              ),

              // Hint text
              Padding(
                padding: const EdgeInsets.only(
                  top: 8,
                  left: 16,
                  right: 16,
                  bottom: 4,
                ),
                child: Text(
                  'Pinch to zoom, drag to move, drag edges to resize.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.white.withOpacity(0.8),
                    fontSize: 12,
                  ),
                ),
              ),

              // ==== BOTTOM CONTROL BAR (BANKING STYLE) ====
              SafeArea(
                top: false,
                child: Container(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                  decoration: BoxDecoration(
                    color: Colors.black.withOpacity(0.9),
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(18),
                    ),
                    border: Border.all(
                      color: Colors.white.withOpacity(0.18),
                    ),
                  ),
                  child: Row(
                    children: [
                      TextButton(
                        onPressed:
                            _cropping ? null : () => Navigator.pop(context),
                        child: const Text(
                          'Cancel',
                          style: TextStyle(
                            color: Colors.white70,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                      const Spacer(),
                      ElevatedButton(
                        onPressed: _cropping ? null : _startCrop,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.white,
                          foregroundColor: Colors.black,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 26,
                            vertical: 10,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(26),
                          ),
                        ),
                        child: const Text(
                          'Done',
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 15,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),

          // Loading overlay when crop() is processing
          if (_cropping)
            Container(
              color: Colors.black38,
              child: const Center(
                child: CircularProgressIndicator(color: Colors.white),
              ),
            ),
        ],
      ),
    );
  }
}