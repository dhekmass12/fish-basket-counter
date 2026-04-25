import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../services/detector.dart';

class ResultScreen extends StatefulWidget {
  final Uint8List imageBytes;
  final List<Detection> detections;

  const ResultScreen({
    super.key,
    required this.imageBytes,
    required this.detections,
  });

  @override
  State<ResultScreen> createState() => _ResultScreenState();
}

class _ResultScreenState extends State<ResultScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _fadeCtrl;
  late final Animation<double> _fadeAnim;
  late final Animation<Offset> _slideAnim;

  @override
  void initState() {
    super.initState();
    _fadeCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 450),
    );
    _fadeAnim = CurvedAnimation(parent: _fadeCtrl, curve: Curves.easeOut);
    _slideAnim = Tween<Offset>(
      begin: const Offset(0, 0.08),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _fadeCtrl, curve: Curves.easeOutCubic));
    _fadeCtrl.forward();
  }

  @override
  void dispose() {
    _fadeCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final count = widget.detections.length;
    final hasDetections = count > 0;

    return Scaffold(
      backgroundColor: Colors.black,
      body: FadeTransition(
        opacity: _fadeAnim,
        child: Stack(
          fit: StackFit.expand,
          children: [
            // ── Full-screen annotated image ──────────────────────────────────
            InteractiveViewer(
              minScale: 0.5,
              maxScale: 8.0,
              child: Center(
                child: Image.memory(
                  widget.imageBytes,
                  fit: BoxFit.contain,
                ),
              ),
            ),

            // ── Translucent top bar ──────────────────────────────────────────
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: SafeArea(
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  child: Row(
                    children: [
                      // Back button
                      _GlassButton(
                        onTap: () => Navigator.pop(context),
                        child: const Icon(
                          Icons.arrow_back_rounded,
                          color: Colors.white,
                          size: 22,
                        ),
                      ),
                      const Spacer(),
                      // Title pill
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 7),
                        decoration: BoxDecoration(
                          color: Colors.black.withAlpha(140),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: const Text(
                          'Detection Result',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const Spacer(),
                      const SizedBox(width: 40),
                    ],
                  ),
                ),
              ),
            ),

            // ── Bottom panel: basket count + action ──────────────────────────
            Positioned(
              bottom: 0,
              left: 0,
              right: 0,
              child: SafeArea(
                child: SlideTransition(
                  position: _slideAnim,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // Count card
                        _BasketCountCard(
                          count: count,
                          hasDetections: hasDetections,
                          scheme: scheme,
                        ),
                        const SizedBox(height: 12),
                        // New photo button
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton.icon(
                            onPressed: () => Navigator.pop(context),
                            icon:
                                const Icon(Icons.add_photo_alternate_rounded),
                            label: const Text('Analyse Another Photo'),
                            style: FilledButton.styleFrom(
                              backgroundColor: scheme.primary,
                              foregroundColor: scheme.onPrimary,
                              padding:
                                  const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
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
      ),
    );
  }
}

// ─── Basket count card ────────────────────────────────────────────────────────

class _BasketCountCard extends StatelessWidget {
  final int count;
  final bool hasDetections;
  final ColorScheme scheme;

  const _BasketCountCard({
    required this.count,
    required this.hasDetections,
    required this.scheme,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      decoration: BoxDecoration(
        color: Colors.black.withAlpha(170),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: hasDetections
              ? const Color(0xFF00D2BE).withAlpha(180)
              : scheme.error.withAlpha(160),
          width: 1.5,
        ),
      ),
      child: Row(
        children: [
          // Count badge
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              color: hasDetections
                  ? const Color(0xFF00D2BE).withAlpha(30)
                  : scheme.error.withAlpha(30),
              shape: BoxShape.circle,
              border: Border.all(
                color: hasDetections
                    ? const Color(0xFF00D2BE)
                    : scheme.error,
                width: 2,
              ),
            ),
            child: Center(
              child: hasDetections
                  ? Text(
                      '$count',
                      style: TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.w900,
                        color: const Color(0xFF00D2BE),
                      ),
                    )
                  : Icon(Icons.search_off_rounded,
                      color: scheme.error, size: 28),
            ),
          ),
          const SizedBox(width: 16),
          // Text
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  hasDetections
                      ? 'Basket${count > 1 ? 's' : ''} Detected'
                      : 'No Baskets Detected',
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  hasDetections
                      ? '$count fish basket${count > 1 ? 's' : ''} found in this photo'
                      : 'Try a clearer photo or a different angle',
                  style: TextStyle(
                    fontSize: 13,
                    color: Colors.white.withAlpha(180),
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Glass-style icon button ──────────────────────────────────────────────────

class _GlassButton extends StatelessWidget {
  final VoidCallback onTap;
  final Widget child;

  const _GlassButton({required this.onTap, required this.child});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: Colors.black.withAlpha(140),
          shape: BoxShape.circle,
        ),
        child: Center(child: child),
      ),
    );
  }
}
