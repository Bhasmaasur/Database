#!/usr/bin/env bash
set -euo pipefail
bash "$(dirname "$0")/prepare_model.sh"
cd "$(dirname "$0")/../mobile"
flutter pub get
(cd packages/strings && flutter gen-l10n)
(cd packages/logging && flutter test -j 1 test/names_test.dart)
(cd packages/dbui_pdf_renderer && flutter test -j 1 test/dbui_pdf_renderer_test.dart)
(cd packages/ui && flutter test -j 1 test/components)
cd apps/database
flutter test -j 1 \
  test/startup_registration_test.dart \
  test/vault/phone_only_test.dart \
  test/vault/drive_store_test.dart \
  test/vault/folder_store_test.dart \
  test/vault/vault_sync_test.dart \
  test/security_test.dart \
  test/ui/archive_test.dart \
  test/ui/opening_animation_test.dart \
  test/ui/reader_tools_test.dart \
  test/ui/split_plan_test.dart \
  test/ui/signature_gallery_test.dart \
  test/services/studio_formats_test.dart \
  test/ui/glass_windows_test.dart \
  test/ui/vector_preview_test.dart \
  test/ui/pages/file_upload_screen_test.dart \
  test/ui/navigation_performance_test.dart \
  test/ui/compare_pages_test.dart \
  test/ui/pages/pdf_viewer_page_test.dart \
  test/ui/search_test.dart \
  test/ui/viewer/pdf_page_layout_test.dart \
  test/ui/viewer/document_text_selection_test.dart \
  test/ui/components/database_progress_dialog_test.dart \
  test/ui/erase_selection_test.dart \
  test/utils/folder_tree_test.dart \
  test/services/app_updates_test.dart \
  test/services/documents/document_memory_test.dart \
  test/services/documents/text_window_test.dart \
  test/services/app_colors_test.dart \
  test/services/tool_output_test.dart \
  test/services/metadata_cache_test.dart \
  test/services/files/phone_files_test.dart \
  test/services/files/working_copies_test.dart \
  test/services/built_in_models_test.dart
