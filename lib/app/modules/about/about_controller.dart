import 'package:flutter/foundation.dart' show kReleaseMode, kProfileMode;
import 'package:get/get.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:multimax/app/data/providers/api_provider.dart';
import 'package:multimax/app/data/services/database_service.dart';
import 'package:multimax/app/data/services/data_wedge_service.dart';

enum IntegrationState { loading, connected, error, offline }

class SystemIntegration {
  final String name;
  final String type;
  IntegrationState state;
  String? details;
  String? latency;
  String? filePath; // Added field for file paths

  SystemIntegration({
    required this.name,
    required this.type,
    this.state = IntegrationState.loading,
    this.details,
    this.latency,
    this.filePath,
  });
}

class AboutController extends GetxController {
  // Application Meta
  final RxString appName = ''.obs;
  final RxString version = ''.obs;
  final RxString buildNumber = ''.obs;

  // Connected site and its app versions (Frappe, ERPNext, HRMS, …).
  final RxString site = ''.obs;
  final RxMap<String, String> appVersions = <String, String>{}.obs;

  // Dynamic System Status
  final RxList<SystemIntegration> systemStatus = <SystemIntegration>[].obs;
  final RxBool isCheckingHealth = true.obs;

  /// No build-flavor metadata exists; derive a coarse channel from build mode.
  /// Phase-1 placeholder (see spec) — not a real release-channel field.
  String get channel =>
      kReleaseMode ? 'Stable' : (kProfileMode ? 'Profile' : 'Debug');

  @override
  void onInit() {
    super.onInit();
    _loadPackageInfo();
    runHealthChecks();
  }

  Future<void> _loadPackageInfo() async {
    try {
      final PackageInfo info = await PackageInfo.fromPlatform();
      appName.value = info.appName;
      version.value = info.version;
      buildNumber.value = info.buildNumber;
    } catch (e) {
      // Fallback
      appName.value = 'ERP';
    }
  }

  /// Real-world technique: Parallel execution of independent health checks
  Future<void> runHealthChecks() async {
    // onInit starts the first run, so the flag starts true; only a later
    // tap can land while a run is in flight.
    if (isCheckingHealth.value && systemStatus.isNotEmpty) return;
    isCheckingHealth.value = true;

    // Initialise placeholders
    systemStatus.assignAll([
      SystemIntegration(name: 'ERP', type: 'Core Backend'),
      SystemIntegration(name: 'SQLite Database', type: 'Config Storage'),
      SystemIntegration(name: 'Zebra DataWedge', type: 'Hardware Scanner'),
    ]);

    // Execute checks in parallel
    try {
      await Future.wait([
        _checkApiStatus(0),
        _checkDatabaseStatus(1),
        _checkScannerStatus(2),
        _loadServerInfo(),
      ]);
    } finally {
      isCheckingHealth.value = false;
    }
  }

  /// Which site the app talks to, and the versions of its installed apps,
  /// so testers can tell a test site from production at a glance.
  Future<void> _loadServerInfo() async {
    try {
      final api = Get.find<ApiProvider>();
      site.value = siteLabel(api.baseUrl);
      appVersions.assignAll(await api.getAppVersions());
    } catch (_) {
      appVersions.clear();
    }
  }

  /// The host of [baseUrl] (with a non-default port), without the scheme.
  static String siteLabel(String baseUrl) {
    final uri = Uri.tryParse(baseUrl.trim());
    if (uri == null || uri.host.isEmpty) return baseUrl.trim();
    return uri.hasPort && uri.port != 80 && uri.port != 443
        ? '${uri.host}:${uri.port}'
        : uri.host;
  }

  Future<void> _checkApiStatus(int index) async {
    final start = DateTime.now();
    try {
      final api = Get.find<ApiProvider>();
      final response = await api.callMethod('ping');

      final elapsed = DateTime.now().difference(start).inMilliseconds;
      final statusItem = systemStatus[index];

      if (response.statusCode == 200) {
        statusItem.state = IntegrationState.connected;
        statusItem.latency = '${elapsed}ms';
        final erpVersion = await api.getErpNextVersion();
        statusItem.details = erpVersion != null ? 'ERPNext v$erpVersion' : 'Server Online';
      } else {
        statusItem.state = IntegrationState.error;
        statusItem.details = 'Status: ${response.statusCode}';
      }
    } catch (e) {
      systemStatus[index].state = IntegrationState.offline;
      systemStatus[index].details = 'Unreachable';
    }
    systemStatus.refresh();
  }

  Future<void> _checkDatabaseStatus(int index) async {
    try {
      final dbService = Get.find<DatabaseService>();

      // Fix: 'db' is private. We verify health by attempting to read a config key.
      // This confirms the database is open and queryable.
      await dbService.getConfig(DatabaseService.serverUrlKey);

      systemStatus[index].state = IntegrationState.connected;
      systemStatus[index].details = 'Active';
      systemStatus[index].filePath = dbService.dbPath;
    } catch (e) {
      systemStatus[index].state = IntegrationState.error;
      systemStatus[index].details = 'Unavailable';
    }
    systemStatus.refresh();
  }

  Future<void> _checkScannerStatus(int index) async {
    try {
      if (Get.isRegistered<DataWedgeService>()) {
        final dw = Get.find<DataWedgeService>();

        // Dynamic API call to native layer
        final version = await dw.getVersion();

        systemStatus[index].state = IntegrationState.connected;

        if (version != 'Unavailable') {
          systemStatus[index].details = 'DataWedge v$version';
        } else {
          // Fallback for Netum/Generic scanners
          systemStatus[index].details = 'Standard Android Intent';
        }
      } else {
        systemStatus[index].state = IntegrationState.offline;
        systemStatus[index].details = 'Not Registered';
      }
    } catch (e) {
      systemStatus[index].state = IntegrationState.error;
      systemStatus[index].details = 'Driver Error';
    }
    systemStatus.refresh();
  }
}