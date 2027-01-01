import 'package:database/services/configuration.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../test_utils/configuration_test_util.dart';

void main() {
  test(
    'account labels leave plain preferences and survive a restart',
    () async {
      final root = await setupDatabaseConfigurationForTest('private_profile');
      addTearDown(() async {
        clearDatabaseConfigurationTestHandlers();
        await root.delete(recursive: true);
      });
      final preferences = await SharedPreferences.getInstance();
      await preferences.setString('email', 'sample@example.org');
      await preferences.setString('user_details', 'profile');
      await preferences.setInt('user_id', 123);
      final config = Configuration.instance;
      await config.init([]);
      expect(preferences.getKeys(), isNot(contains('email')));
      expect(preferences.getKeys(), isNot(contains('user_details')));
      expect(preferences.getKeys(), isNot(contains('user_id')));
      await config.init([]);
      expect(config.getEmail(), 'sample@example.org');
      expect(config.cachedDetails, 'profile');
      expect(config.getUserID(), 123);
      await config.resetSecureStorage();
      await config.init([]);
      expect(config.getEmail(), isNull);
      expect(config.cachedDetails, isNull);
      expect(config.getUserID(), isNull);
    },
  );
}
