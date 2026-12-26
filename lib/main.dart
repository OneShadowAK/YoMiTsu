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
import 'data/services/translation_service.dart';
import 'domain/models/app_settings.dart';
import 'core/animations/ambient_background_overlay.dart';
import 'core/l10n/locale_controller.dart';
import 'core/theme/yomitsu_themes.dart';
import 'features/auth/social_auth_service.dart';
import 'ui/core/yomitsu_toast.dart';
import 'l10n/app_localizations.dart';
import 'features/comic_reader/reader_temp_cache_manager.dart';
import 'features/home_hub/check_for_updates_page.dart';
import 'features/home_hub/yomitsu_home_shell.dart';
import 'features/portal/first_install_onboarding.dart';
import 'features/portal/media_world_kind.dart';
import 'features/portal/startup_preferences.dart';
import 'ui/core/app_theme.dart';
import 'ui/features/splash/yomitsu_launch_screen.dart';
import 'ui/features/tracker/view_models/tracker_view_model.dart';

final GlobalKey<NavigatorState> yomitsuNavigatorKey = GlobalKey<NavigatorState>();

bool get _isDesktop =>
    Platform.isLinux || Platform.isWindows || Platform.isMacOS;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Cap global Flutter image cache to avoid OOM / ANRs in long webtoon strips.
  PaintingBinding.instance.imageCache.maximumSizeBytes = 120 << 20; // 120 MB
  PaintingBinding.instance.imageCache.maximumSize = 80;
  ensureSqflitePlatformInitialized();
  // Forward Android deep-link OAuth callbacks (`yomitsu://auth/callback`).
  if (Platform.isAndroid) {
    const authChannel = MethodChannel('com.qidiantracker/system');
    Future<void> handleAuthUri(String? rawUri) async {
      if (rawUri == null || rawUri.isEmpty) return;
      final uri = Uri.tryParse(rawUri);
      if (uri == null) return;
      final res = await SocialAuthService.instance.handleCallbackUri(uri);
      final ctx = yomitsuNavigatorKey.currentContext;
      if (res != null && ctx != null && ctx.mounted) {
        YoMiTsuToast.show(
          ctx,
          res.ok
              ? 'Signed in as ${res.profile?.displayName ?? 'User'}'
              : (res.error ?? 'OAuth sign-in failed'),
          kind: res.ok ? YoMiTsuToastKind.success : YoMiTsuToastKind.error,
        );
      }
    }

    authChannel.setMethodCallHandler((call) async {
      if (call.method == 'onAuthCallback') {
        await handleAuthUri(call.arguments as String?);
      }
    });
    unawaited(
      authChannel
          .invokeMethod<String>('getInitialAuthCallback')
          .then(handleAuthUri)
          .catchError((_) {}),
    );
  }
  // Purge any leftover comic reader temporary page cache from prior runs.
  unawaited(ReaderTempCacheManager.purgeAllStaleCaches());

  final dbService = LocalDatabaseService();
  final scraperService = UniversalScraperService();
  final notificationService = NotificationService();
  final updateService = AppUpdateService();
  final translationService = TranslationService();
  NotificationService.onAppUpdateNotificationTap = (_) {
    final nav = yomitsuNavigatorKey.currentState;
    if (nav != null) {
      nav.push(
        MaterialPageRoute<void>(builder: (_) => const CheckForUpdatesPage()),
      );
    }
  };
  await notificationService.initialize(requestPermissions: true);

  if (Platform.isAndroid) {
    await initializeAndroidBackgroundWorker();
  }

  final repository = TrackerRepository(
    databaseService: dbService,
    scraperService: scraperService,
    notificationService: notificationService,
    updateService: updateService,
    translationService: translationService,
  );
  final viewModel = TrackerViewModel(repository: repository);
  await viewModel.initialize();
  await LocaleController.instance.ensureLoaded();
  final startupState = await StartupPreferences.load();

  runApp(UniversalTrackerApp(viewModel: viewModel, startupState: startupState));
}

class UniversalTrackerApp extends StatefulWidget {
  const UniversalTrackerApp({
    super.key,
    required this.viewModel,
    required this.startupState,
  });

