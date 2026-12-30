import 'package:dbui_components/dbui_components.dart';
import 'package:dbui_components/hugeicons.dart';
import 'package:database/ui/tools/page_images.dart';
import 'package:material_ui/material_ui.dart';

/// All pages of a document, to choose from.
class PageGrid extends StatelessWidget {
  const PageGrid({
    super.key,
    required this.images,
    required this.onTap,
    this.chosen,
    this.isSelected,
    this.padding = const EdgeInsets.all(16),
  });

  final PageImages images;
  final void Function(int page) onTap;

  /// Those with a check mark. Null if only one is wanted.
  final Set<int>? chosen;
  final bool Function(int page)? isSelected;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => GridView.builder(
    padding: padding,
    gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
      maxCrossAxisExtent: 130,
      mainAxisExtent: 172,
      crossAxisSpacing: 14,
      mainAxisSpacing: 10,
    ),
    itemCount: images.document.pages.length,
    itemBuilder: (context, page) => PageTile(
      images: images,
      page: page,
      number: page + 1,
      isChosen: isSelected?.call(page) ?? chosen?.contains(page),
      onTap: () => onTap(page),
    ),
  );
}

/// A small page with its number.
class PageTile extends StatelessWidget {
  const PageTile({
    super.key,
    required this.images,
    required this.page,
    required this.number,
    this.isChosen,
    this.turns = 0,
    this.onTap,
  });

  final PageImages images;
  final int page;
  final int number;
  final bool? isChosen;

  /// Quarters of a full turn, with the clock.
  final int turns;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.componentColors;
    final size = images.document.pages[page];
    return Semantics(
      button: onTap != null,
      selected: isChosen,
      label: 'Page $number',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Column(
          children: [
            Expanded(
              child: Center(
                child: AnimatedRotation(
                  turns: turns / 4,
                  duration: const Duration(milliseconds: 280),
                  curve: Curves.easeOutCubic,
                  child: AspectRatio(
                    aspectRatio: size.width / size.height,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        PageSheet(
                          isMarked: isChosen ?? false,
                          child: PagePicture(images: images, page: page),
                        ),
                        if (isChosen case final isChosen?)
                          Positioned(
                            right: 6,
                            bottom: 6,
                            child: RotatedBox(
                              quarterTurns: -turns,
                              child: ChoiceDot(isChosen: isChosen),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                '$number',
                style: TextStyles.tiny.copyWith(color: colors.textLight),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A round check mark that can be seen on any page.
class ChoiceDot extends StatelessWidget {
  const ChoiceDot({super.key, required this.isChosen});

  final bool isChosen;

  @override
  Widget build(BuildContext context) {
    final colors = context.componentColors;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      width: 22,
      height: 22,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: isChosen ? colors.primary : Colors.black.withValues(alpha: .14),
        border: Border.all(color: Colors.white, width: 1.6),
      ),
      child: isChosen
          ? HugeIcon(
              icon: HugeIcons.strokeRoundedTick02,
              color: colors.onPrimary,
              size: 14,
              strokeWidth: 2.8,
            )
          : null,
    );
  }
}
