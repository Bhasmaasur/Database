import 'package:dbui_components/dbui_components.dart';
import 'package:material_ui/material_ui.dart';

/// Shared frame for compact dialogs, including the scanner's interactive canvas.
class GlassDialog extends StatelessWidget {
  const GlassDialog({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Dialog(
    insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
    backgroundColor: Colors.transparent,
    surfaceTintColor: Colors.transparent,
    elevation: 0,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 440),
      child: GlassSurface(
        kind: GlassKind.panel,
        borderRadius: BorderRadius.circular(30),
        child: Material(type: MaterialType.transparency, child: child),
      ),
    ),
  );
}

class GlassAlert extends StatelessWidget {
  const GlassAlert({
    super.key,
    required this.title,
    required this.content,
    required this.actions,
  });
  final Widget title;
  final Widget content;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final colors = context.componentColors;
    return GlassDialog(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(22, 22, 22, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              namesRoute: true,
              header: true,
              child: DefaultTextStyle(
                style: TextStyles.h2.copyWith(color: colors.textBase),
                child: title,
              ),
            ),
            const SizedBox(height: 12),
            DefaultTextStyle(
              style: TextStyles.body.copyWith(color: colors.textBase),
              child: content,
            ),
            const SizedBox(height: 20),
            OverflowBar(
              alignment: MainAxisAlignment.end,
              overflowAlignment: OverflowBarAlignment.end,
              spacing: 8,
              overflowSpacing: 6,
              children: actions,
            ),
          ],
        ),
      ),
    );
  }
}

Future<bool?> confirmDiscardInk(BuildContext context) => showDialog<bool>(
  context: context,
  builder: (ctx) => GlassAlert(
    title: const Text('Leave without saving?'),
    content: const Text(
      'Your latest handwriting will be lost. Choose Keep editing to save a marked copy.',
    ),
    actions: [
      ButtonComponent(
        label: 'Discard',
        variant: ButtonComponentVariant.critical,
        shouldSurfaceExecutionStates: false,
        onTap: () => Navigator.pop(ctx, true),
      ),
      ButtonComponent(
        label: 'Keep editing',
        shouldSurfaceExecutionStates: false,
        onTap: () => Navigator.pop(ctx, false),
      ),
    ],
  ),
);

/// The same floating treatment for tool options and scrollable search results.
Future<T?> showGlassOptions<T>({
  required BuildContext context,
  required WidgetBuilder builder,
}) => showModalBottomSheet<T>(
  context: context,
  backgroundColor: Colors.transparent,
  elevation: 0,
  useSafeArea: true,
  isScrollControlled: true,
  sheetAnimationStyle: MediaQuery.disableAnimationsOf(context)
      ? AnimationStyle.noAnimation
      : const AnimationStyle(
          duration: Duration(milliseconds: 165),
          reverseDuration: Duration(milliseconds: 125),
        ),
  builder: (ctx) => Padding(
    padding: const EdgeInsets.all(10),
    child: ConstrainedBox(
      constraints: BoxConstraints(
        maxWidth: 540,
        maxHeight: MediaQuery.sizeOf(ctx).height * .78,
      ),
      child: GlassSurface(
        kind: GlassKind.sheet,
        borderRadius: BorderRadius.circular(30),
        child: Material(type: MaterialType.transparency, child: builder(ctx)),
      ),
    ),
  ),
);
