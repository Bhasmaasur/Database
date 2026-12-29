import "dart:collection";

import "package:vault_events/models/event.dart";
import "package:database/services/files/upload/models/backup_item.dart";

class BackupUpdatedEvent extends Event {
  final LinkedHashMap<String, BackupItem> items;

  BackupUpdatedEvent(this.items);
}
