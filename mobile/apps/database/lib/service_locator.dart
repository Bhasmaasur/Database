import 'package:dio/dio.dart';
import 'package:database/services/files/download/manager.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ServiceLocator {
  late final SharedPreferences prefs;
  late final Dio vaultDio;
  late final PackageInfo packageInfo;

  ServiceLocator._privateConstructor();

  static final ServiceLocator instance = ServiceLocator._privateConstructor();

  void init(SharedPreferences prefs, Dio vaultDio, PackageInfo packageInfo) {
    this.prefs = prefs;
    this.vaultDio = vaultDio;
    this.packageInfo = packageInfo;
  }
}

DownloadManager? _downloadManager;
DownloadManager get downloadManager {
  _downloadManager ??= DownloadManager();
  return _downloadManager!;
}
