import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

class DrawingCanvas extends StatefulWidget {
  final String title;
  final String instructions;
  final Map<String, dynamic> parameters;
  final Function(String base64Image) onSubmitDrawing;
  final VoidCallback onCancel;

  const DrawingCanvas({
    super.key,
    required this.title,
    required this.instructions,
    required this.parameters,
    required this.onSubmitDrawing,
    required this.onCancel,
  });

  @override
  State<DrawingCanvas> createState() => _DrawingCanvasState();
}

class _DrawingCanvasState extends State<DrawingCanvas> {
  final GlobalKey _canvasKey = GlobalKey();
  final List<Path> _paths = [];
  final List<Paint> _paints = [];
  Path _currentPath = Path();
  final Paint _currentPaint = Paint()
    ..color = Colors.black
    ..strokeWidth = 3.0
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;

  bool _isDrawing = false;

  void _onPanStart(DragStartDetails details) {
    setState(() {
      _isDrawing = true;
      _currentPath = Path();
      _currentPath.moveTo(details.localPosition.dx, details.localPosition.dy);
    });
  }

  void _onPanUpdate(DragUpdateDetails details) {
    if (_isDrawing) {
      setState(() {
        _currentPath.lineTo(details.localPosition.dx, details.localPosition.dy);
      });
    }
  }

  void _onPanEnd(DragEndDetails details) {
    if (_isDrawing) {
      setState(() {
        _isDrawing = false;
        _paths.add(Path.from(_currentPath));
        _paints.add(
          Paint()
            ..color = _currentPaint.color
            ..strokeWidth = _currentPaint.strokeWidth
            ..style = _currentPaint.style
            ..strokeCap = _currentPaint.strokeCap
            ..strokeJoin = _currentPaint.strokeJoin,
        );
        _currentPath = Path();
      });
    }
  }

  void _clearCanvas() {
    setState(() {
      _paths.clear();
      _paints.clear();
      _currentPath = Path();
      _isDrawing = false;
    });
  }

  Future<String> _captureCanvas() async {
    try {
      RenderRepaintBoundary boundary =
          _canvasKey.currentContext!.findRenderObject()
              as RenderRepaintBoundary;
      ui.Image image = await boundary.toImage(pixelRatio: 2.0);
      ByteData? byteData = await image.toByteData(
        format: ui.ImageByteFormat.png,
      );
      Uint8List pngBytes = byteData!.buffer.asUint8List();
      String base64Image = base64Encode(pngBytes);
      return base64Image;
    } catch (e) {
      throw Exception('Failed to capture drawing: $e');
    }
  }

  Future<void> _submitDrawing() async {
    try {
      final base64Image = await _captureCanvas();
      widget.onSubmitDrawing(base64Image);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to submit drawing: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final timeFormat = widget.parameters['format'] as String? ?? '';
    final digitalTime = widget.parameters['digital_time'] as String? ?? '';

    return Scaffold(
      backgroundColor: Colors.black.withOpacity(0.8),
      body: Center(
        child: Container(
          width: MediaQuery.of(context).size.width * 0.9,
          height: MediaQuery.of(context).size.height * 0.8,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.3),
                blurRadius: 20,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: Column(
            children: [
              // Header
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: Colors.blue.shade50,
                  borderRadius: const BorderRadius.only(
                    topLeft: Radius.circular(20),
                    topRight: Radius.circular(20),
                  ),
                ),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          widget.title,
                          style: const TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.bold,
                            color: Colors.black87,
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close),
                          onPressed: widget.onCancel,
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      widget.instructions,
                      style: const TextStyle(fontSize: 16, color: Colors.grey),
                      textAlign: TextAlign.center,
                    ),
                    if (timeFormat.isNotEmpty || digitalTime.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.blue.shade100,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          timeFormat.isNotEmpty ? timeFormat : digitalTime,
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: Colors.blue.shade700,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),

              // Drawing Canvas
              Expanded(
                child: Container(
                  margin: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: Colors.grey.shade50,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.grey.shade300),
                  ),
                  child: RepaintBoundary(
                    key: _canvasKey,
                    child: Container(
                      width: double.infinity,
                      height: double.infinity,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: GestureDetector(
                        onPanStart: _onPanStart,
                        onPanUpdate: _onPanUpdate,
                        onPanEnd: _onPanEnd,
                        child: CustomPaint(
                          painter: DrawingPainter(
                            paths: _paths,
                            paints: _paints,
                            currentPath: _currentPath,
                            currentPaint: _currentPaint,
                          ),
                          size: Size.infinite,
                        ),
                      ),
                    ),
                  ),
                ),
              ),

              // Controls
              Container(
                padding: const EdgeInsets.all(20),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    // Clear button
                    ElevatedButton.icon(
                      onPressed: _clearCanvas,
                      icon: const Icon(Icons.clear),
                      label: const Text('Clear'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.red.shade400,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 24,
                          vertical: 12,
                        ),
                      ),
                    ),

                    // Submit button
                    ElevatedButton.icon(
                      onPressed: _paths.isNotEmpty ? _submitDrawing : null,
                      icon: const Icon(Icons.check),
                      label: const Text('Submit Drawing'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.green.shade500,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 24,
                          vertical: 12,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class DrawingPainter extends CustomPainter {
  final List<Path> paths;
  final List<Paint> paints;
  final Path currentPath;
  final Paint currentPaint;

  DrawingPainter({
    required this.paths,
    required this.paints,
    required this.currentPath,
    required this.currentPaint,
  });

  @override
  void paint(Canvas canvas, Size size) {
    // Draw completed paths
    for (int i = 0; i < paths.length; i++) {
      if (i < paints.length) {
        canvas.drawPath(paths[i], paints[i]);
      }
    }

    // Draw current path being drawn
    if (currentPath.getBounds().size.width > 0 ||
        currentPath.getBounds().size.height > 0) {
      canvas.drawPath(currentPath, currentPaint);
    }
  }

  @override
  bool shouldRepaint(CustomPainter oldDelegate) => true;
}
