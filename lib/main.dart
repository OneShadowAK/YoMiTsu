import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:tray_manager/tray_manager.dart' as tray;
import 'package:window_manager/window_manager.dart';

import 'data/repositories/tracker_repository.dart';
import 'data/services/app_update_service.dart';
import 'data/services/background_worker.dart';
import 'data/services/local_database_service.dart';
import 'data/services/notification_service.dart';
import 'data/services/providers/universal_scraper_service.dart';
import 'domain/models/app_settings.dart';
import 'ui/core/app_theme.dart';
import 'ui/features/tracker/view_models/tracker_view_model.dart';
import 'ui/features/tracker/views/tracker_home_page.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  ensureSqflitePlatformInitialized();

  final dbService = LocalDatabaseService();
  final scraperService = UniversalScraperService();
  final notificationService = NotificationService();
  final updateService = AppUpdateService();
  await notificationService.initialize(requestPermissions: true);

  if (Platform.isAndroid) {
    await initializeAndroidBackgroundWorker();
  }

  final repository = TrackerRepository(
    databaseService: dbService,
    scraperService: scraperService,
    notificationService: notificationService,
    updateService: updateService,
  );
  final viewModel = TrackerViewModel(repository: repository);
  await viewModel.initialize();

  runApp(UniversalTrackerApp(viewModel: viewModel));
}

class UniversalTrackerApp extends StatefulWidget {
  const UniversalTrackerApp({super.key, required this.viewModel});

  final TrackerViewModel viewModel;

  @override
  State<UniversalTrackerApp> createState() => _UniversalTrackerAppState();
}

class _UniversalTrackerAppState extends State<UniversalTrackerApp> {
  Window? _window;
  ListenerId? _windowListenerId;
  tray.TrayIcon? _trayIcon;
  tray.Image? _trayImage;
  tray.Menu? _trayMenu;
  final List<tray.MenuItem> _menuItems = [];
  bool _trayReady = false;
  bool _isQuitting = false;

  @override
  void initState() {
    super.initState();
    if (Platform.isLinux) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        unawaited(_initLinuxWindowAndTray());
      });
    }
  }

  Future<void> _initLinuxWindowAndTray() async {
    try {
      final window = WindowManager.instance.getCurrent();
      if (window != null) {
        _window = window;
        window.title = 'Universal Release Tracker';
        window.setSize(const Size(1160, 760).toNative(), false);
        window.minimumSize = const Size(420, 520).toNative();
        window.center();
        window.show();
        _windowListenerId = window.addListener((event) {
          if (event is WindowCloseRequestedEvent && !_isQuitting && _trayReady) {
            event.request.cancel();
            window.hide();
          }
        });
      }
    } catch (_) {}

    try {
      final supportDir = await getApplicationSupportDirectory();
      await Directory(supportDir.path).create(recursive: true);
      final iconFile = File(p.join(supportDir.path, 'tray_icon.png'));
      final data = await rootBundle.load('assets/tray_icon.png');
      await iconFile.writeAsBytes(data.buffer.asUint8List(), flush: true);

      final trayIcon = tray.TrayIcon.create();
      if (trayIcon == null) return;

      final trayImage = tray.Image.fromFile(iconFile.path);
      trayIcon.icon = trayImage;
      trayIcon.setTooltip('Universal Release Tracker');

      final menu = tray.Menu.create();
      if (menu != null) {
        final showItem = tray.MenuItem.createWithLabelAndType(
          'Show Window',
          tray.MenuItemType.normal,
        );
        if (showItem != null) {
          showItem.addListener((event) {
            if (event is tray.MenuItemClickedEvent) _showMainWindow();
          });
          menu.addItem(showItem);
          _menuItems.add(showItem);
        }

        final checkItem = tray.MenuItem.createWithLabelAndType(
          'Check All Now',
          tray.MenuItemType.normal,
        );
        if (checkItem != null) {
          checkItem.addListener((event) {
            if (event is tray.MenuItemClickedEvent) {
              unawaited(widget.viewModel.checkAllActiveNovels());
            }
          });
          menu.addItem(checkItem);
          _menuItems.add(checkItem);
        }

        menu.addSeparator();

        final quitItem = tray.MenuItem.createWithLabelAndType(
          'Quit',
          tray.MenuItemType.normal,
        );
        if (quitItem != null) {
          quitItem.addListener((event) {
            if (event is tray.MenuItemClickedEvent) unawaited(_quitApp());
          });
          menu.addItem(quitItem);
          _menuItems.add(quitItem);
        }

        trayIcon.setContextMenu(menu);
        trayIcon.setContextMenuTrigger(tray.ContextMenuTrigger.rightClicked);
        _trayMenu = menu;
      }

      trayIcon.addListener((event) {
        if (event is tray.TrayIconClickedEvent) _showMainWindow();
      });
      trayIcon.setVisible(true);

      _trayIcon = trayIcon;
      _trayImage = trayImage;
      _trayReady = true;
    } catch (_) {
      _trayReady = false;
    }
  }

  void _showMainWindow() {
    final window = _window;
    if (window == null) return;
    window.show();
    window.focus();
  }

  Future<void> _quitApp() async {
    _isQuitting = true;
    _cleanupDesktopHandles();
    widget.viewModel.dispose();
    exit(0);
  }

  void _cleanupDesktopHandles() {
    final win = _window;
    final lid = _windowListenerId;
    if (win != null && lid != null) {
      try {
        win.removeListener(lid);
      } catch (_) {}
      _windowListenerId = null;
    }
    try {
      _trayIcon?.setVisible(false);
      _trayIcon?.dispose();
    } catch (_) {}
    _trayIcon = null;
    for (final item in _menuItems) {
      try {
        item.dispose();
      } catch (_) {}
    }
    _menuItems.clear();
    try {
      _trayMenu?.dispose();
    } catch (_) {}
    _trayMenu = null;
    try {
      _trayImage?.dispose();
    } catch (_) {}
    _trayImage = null;
  }

  @override
  void dispose() {
    if (Platform.isLinux) {
      _cleanupDesktopHandles();
    }
    if (!_isQuitting) {
      widget.viewModel.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.viewModel,
      builder: (context, _) {
        final mode = switch (widget.viewModel.settings.themePreference) {
          AppThemePreference.dark => ThemeMode.dark,
          AppThemePreference.light => ThemeMode.light,
          AppThemePreference.system => ThemeMode.system,
        };

        return MaterialApp(
          title: 'Universal Release Tracker',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light(),
          darkTheme: AppTheme.dark(),
          themeMode: mode,
          home: TrackerHomePage(viewModel: widget.viewModel),
        );
      },
    );
  }
}
