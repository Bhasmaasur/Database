import 'dart:isolate';
import 'dart:typed_data';

import 'package:database/services/workbench/vector_art.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

/// Compile off the UI thread without putting private XML in the asset cache.
class _Drawing extends BytesLoader {
  const _Drawing(this.bytes);
  final Uint8List bytes;
  @override
  Future<ByteData> loadBytes(BuildContext? context) async =>
      ByteData.sublistView(bytes);
  @override
  String toString() => 'Private drawing';
}

Future<_Drawing?> _compile(String xml) async {
  try {
    return _Drawing(await Isolate.run(() => compileDrawing(xml)));
  } catch (_) {
    // Invalid source is expected while editing. Handle it even if the
    // user has already left the preview before the worker finishes.
    return null;
  }
}

class VectorPreview extends StatefulWidget {
  const VectorPreview({super.key, required this.source, required this.editor});
  final String Function() source;
  final Widget editor;

  @override
  State<VectorPreview> createState() => _VectorPreviewState();
}

class _VectorPreviewState extends State<VectorPreview> {
  bool _preview = true;
  bool? _dark;
  late Future<_Drawing?> _drawing = _compile(widget.source());

  void _switch(bool preview) {
    if (_preview == preview) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _preview = preview;
      if (preview) _drawing = _compile(widget.source());
    });
  }

  @override
  Widget build(BuildContext context) {
    final dark = _dark ?? Theme.of(context).brightness == Brightness.dark;
    final failure = Center(
      child: TextButton(
        onPressed: () => _switch(false),
        child: const Text(
          'Preview unavailable. View source',
          textAlign: TextAlign.center,
        ),
      ),
    );
    return Column(
      children: [
        Wrap(
          spacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            ChoiceChip(
              label: const Text('Preview'),
              selected: _preview,
              onSelected: (_) => _switch(true),
            ),
            ChoiceChip(
              label: const Text('Source'),
              selected: !_preview,
              onSelected: (_) => _switch(false),
            ),
            if (_preview)
              IconButton(
                tooltip: 'Switch canvas color',
                icon: Icon(
                  dark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
                ),
                onPressed: () => setState(() => _dark = !dark),
              ),
          ],
        ),
        const SizedBox(height: 10),
        Expanded(
          child: !_preview
              ? widget.editor
              : FutureBuilder<_Drawing?>(
                  future: _drawing,
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.done &&
                        !snapshot.hasData) {
                      return failure;
                    }
                    if (!snapshot.hasData) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    return ClipRRect(
                      borderRadius: BorderRadius.circular(14),
                      child: ColoredBox(
                        color: dark ? const Color(0xff191b20) : Colors.white,
                        child: InteractiveViewer(
                          maxScale: 16,
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: SizedBox.expand(
                              child: SvgPicture(
                                snapshot.requireData!,
                                semanticsLabel: 'Vector drawing',
                                errorBuilder: (_, error, stack) => failure,
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
