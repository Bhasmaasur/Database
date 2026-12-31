import 'package:database/ui/viewer/document_paper.dart';
import "package:database/ui/viewer/viewer_toolbar.dart";
import "package:database/vault/remote_store.dart";
import "package:dbui_components/dbui_components.dart";
import "package:material_ui/material_ui.dart";
import "package:vault_strings/vault_strings.dart";

/// The picture that stands in for a document until its content is there, and how far that is.
class ViewerLoading extends StatelessWidget {
  const ViewerLoading({
    super.key,
    required this.preview,
    required this.progress,
    this.paper = false,
  });

  final bool paper;
  final ImageProvider? preview;

  /// From 0 to 1.
  final double progress;

  @override
  Widget build(BuildContext context) {
    final preview = this.preview;
    final image = preview == null
        ? null
        : Image(
            image: preview,
            fit: BoxFit.contain,
            filterQuality: FilterQuality.medium,
            excludeFromSemantics: true,
          );
    return Stack(
      fit: StackFit.expand,
      children: [
        if (image != null)
          paper ? DocumentPaper.display(context, image) : image,
        if (preview == null) const Center(child: LoadingComponent()),
        ViewerProgress(progress: progress),
      ],
    );
  }
}

/// A thin line at the bottom, that does not hide the document.
class ViewerProgress extends StatelessWidget {
  const ViewerProgress({super.key, required this.progress});

  final double progress;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.bottomCenter,
    child: SafeArea(
      minimum: const EdgeInsets.all(Spacing.lg),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(2),
        child: LinearProgressIndicator(
          // Before the first bytes it only shows that something is going on.
          value: progress <= 0 ? null : progress,
          minHeight: 3,
          color: context.componentColors.primary,
          backgroundColor: context.componentColors.primary.withValues(
            alpha: .25,
          ),
        ),
      ),
    ),
  );
}

/// Says why a document cannot be shown.
class ViewerError extends StatelessWidget {
  const ViewerError({
    super.key,
    required this.error,
    required this.onRetry,
    required this.onOpenExternally,
    this.message,
  });

  final Object? error;

  /// For errors of the document itself. Those of the connection have their own.
  final String? message;
  final VoidCallback onRetry;
  final ViewerAction onOpenExternally;

  @override
  Widget build(BuildContext context) {
    final l10n = context.strings;
    final error = this.error;
    return Center(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          Spacing.xxl,
          MediaQuery.paddingOf(context).top + kToolbarHeight + Spacing.xxl,
          Spacing.xxl,
          Spacing.xxl,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              error is StoreException
                  ? error.message
                  : message ?? l10n.errorOpeningFile,
              textAlign: TextAlign.center,
              style: TextStyles.body.copyWith(
                color: context.componentColors.textBase,
              ),
            ),
            const SizedBox(height: Spacing.xl),
            if (error is StoreException)
              ButtonComponent(
                label: l10n.retry,
                shouldSurfaceExecutionStates: false,
                onTap: onRetry,
              )
            else
              ButtonComponent(
                label: l10n.openInAnotherApp,
                onTap: () => onOpenExternally(context),
              ),
          ],
        ),
      ),
    );
  }
}