  final TrackerViewModel viewModel;
  final StartupState startupState;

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
  YoMiTsuPalette _v3Palette = YoMiTsuPalette.crimsonFox;
  bool _v3Amoled = false;
  late bool _showOnboarding = widget.startupState.isFirstRun;
  late bool _showWhatsNew = widget.startupState.shouldShowWhatsNew;
  MediaWorldKind? _initialWorld;

  @override
  void initState() {
    super.initState();
    if (_isDesktop) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        unawaited(_initDesktopWindowAndTray());
      });
    }
  }

  Future<void> _initDesktopWindowAndTray() async {
    try {
      final window = WindowManager.instance.getCurrent();
      if (window != null) {
        _window = window;
        window.title = 'YoMiTsu (ヨミツ)';
        window.setSize(const Size(1200, 780).toNative(), false);
        window.minimumSize = const Size(440, 540).toNative();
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
      final assetName =
          Platform.isWindows ? 'assets/tray_icon.ico' : 'assets/tray_icon.png';
      final fileName = Platform.isWindows ? 'tray_icon.ico' : 'tray_icon.png';
      final iconFile = File(p.join(supportDir.path, fileName));
      final data = await rootBundle.load(assetName);
      await iconFile.writeAsBytes(data.buffer.asUint8List(), flush: true);

      final trayIcon = tray.TrayIcon.create();
      if (trayIcon == null) return;

      final trayImage = tray.Image.fromFile(iconFile.path);
      trayIcon.icon = trayImage;
      trayIcon.setTooltip('YoMiTsu (ヨミツ)');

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
    if (_isDesktop) {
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
      listenable: Listenable.merge([widget.viewModel, LocaleController.instance]),
      builder: (context, _) {
        final s = widget.viewModel.settings;
        final localeCtrl = LocaleController.instance;
        final isAmoled = s.themePreference == AppThemePreference.amoled;
        final mode = switch (s.themePreference) {
          AppThemePreference.dark || AppThemePreference.amoled => ThemeMode.dark,
          AppThemePreference.light => ThemeMode.light,
          AppThemePreference.system => ThemeMode.system,
        };

        final useCustomTheme = _v3Amoled ||
            _v3Palette != YoMiTsuPalette.crimsonFox ||
            _v3Palette.defaultBrightness == Brightness.light;
        return MaterialApp(
          navigatorKey: yomitsuNavigatorKey,
          title: 'YoMiTsu (ヨミツ)',
          debugShowCheckedModeBanner: false,
          locale: localeCtrl.effectiveLocale,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: LocaleController.supportedLocales,
          theme: useCustomTheme
              ? YoMiTsuThemeFactory.build(
                  palette: _v3Palette,
                  brightness: Brightness.light,
                )
              : AppTheme.light(
                  accent: s.accentPreset,
                  cardStyle: s.cardStyle,
                ),
          darkTheme: useCustomTheme
              ? YoMiTsuThemeFactory.build(
                  palette: _v3Palette,
                  brightness: _v3Palette.defaultBrightness,
                  amoled: _v3Amoled || isAmoled,
                )
              : AppTheme.dark(
                  accent: s.accentPreset,
                  cardStyle: s.cardStyle,
                  amoled: isAmoled,
                ),
          themeMode: mode,
          builder: (context, child) {
            final mq = MediaQuery.of(context);
            return MediaQuery(
              data: mq.copyWith(
                textScaler: TextScaler.linear(s.uiFontScale.clamp(0.85, 1.25)),
              ),
              child: AmbientBackgroundOverlay(
                child: child ?? const SizedBox.shrink(),
              ),
            );
          },
          home: _showOnboarding
              ? FirstInstallOnboardingScreen(
                  onComplete: (chosenWorld) {
                    setState(() {
                      _showOnboarding = false;
                      _showWhatsNew = false;
                      _initialWorld = chosenWorld;
                    });
                  },
                )
              : YoMiTsuLaunchScreen(
                  fastMode: s.fastLaunchAnimation,
                  nextChild: YoMiTsuHomeShell(
                    viewModel: widget.viewModel,
                    activePalette: _v3Palette,
                    onPaletteChanged: (p) => setState(() => _v3Palette = p),
                    amoledEnabled: _v3Amoled,
                    onAmoledChanged: (v) => setState(() => _v3Amoled = v),
                    initialWorld: _initialWorld,
                    showWhatsNewOnMount: _showWhatsNew,
                  ),
                ),
        );
      },
    );
  }
}
