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
      duration: const Duration(milliseconds: 500),
    );
    _fadeAnim = CurvedAnimation(parent: _fadeCtrl, curve: Curves.easeOut);
    _slideAnim = Tween<Offset>(
      begin: const Offset(0, 0.12),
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

    return Scaffold(
      backgroundColor: scheme.surface,
      appBar: AppBar(
        title: const Text('Detection Result'),
        centerTitle: true,
        backgroundColor: scheme.primary,
        foregroundColor: scheme.onPrimary,
        elevation: 0,
      ),
      body: FadeTransition(
        opacity: _fadeAnim,
        child: SlideTransition(
          position: _slideAnim,
          child: Column(
            children: [
              // ── Annotated image ──────────────────────────────────────────
              Expanded(
                flex: 3,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: InteractiveViewer(
                      minScale: 0.5,
                      maxScale: 8.0,
                      child: Image.memory(
                        widget.imageBytes,
                        fit: BoxFit.contain,
                      ),
                    ),
                  ),
                ),
              ),

              // ── Bottom Controls ──────────────────────────────────────────
              Flexible(
                flex: 2,
                child: SingleChildScrollView(
                  physics: const BouncingScrollPhysics(),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // ── Count card ───────────────────────────────────────────────
                      Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 8),
                        child: _CountCard(count: count, scheme: scheme),
                      ),

                      // ── Detection list ───────────────────────────────────────────
                      if (widget.detections.isNotEmpty)
                        SizedBox(
                          height: 120, // Slightly more height for the chips
                          child: ListView.separated(
                            padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                            scrollDirection: Axis.horizontal,
                            itemCount: widget.detections.length,
                            separatorBuilder: (_, __) =>
                                const SizedBox(width: 10),
                            itemBuilder: (ctx, i) => _DetectionChip(
                              index: i + 1,
                              detection: widget.detections[i],
                              scheme: scheme,
                            ),
                          ),
                        ),

                      // ── Go back button ───────────────────────────────────────────
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                        child: SizedBox(
                          width: double.infinity,
                          child: FilledButton.icon(
                            onPressed: () => Navigator.pop(context),
                            icon: const Icon(Icons.arrow_back_rounded),
                            label: const Text('Analyse Another Photo'),
                            style: FilledButton.styleFrom(
                              backgroundColor: scheme.primary,
                              foregroundColor: scheme.onPrimary,
                              padding: const EdgeInsets.symmetric(vertical: 16),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Count summary card ───────────────────────────────────────────────────────

class _CountCard extends StatelessWidget {
  final int count;
  final ColorScheme scheme;

  const _CountCard({required this.count, required this.scheme});

  @override
  Widget build(BuildContext context) {
    final hasDetections = count > 0;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      decoration: BoxDecoration(
        color: hasDetections
            ? scheme.primaryContainer
            : scheme.errorContainer,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: hasDetections
                  ? scheme.primary.withAlpha(30)
                  : scheme.error.withAlpha(30),
              shape: BoxShape.circle,
            ),
            child: Icon(
              hasDetections
                  ? Icons.inventory_2_rounded
                  : Icons.search_off_rounded,
              size: 28,
              color: hasDetections
                  ? scheme.onPrimaryContainer
                  : scheme.onErrorContainer,
            ),
          ),
          const SizedBox(width: 16),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                hasDetections ? '$count basket${count > 1 ? 's' : ''} detected' : 'No baskets detected',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: hasDetections
                      ? scheme.onPrimaryContainer
                      : scheme.onErrorContainer,
                ),
              ),
              Text(
                hasDetections
                    ? 'Tap a chip below for confidence scores'
                    : 'Try a clearer photo or adjust the angle',
                style: TextStyle(
                  fontSize: 12,
                  color: (hasDetections
                          ? scheme.onPrimaryContainer
                          : scheme.onErrorContainer)
                      .withAlpha(180),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ─── Per-detection chip ───────────────────────────────────────────────────────

class _DetectionChip extends StatelessWidget {
  final int index;
  final Detection detection;
  final ColorScheme scheme;

  const _DetectionChip({
    required this.index,
    required this.detection,
    required this.scheme,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 120,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.secondaryContainer,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            '#$index',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: scheme.onSecondaryContainer,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            detection.label,
            style: TextStyle(
              fontSize: 11,
              color: scheme.onSecondaryContainer.withAlpha(180),
            ),
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 6),
          LinearProgressIndicator(
            value: detection.confidence,
            backgroundColor: scheme.onSecondaryContainer.withAlpha(30),
            color: scheme.primary,
            borderRadius: BorderRadius.circular(4),
          ),
          const SizedBox(height: 4),
          Text(
            '${(detection.confidence * 100).toStringAsFixed(1)}%',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: scheme.primary,
            ),
          ),
        ],
      ),
    );
  }
}
