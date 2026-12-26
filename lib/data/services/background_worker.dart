import 'dart:io';
import 'dart:ui';

import 'package:flutter/widgets.dart';
import 'package:workmanager/workmanager.dart';

import '../repositories/tracker_repository.dart';
import 'app_update_service.dart';
import 'local_database_service.dart';
import 'notification_service.dart';
import 'providers/universal_scraper_service.dart';

const String kPeriodicCheckUniqueName = 'universal_periodic_release_check';
const String kPeriodicCheckTaskName = 'universalReleaseCheckTask';

/// Android WorkManager entry point executing in a headless background isolate.
/// Re-initializes SQLite v2 and local notifications on every run.
@pragma('vm:entry-point')
void callbackDispatcher() {
  Workmanager().executeTask((taskName, inputData) async {
    WidgetsFlutterBinding.ensureInitialized();
    DartPluginRegistrant.ensureInitialized();

    final db = LocalDatabaseService(singleInstance: false);
    final scraper = UniversalScraperService();
    final notifications = NotificationService();
    final updates = AppUpdateService();
    final repo = TrackerRepository(
      databaseService: db,
      scraperService: scraper,
      notificationService: notifications,
      updateService: updates,
    );

    try {
      await db.init();
      await notifications.initialize(requestPermissions: false);
      await repo.checkAllActiveNovels(withJitter: true);
      // Throttled internally to once every 6 hours.
      await repo.checkForAppUpdate(force: false);
      return true;
    } catch (_) {
      return false;
    } finally {
      await repo.dispose();
    }
  });
}

/// Initializes Android WorkManager and registers the 15-minute periodic check.
Future<void> initializeAndroidBackgroundWorker() async {
  if (!Platform.isAndroid) return;
  await Workmanager().initialize(callbackDispatcher);
  await Workmanager().registerPeriodicTask(
    kPeriodicCheckUniqueName,
    kPeriodicCheckTaskName,
    frequency: const Duration(minutes: 15),
    existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
    constraints: Constraints(networkType: NetworkType.connected),
    backoffPolicy: BackoffPolicy.exponential,
    backoffPolicyDelay: const Duration(minutes: 5),
  );
}
