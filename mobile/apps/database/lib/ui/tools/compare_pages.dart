import 'dart:math' as math;

import 'package:database/ui/tools/page_images.dart';
import 'package:material_ui/material_ui.dart';

class ComparePages extends StatefulWidget {
  const ComparePages({super.key, required this.images});

  final List<PageImages> images;

  @override
  State<ComparePages> createState() => _ComparePagesState();
}

class _ComparePagesState extends State<ComparePages> {
  final _queue = PreviewQueue();

  @override
  Widget build(BuildContext context) => ListView.builder(
    cacheExtent: 0,
    itemCount: math.max(
      widget.images.first.document.pages.length,
      widget.images.last.document.pages.length,
    ),
    itemBuilder: (_, index) => _PagePair(
      images: widget.images,
      page: index,
      queue: _queue,
    ),
  );
}

class _PagePair extends StatefulWidget {
  const _PagePair({
    required this.images,
    required this.page,
    required this.queue,
  });

  final List<PageImages> images;
  final int page;
  final PreviewQueue queue;

  @override
  State<_PagePair> createState() => _PagePairState();
}

class _PagePairState extends State<_PagePair> {
  final _transform = TransformationController();
  double _sharpness = 1;

  @override
  void dispose() {
    _transform.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Padding(
        padding: const EdgeInsets.all(8),
        child: Text('Page ${widget.page + 1}'),
      ),
      InteractiveViewer(
        transformationController: _transform,
        maxScale: 5,
        onInteractionEnd: (_) {
          // Transform the current pictures during the gesture. Request the
          // extra pixels once, after the user has chosen a zoom level.
          final scale = _transform.value.getMaxScaleOnAxis().clamp(1.0, 3.0);
          if (scale != _sharpness) setState(() => _sharpness = scale);
        },
        child: RepaintBoundary(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final image in widget.images)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: widget.page >= image.document.pages.length
                        ? const Text('No page')
                        : AspectRatio(
                            aspectRatio: image.document.pages[widget.page].aspectRatio,
                            child: PagePicture(
                              images: image,
                              page: widget.page,
                              sharpness: _sharpness,
                              queue: widget.queue,
                            ),
                          ),
                  ),
                ),
            ],
          ),
        ),
      ),
    ],
  );
}
