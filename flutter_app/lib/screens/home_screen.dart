import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../services/detector.dart';
import 'result_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.detector});

  final FishDetector detector;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen>
    with SingleTickerProviderStateMixin {
  File? _image;
  bool _loadingImage = false;
  bool _inferring = false;
  String _inferringLabel = 'Analysing photo…';

  final ImagePicker _picker = ImagePicker();

  late final AnimationController _fadeController;
  late final Animation<double> _fadeAnimation;

  @override
  void initState() {
    super.initState();
    _fadeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 400),
    );
    _fadeAnimation = CurvedAnimation(
      parent: _fadeController,
      curve: Curves.easeIn,
    );
  }

  @override
  void dispose() {
    _fadeController.dispose();
    widget.detector.dispose();
    super.dispose();
  }

  // ─── Pick image from camera / gallery ─────────────────────────────────────
  Future<void> _pickImage(ImageSource source) async {
    try {
      setState(() => _loadingImage = true);
      final XFile? picked = await _picker.pickImage(
        source: source,
        imageQuality: 95,
      );
      if (picked != null && mounted) {
        setState(() {
          _image = File(picked.path);
          _loadingImage = false;
        });
        _fadeController
          ..reset()
          ..forward();
      } else {
        if (mounted) setState(() => _loadingImage = false);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _loadingImage = false);
        _showError('Could not use camera — please check app permissions.');
      }
    }
  }

  // ─── Run TFLite inference ──────────────────────────────────────────────────
  Future<void> _runInference() async {
    if (_image == null || !mounted) return;

    setState(() {
      _inferring = true;
      _inferringLabel = 'Loading model…';
    });

    try {
      // Slight delay so the first label ("Loading model…") is visible
      await Future<void>.delayed(const Duration(milliseconds: 300));
      if (mounted) setState(() => _inferringLabel = 'Running detection…');

      final result = await widget.detector.detect(_image!);

      if (mounted) setState(() => _inferringLabel = 'Almost done…');
      await Future<void>.delayed(const Duration(milliseconds: 200));

      if (!mounted) return;

      setState(() => _inferring = false);

      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ResultScreen(
            imageBytes: result.annotatedImageBytes,
            detections: result.detections,
          ),
        ),
      );
    } catch (e) {
      if (mounted) {
        setState(() => _inferring = false);
        _showError('Detection failed: $e');
      }
    }
  }

  void _clearImage() {
    setState(() => _image = null);
    _fadeController.reset();
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Theme.of(context).colorScheme.error,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        margin: const EdgeInsets.all(16),
      ),
    );
  }

  void _showSourceSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        final scheme = Theme.of(ctx).colorScheme;
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 36,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 20),
                  decoration: BoxDecoration(
                    color: scheme.outlineVariant,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                Text(
                  'Select Image Source',
                  style: Theme.of(ctx).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    Expanded(
                      child: _SourceCard(
                        icon: Icons.camera_alt_rounded,
                        label: 'Camera',
                        subtitle: 'Take a photo',
                        color: scheme.primary,
                        onTap: () {
                          Navigator.pop(ctx);
                          _pickImage(ImageSource.camera);
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _SourceCard(
                        icon: Icons.photo_library_rounded,
                        label: 'Gallery',
                        subtitle: 'Choose existing',
                        color: scheme.tertiary,
                        onTap: () {
                          Navigator.pop(ctx);
                          _pickImage(ImageSource.gallery);
                        },
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final hasImage = _image != null;
    final busy = _loadingImage || _inferring;

    return Stack(
      children: [
        Scaffold(
          backgroundColor: scheme.surface,
          appBar: AppBar(
            title: const Text('Fish Basket Counter'),
            centerTitle: true,
            backgroundColor: scheme.primary,
            foregroundColor: scheme.onPrimary,
            elevation: 0,
            actions: [
              if (hasImage && !busy)
                Tooltip(
                  message: 'Clear image',
                  child: IconButton(
                    icon: const Icon(Icons.delete_outline_rounded),
                    onPressed: _clearImage,
                  ),
                ),
            ],
          ),
          body: _loadingImage
              ? _SimpleLoading(
                  label: 'Loading image…',
                  scheme: scheme,
                )
              : hasImage
                  ? FadeTransition(
                      opacity: _fadeAnimation,
                      child: Column(
                        children: [
                          Expanded(child: _ImageDisplay(image: _image!)),
                          if (!busy)
                            Padding(
                              padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                              child: Row(
                                children: [
                                  // Change photo button
                                  OutlinedButton.icon(
                                    onPressed: _showSourceSheet,
                                    icon: const Icon(
                                        Icons.add_photo_alternate_rounded),
                                    label: const Text('Change'),
                                    style: OutlinedButton.styleFrom(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 20, vertical: 14),
                                      shape: RoundedRectangleBorder(
                                        borderRadius:
                                            BorderRadius.circular(14),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  // Process button
                                  Expanded(
                                    child: FilledButton.icon(
                                      onPressed: _runInference,
                                      icon: const Icon(
                                          Icons.play_arrow_rounded),
                                      label: const Text(
                                        'Process',
                                        style: TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      style: FilledButton.styleFrom(
                                        backgroundColor: scheme.primary,
                                        foregroundColor: scheme.onPrimary,
                                        padding: const EdgeInsets.symmetric(
                                            vertical: 14),
                                        shape: RoundedRectangleBorder(
                                          borderRadius:
                                              BorderRadius.circular(14),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    )
                  : _Placeholder(onTap: _showSourceSheet),
          floatingActionButton: (!hasImage && !busy)
              ? FloatingActionButton.extended(
                  onPressed: _showSourceSheet,
                  icon: const Icon(Icons.add_photo_alternate_rounded),
                  label: const Text('Pick Image'),
                  backgroundColor: scheme.primary,
                  foregroundColor: scheme.onPrimary,
                )
              : null,
        ),

        // ── Full-screen inference loading overlay ──────────────────────────
        if (_inferring)
          _InferenceLoadingOverlay(label: _inferringLabel, scheme: scheme),
      ],
    );
  }
}

// ─── Inference loading overlay ────────────────────────────────────────────────

class _InferenceLoadingOverlay extends StatefulWidget {
  final String label;
  final ColorScheme scheme;

  const _InferenceLoadingOverlay({
    required this.label,
    required this.scheme,
  });

  @override
  State<_InferenceLoadingOverlay> createState() =>
      _InferenceLoadingOverlayState();
}

class _InferenceLoadingOverlayState extends State<_InferenceLoadingOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulseCtrl;
  late final Animation<double> _pulseAnim;

  @override
  void initState() {
    super.initState();
    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat(reverse: true);
    _pulseAnim = Tween<double>(begin: 0.85, end: 1.0).animate(
      CurvedAnimation(parent: _pulseCtrl, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _pulseCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.black.withAlpha(160),
      child: Center(
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 40),
          padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 40),
          decoration: BoxDecoration(
            color: widget.scheme.surface,
            borderRadius: BorderRadius.circular(28),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withAlpha(80),
                blurRadius: 40,
                offset: const Offset(0, 16),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Pulsing icon
              ScaleTransition(
                scale: _pulseAnim,
                child: Container(
                  width: 90,
                  height: 90,
                  decoration: BoxDecoration(
                    color: widget.scheme.primaryContainer,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.psychology_rounded,
                    size: 48,
                    color: widget.scheme.primary,
                  ),
                ),
              ),
              const SizedBox(height: 28),
              Text(
                'AI Processing',
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  color: widget.scheme.onSurface,
                ),
              ),
              const SizedBox(height: 8),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 300),
                child: Text(
                  widget.label,
                  key: ValueKey(widget.label),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 14,
                    color: widget.scheme.onSurfaceVariant,
                  ),
                ),
              ),
              const SizedBox(height: 28),
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(
                  minHeight: 6,
                  backgroundColor: widget.scheme.primaryContainer,
                  color: widget.scheme.primary,
                ),
              ),
              const SizedBox(height: 20),
              Text(
                'YOLO11n — INT8 quantised',
                style: TextStyle(
                  fontSize: 11,
                  color: widget.scheme.onSurfaceVariant.withAlpha(130),
                  letterSpacing: 0.5,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Simple loading indicator ──────────────────────────────────────────────────

class _SimpleLoading extends StatelessWidget {
  final String label;
  final ColorScheme scheme;

  const _SimpleLoading({required this.label, required this.scheme});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          CircularProgressIndicator(color: scheme.primary),
          const SizedBox(height: 16),
          Text(label, style: TextStyle(color: scheme.onSurfaceVariant)),
        ],
      ),
    );
  }
}

// ─── Image display with zoom & pan ────────────────────────────────────────────

class _ImageDisplay extends StatelessWidget {
  final File image;

  const _ImageDisplay({required this.image});

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        InteractiveViewer(
          minScale: 0.5,
          maxScale: 6.0,
          child: Center(
            child: Image.file(
              image,
              fit: BoxFit.contain,
              key: ValueKey(image.path),
            ),
          ),
        ),
        Positioned(
          bottom: 80,
          left: 0,
          right: 0,
          child: Center(child: _ZoomHint()),
        ),
      ],
    );
  }
}

class _ZoomHint extends StatefulWidget {
  @override
  State<_ZoomHint> createState() => _ZoomHintState();
}

class _ZoomHintState extends State<_ZoomHint>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
      reverseDuration: const Duration(milliseconds: 800),
    );
    Future.delayed(const Duration(milliseconds: 800), () {
      if (mounted) {
        _ctrl.forward().then((_) {
          Future.delayed(const Duration(seconds: 2), () {
            if (mounted) _ctrl.reverse();
          });
        });
      }
    });
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: Colors.black54,
          borderRadius: BorderRadius.circular(20),
        ),
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.pinch_rounded, color: Colors.white, size: 18),
            SizedBox(width: 6),
            Text(
              'Pinch to zoom · Drag to pan',
              style: TextStyle(color: Colors.white, fontSize: 13),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Empty state placeholder ──────────────────────────────────────────────────

class _Placeholder extends StatelessWidget {
  final VoidCallback onTap;

  const _Placeholder({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 120,
              height: 120,
              decoration: BoxDecoration(
                color: scheme.primaryContainer,
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.image_search_rounded,
                size: 60,
                color: scheme.onPrimaryContainer,
              ),
            ),
            const SizedBox(height: 28),
            Text(
              'No Image Selected',
              style: textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w700,
                color: scheme.onSurface,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'Upload a photo of fish baskets\nand the AI will detect and count them.',
              textAlign: TextAlign.center,
              style: textTheme.bodyMedium?.copyWith(
                color: scheme.onSurfaceVariant,
                height: 1.6,
              ),
            ),
            const SizedBox(height: 32),
            OutlinedButton.icon(
              onPressed: onTap,
              icon: const Icon(Icons.add_photo_alternate_rounded),
              label: const Text('Pick Image'),
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(
                  horizontal: 28,
                  vertical: 14,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Source selection card ────────────────────────────────────────────────────

class _SourceCard extends StatelessWidget {
  final IconData icon;
  final String label;
  final String subtitle;
  final Color color;
  final VoidCallback onTap;

  const _SourceCard({
    required this.icon,
    required this.label,
    required this.subtitle,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 20),
        decoration: BoxDecoration(
          color: color.withAlpha(25),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: color.withAlpha(60)),
        ),
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: color.withAlpha(40),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: color, size: 30),
            ),
            const SizedBox(height: 10),
            Text(
              label,
              style: TextStyle(
                color: color,
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              subtitle,
              style: TextStyle(
                color: color.withAlpha(180),
                fontSize: 12,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
