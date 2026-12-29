import "dart:async";

import 'package:dbui_components/dbui_components.dart';
import "package:dbui_components/hugeicons.dart";
import "package:vault_events/event_bus.dart";
import 'package:vault_strings/vault_strings.dart';
import 'package:vault_ui/utils/toast_util.dart';
import "package:database/events/collections_updated_event.dart";
import "package:database/models/selected_files.dart";
import 'package:database/services/files/sync/models/file.dart';
import 'package:database/services/trash/models/trash_file.dart';
import 'package:database/services/trash/trash_service.dart';
import "package:database/ui/components/delete_confirmation_sheet.dart";
import 'package:database/ui/components/empty_state_widget.dart';
import 'package:database/ui/components/item_list_view.dart';
import "package:database/ui/components/database_progress_dialog.dart";
import 'package:database/ui/components/selection_bar.dart';
import "package:database/ui/viewer/actions/file_selection_overlay_bar.dart";
import "package:database/utils/bottom_sheet_illustration.dart";
import "package:database/utils/error_sheet.dart";
import 'package:material_ui/material_ui.dart';

class TrashPage extends StatefulWidget {
  final List<TrashFile> trashFiles;

  const TrashPage({super.key, required this.trashFiles});

  @override
  State<TrashPage> createState() => _TrashPageState();
}

class _TrashPageState extends State<TrashPage> {
  List<TrashFile> _trashFiles = [];
  final SelectedFiles _selectedFiles = SelectedFiles();
  final ScrollController _scrollController = ScrollController();
  late StreamSubscription<CollectionsUpdatedEvent> _trashUpdateSubscription;

  @override
  void initState() {
    super.initState();
    _trashFiles = List.from(widget.trashFiles);
    _trashUpdateSubscription = Bus.instance
        .on<CollectionsUpdatedEvent>()
        .listen((_) => _refreshTrashFiles());
  }

  @override
  void dispose() {
    _trashUpdateSubscription.cancel();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _refreshTrashFiles() async {
    final trashFiles = await TrashService.instance.getTrashFiles();
    if (!mounted) return;
    setState(() {
      _trashFiles = List.from(trashFiles);
    });
  }

  Future<void> _emptyTrash() async {
    if (_trashFiles.isEmpty) {
      showToast(context, context.strings.trashIsEmpty);
      return;
    }

    final result = await showDeleteConfirmationSheet(
      context,
      title: context.strings.emptyTrash,
      body: context.strings.emptyTrashConfirmation,
      deleteButtonLabel: context.strings.emptyTrash,
      illustration: DatabaseBottomSheetIllustration.delete(),
    );

    if (result != null) {
      await _performEmptyTrash();
    }
  }

  Future<void> _performEmptyTrash() async {
    if (_trashFiles.isEmpty) {
      if (mounted) {
        showToast(context, context.strings.trashIsEmpty);
      }
      return;
    }

    final dialog = mounted
        ? await showDatabaseProgressDialog(context, context.strings.clearingTrash)
        : null;
    try {
      final synced = await TrashService.instance.emptyTrash();
      await dialog?.hide();
      if (!mounted) return;
      _selectedFiles.clearAll();
      setState(() {
        _trashFiles.clear();
      });
      showToast(
        context,
        synced
            ? context.strings.trashClearedSuccessfully
            : TrashService.pendingMessage,
      );
      Navigator.of(context).pop();
    } catch (error) {
      await dialog?.hide();
      if (mounted) {
        await showDatabaseErrorSheet(context, error);
      }
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _selectedFiles,
    builder: (context, _) => _page(context),
  );

  Widget _page(BuildContext context) {
    final colors = context.componentColors;
    final hasTrashFiles = _trashFiles.isNotEmpty;

    return Scaffold(
      backgroundColor: colors.backgroundBase,
      body: Stack(
        children: [
          AppBarComponent(
            selection: selectionTitle(
              context,
              selectedFiles: _selectedFiles,
              files: _trashFiles.cast<DatabaseFile>(),
            ),
            title: context.strings.trash,
            subtitle: hasTrashFiles
                ? context.strings.trashAutoDeleteNotice
                : null,
            actions: hasTrashFiles
                ? [
                    RoundButtonComponent(
                      tooltip: context.strings.emptyTrash,
                      icon: HugeIcon(
                        icon: HugeIcons.strokeRoundedDelete02,
                        color: colors.warning,
                      ),
                      onTap: _emptyTrash,
                    ),
                  ]
                : const [],
            controller: _scrollController,
            slivers: _buildSlivers(context),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: FileSelectionOverlayBar(
              selectedFiles: _selectedFiles,
              isTrashMode: true,
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _buildSlivers(BuildContext context) => [
    if (_trashFiles.isEmpty)
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.only(top: 60),
          child: EmptyStateWidget(
            icon: HugeIcons.strokeRoundedDelete02,
            title: context.strings.yourTrashIsEmpty,
          ),
        ),
      )
    else
      SliverPadding(
        padding: const EdgeInsets.symmetric(horizontal: Spacing.lg),
        sliver: ItemListView(
          files: _trashFiles.cast<DatabaseFile>(),
          selectedFiles: _selectedFiles,
        ),
      ),
    SliverToBoxAdapter(
      child: SizedBox(height: FloatingBarComponent.spaceFor(context) + 40),
    ),
  ];
}
