import "package:database/pages/page_store.dart";
import "package:database/pages/ui/icon_picker.dart";
import "package:database/pages/ui/page_symbol.dart";
import "package:database/services/documents/document_kind.dart";
import "package:database/services/documents/preview_service.dart";
import "package:database/services/files/sync/models/file.dart";
import 'package:database/ui/viewer/document_paper.dart';
import "package:database/utils/file_icon_utils.dart";
import "package:dbui_components/dbui_components.dart";
import "package:material_ui/material_ui.dart";

/// Shows what is in a file, or what kind it is if there is no picture of it.
class FilePreviewIcon extends StatelessWidget {
  const FilePreviewIcon({
    super.key,
    required this.name,
    required this.image,
    required this.size,
  }) : page = null;

  FilePreviewIcon.of(DatabaseFile file, {super.key, required this.size})
    : page = file.isPage ? file : null,
      name = file.displayName,
      image = PreviewService.instance.imageOf(file);

  /// A page that was written in the app shows its own icon.
  final DatabaseFile? page;
  final String name;
  final ImageProvider? image;
  final double size;

  @override
  Widget build(BuildContext context) {
    final colors = context.componentColors;
    if (page case final page?) {
      if (PageSymbol.of(page.pageIcon) != null) {
        return IconView(icon: page.pageIcon, size: size);
      }
      return SizedBox.square(
        dimension: size,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: colors.primary.withValues(alpha: .10),
            borderRadius: BorderRadius.circular(11),
          ),
          child: Center(
            child: PageIcon(
              icon: page.pageIcon,
              isTable: page.isTablePage,
              size: size * .55,
            ),
          ),
        ),
      );
    }
    final icon = FileIconUtils.getFileIcon(context, name);
    final image = this.image;
    if (image == null) return SizedBox.square(dimension: size, child: icon);
    final kind = DocumentKind.of(name);
    final thumbnail = Image(
      image: image,
      fit: BoxFit.cover,
      alignment: switch (kind) {
        DocumentKind.pdf => Alignment.topCenter,
        DocumentKind.image => const Alignment(0, -.9),
        _ => Alignment.center,
      },
      filterQuality: FilterQuality.medium,
      gaplessPlayback: true,
      excludeFromSemantics: true,
      errorBuilder: (_, _, _) => icon,
    );
    return SizedBox.square(
      dimension: size,
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        // White pages would have no edge otherwise.
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(11),
          border: Border.all(
            color: colors.textBase.withValues(alpha: .09),
            width: .8,
          ),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(11),
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (kind == DocumentKind.pdf)
                DocumentPaper.display(context, thumbnail)
              else
                thumbnail,
              if (kind == DocumentKind.video)
                Center(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: .5),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.play_arrow_rounded,
                      color: Colors.white,
                      size: size * .42,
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
