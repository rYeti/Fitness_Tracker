import 'dart:typed_data';

import 'package:flutter/material.dart';

import 'package:ForgeForm/feature/gym_tracking/data/catalogue_images.dart';
import 'package:ForgeForm/l10n/app_localizations.dart';

/// A built-in exercise's start and end position, side by side, with the gap
/// below them included.
///
/// Nothing at all where there are no pictures to show: a custom exercise, a
/// build with no picture host, or one that fails to load (offline and never
/// seen). The description still says what the exercise is, so a failure is
/// not worth an error. docs/built-in-exercise-images.md §5.
class ExerciseImages extends StatefulWidget {
  const ExerciseImages({super.key, required this.imageKey, this.images});

  /// The exercise's `imageUrl`: a picture key, or anything else to show none.
  final String? imageKey;

  /// For tests; the app shares one.
  final CatalogueImages? images;

  @override
  State<ExerciseImages> createState() => _ExerciseImagesState();
}

class _ExerciseImagesState extends State<ExerciseImages> {
  static final _shared = CatalogueImages();

  List<Future<Uint8List>>? _frames;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void didUpdateWidget(ExerciseImages old) {
    super.didUpdateWidget(old);
    if (old.imageKey != widget.imageKey) _start();
  }

  void _start() {
    final images = widget.images ?? _shared;
    _failed = false;
    _frames = images.urlsFor(widget.imageKey)?.map(images.load).toList();
  }

  /// Called while building, so the collapse waits for the next frame.
  void _fail() {
    if (_failed) return;
    _failed = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  Widget build(BuildContext context) {
    final frames = _frames;
    if (frames == null || _failed) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context)!;

    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        children: [
          Expanded(child: _frame(frames[0], l10n.exerciseImageStart)),
          const SizedBox(width: 8),
          Expanded(child: _frame(frames[1], l10n.exerciseImageEnd)),
        ],
      ),
    );
  }

  Widget _frame(Future<Uint8List> bytes, String label) {
    final placeholder = ColoredBox(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
    );
    return AspectRatio(
      aspectRatio: 3 / 2, // the source photos' shape (850 × 567)
      child: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: FutureBuilder<Uint8List>(
          future: bytes,
          builder: (context, snapshot) {
            if (snapshot.hasError) _fail();
            final data = snapshot.data;
            if (data == null) return placeholder;
            return Image.memory(
              data,
              fit: BoxFit.cover,
              semanticLabel: label,
              errorBuilder: (_, __, ___) {
                _fail();
                return placeholder;
              },
            );
          },
        ),
      ),
    );
  }
}
