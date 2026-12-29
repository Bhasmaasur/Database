import 'dart:async';

import 'package:dbui_components/dbui_components.dart';
import 'package:material_ui/material_ui.dart';

/// A short message on glass that goes away by itself. [bottom] is the height of what it has to stay
/// above, if that is not the bar of the main pages. With an [action], like "Undo", it stays longer.
void showToast(
  BuildContext context,
  String message, {
  Duration? duration,
  double? bottom,
  ToastAction? action,
}) {
  if (!context.mounted) return;
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return;
  // One at a time
  _removeShown?.call();
  late final OverlayEntry entry;
  var isThere = true;
  void remove() {
    if (!isThere) return;
    isThere = false;
    _removeShown = null;
    entry.remove();
    entry.dispose();
  }

  final themes = InheritedTheme.capture(from: context, to: overlay.context);
  entry = OverlayEntry(
    builder: (context) => Positioned(
      left: 24,
      right: 24,
      bottom: (bottom ?? FloatingBarComponent.spaceFor(context)) + 4,
      child: IgnorePointer(
        ignoring: action == null,
        child: themes.wrap(
          _Message(
            message,
            duration:
                duration ??
                Duration(milliseconds: action == null ? 2800 : 7000),
            action: action == null
                ? null
                : (
                    label: action.label,
                    onTap: () {
                      remove();
                      action.onTap();
                    },
                  ),
            onGone: remove,
          ),
        ),
      ),
    ),
  );
  _removeShown = remove;
  overlay.insert(entry);
}

VoidCallback? _removeShown;

/// What can still be done about something, in a word.
typedef ToastAction = ({String label, VoidCallback onTap});

void showShortToast(BuildContext context, String message) =>
    showToast(context, message, duration: const Duration(milliseconds: 1700));

class _Message extends StatefulWidget {
  const _Message(
    this.text, {
    required this.duration,
    required this.action,
    required this.onGone,
  });

  final String text;
  final Duration duration;
  final ToastAction? action;
  final VoidCallback onGone;

  @override
  State<_Message> createState() => _MessageState();
}

class _MessageState extends State<_Message>
    with SingleTickerProviderStateMixin {
  late final _shown = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 460),
    reverseDuration: const Duration(milliseconds: 220),
  )..forward();
  late final Timer _timer = Timer(widget.duration, () async {
    await _shown.reverse().orCancel.catchError((_) {});
    if (mounted) widget.onGone();
  });

  @override
  void initState() {
    super.initState();
    _timer;
  }

  @override
  void dispose() {
    _timer.cancel();
    _shown.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Center(
    heightFactor: 1,
    child: AnimatedBuilder(
      animation: _shown,
      builder: (context, child) {
        final t = _shown.value;
        final grown = _shown.status == AnimationStatus.reverse
            ? Curves.easeInCubic.transform(t)
            : const Cubic(.2, 1.35, .4, 1).transform(t);
        return Transform.translate(
          offset: Offset(0, 26 * (1 - grown)),
          child: Transform.scale(scale: .3 + .7 * grown, child: child),
        );
      },
      child: Semantics(
        liveRegion: true,
        child: GlassSurface(
          kind: GlassKind.panel,
          borderRadius: BorderRadius.circular(24),
          child: Material(
            type: MaterialType.transparency,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Padding(
                    padding: EdgeInsetsDirectional.fromSTEB(
                      22,
                      13,
                      widget.action == null ? 22 : 4,
                      13,
                    ),
                    child: Text(
                      widget.text,
                      maxLines: widget.action == null ? null : 2,
                      overflow: widget.action == null
                          ? null
                          : TextOverflow.ellipsis,
                      textAlign: widget.action == null
                          ? TextAlign.center
                          : TextAlign.start,
                      style: TextStyles.body.copyWith(
                        color: context.componentColors.textBase,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ),
                if (widget.action case final action?)
                  Semantics(
                    button: true,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: action.onTap,
                      child: Padding(
                        padding: const EdgeInsetsDirectional.fromSTEB(
                          14,
                          13,
                          22,
                          13,
                        ),
                        child: Text(
                          action.label,
                          style: TextStyles.body.copyWith(
                            color: context.componentColors.primary,
                            fontWeight: FontWeight.w600,
                          ),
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
  );
}
