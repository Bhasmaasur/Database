import "package:dbui_components/dbui_components.dart";
import "package:dbui_components/hugeicons.dart";
import "package:vault_strings/vault_strings.dart";
import "package:database/services/collections/models/collection.dart";
import "package:database/services/collections/models/collection_view_type.dart";
import "package:database/services/configuration.dart";
import "package:database/utils/collection_actions.dart";
import "package:material_ui/material_ui.dart";

class CollectionPopupMenuWidget extends StatelessWidget {
  final Collection collection;
  final Widget? child;

  const CollectionPopupMenuWidget({
    super.key,
    required this.collection,
    this.child,
  });

  @override
  Widget build(BuildContext context) {
    return VaultPopupMenuButton<String>(
      optionsBuilder: () => _buildOptions(context),
      onSelected: (value) => _handleMenuAction(context, value),
      child: child,
    );
  }

  List<VaultPopupMenuOption<String>> _buildOptions(BuildContext context) {
    final colors = context.componentColors;

    final collectionViewType = getCollectionViewType(
      collection,
      Configuration.instance.getUserID()!,
    );

    final options = <VaultPopupMenuOption<String>>[];

    if (collectionViewType == CollectionViewType.ownedCollection ||
        collectionViewType == CollectionViewType.hiddenOwnedCollection ||
        collectionViewType == CollectionViewType.quickLink) {
      options.add(
        VaultPopupMenuOption(
          value: 'edit',
          label: context.strings.rename,
          leadingWidget: const HugeIcon(
            icon: HugeIcons.strokeRoundedEdit02,
            size: IconSizes.small,
          ),
        ),
      );
      options.add(
        VaultPopupMenuOption(
          value: 'move',
          label: context.strings.moveItems,
          leadingWidget: const HugeIcon(
            icon: HugeIcons.strokeRoundedFolderMoveTo,
            size: IconSizes.small,
          ),
        ),
      );
      options.add(
        VaultPopupMenuOption(
          value: 'delete',
          label: context.strings.delete,
          labelColor: colors.warning,
          leadingWidget: HugeIcon(
            icon: HugeIcons.strokeRoundedDelete01,
            color: colors.warning,
            size: IconSizes.small,
          ),
        ),
      );
    }

    return options;
  }

  void _handleMenuAction(BuildContext context, String action) {
    switch (action) {
      case 'edit':
        CollectionActions.renameCollection(context, collection);
      case 'move':
        CollectionActions.moveCollections(context, [collection]);
      case 'delete':
        CollectionActions.deleteCollections(context, [collection]);
    }
  }
}
