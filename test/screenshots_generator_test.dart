import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:qidian_tracker_app/data/repositories/tracker_repository.dart';
import 'package:qidian_tracker_app/data/services/catalogs/source_registry.dart';
import 'package:qidian_tracker_app/data/services/local_database_service.dart';
import 'package:qidian_tracker_app/data/services/notification_service.dart';
import 'package:qidian_tracker_app/data/services/providers/universal_scraper_service.dart';
import 'package:qidian_tracker_app/domain/models/media_type.dart';
import 'package:qidian_tracker_app/domain/models/scrape_result.dart';
import 'package:qidian_tracker_app/ui/core/app_theme.dart';
import 'package:qidian_tracker_app/ui/features/tracker/view_models/tracker_view_model.dart';
import 'package:qidian_tracker_app/ui/features/tracker/views/history_tab.dart';
import 'package:qidian_tracker_app/ui/features/tracker/views/library_tab.dart';
import 'package:qidian_tracker_app/ui/features/tracker/views/sources_tab.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _NoopNotifications extends NotificationService {
  Future<void> init() async {}
}

void main() {
  final shouldRun = Platform.environment['CAPTURE_SCREENSHOTS'] == '1';

  testWidgets(
    'captures showcase screenshots for README',
    (tester) async {
      late Directory tmp;
      late LocalDatabaseService db;
      late TrackerViewModel vm;

      await tester.runAsync(() async {
        // Load crisp real fonts + MaterialIcons so widget renders avoid Ahem boxes.
        Future<void> loadFont(String family, List<String> paths) async {
          final loader = FontLoader(family);
          var loadedAny = false;
          for (final fp in paths) {
            final f = File(fp);
            if (f.existsSync()) {
              final bytes = await f.readAsBytes();
              loader.addFont(Future.value(ByteData.sublistView(bytes)));
              loadedAny = true;
            }
          }
          if (loadedAny) await loader.load();
        }

        await loadFont('NotoSans', [
          '/usr/share/fonts/noto/NotoSans-Regular.ttf',
          '/usr/share/fonts/noto/NotoSans-Bold.ttf',
        ]);
        await loadFont('SourceHan', [
          '/usr/share/fonts/adobe-source-han-sans/SourceHanSansCN-Bold.otf',
        ]);
        await loadFont('serif', [
          '/usr/share/fonts/noto/NotoSans-Regular.ttf',
          '/usr/share/fonts/noto/NotoSans-Bold.ttf',
        ]);
        await loadFont('MaterialIcons', [
          '/home/avanonex/development/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
        ]);

        sqfliteFfiInit();
        tmp = await Directory.systemTemp.createTemp('urd_shots_');
        db = LocalDatabaseService(
          overrideDbPath: p.join(tmp.path, 'shots.db'),
          overrideFactory: databaseFactoryFfi,
        );
        await db.init();
        final novels = await db.listNovels();
        if (novels.isNotEmpty) {
          await db.recordScrapeSuccess(
            novelId: novels.first.id,
            data: const ParsedNovelData(
              bookId: '1042108416',
              titleCn: '元始法则',
              author: '飞天鱼',
              genres: ['Xuanhuan', 'Eastern Fantasy'],
              statusText: 'Ongoing',
              chapterCount: 1402,
              latestChapterTitle: 'Ch. 1402: The Primordial Dao Star',
            ),
          );
        }
        final extra = await db.addNovel(
          urlOrId: 'https://asuracomic.net/series/solo-max-level-newbie',
          aliasEn: 'Solo Max-Level Newbie',
          mediaTypeOverride: MediaType.comic,
        );
        await db.recordScrapeSuccess(
          novelId: extra.id,
          data: const ParsedNovelData(
            bookId: 'solo-max-level-newbie',
            titleCn: 'Solo Max-Level Newbie',
            latestChapterTitle: 'Chapter 198',
            sourceSiteName: 'AsuraScans',
            mediaType: MediaType.comic,
          ),
        );
        final anime = await db.addNovel(
          urlOrId: 'https://anilist.co/anime/151807',
          aliasEn: 'Renegade Immortal',
          mediaTypeOverride: MediaType.donghua,
        );
        await db.recordScrapeSuccess(
          novelId: anime.id,
          data: const ParsedNovelData(
            bookId: 'anilist:151807',
            titleCn: 'Xian Ni',
            latestChapterTitle: 'Episode 84',
            sourceSiteName: 'AnimeXin',
            mediaType: MediaType.donghua,
          ),
        );

        final now = DateTime.now().toUtc();
        await db.upsertHistoryEntry(
          seriesKey: '1042108416',
          sourceId: 'qidian',
          mediaType: MediaType.novel,
          seriesTitle: '元始法则',
          translatedSeriesTitle: 'The Primordial Law',
          itemTitle: 'Ch. 1402: The Primordial Dao Star',
          itemUrl: 'https://m.qidian.com/chapter/1042108416/1402/',
          progressPercent: 72,
          lastOpenedAt: now.subtract(const Duration(minutes: 14)).toIso8601String(),
        );
        await db.upsertHistoryEntry(
          seriesKey: 'asura:solo',
          sourceId: 'asurascans',
          mediaType: MediaType.comic,
          seriesTitle: 'Solo Max-Level Newbie',
          itemTitle: 'Chapter 198',
          itemUrl: 'https://asuracomic.net/series/solo-max-level-newbie/chapter/198',
          progressPercent: 45,
          lastOpenedAt: now.subtract(const Duration(hours: 22)).toIso8601String(),
        );
        await db.upsertHistoryEntry(
          seriesKey: 'donghua:renegade',
          sourceId: 'animexin',
          mediaType: MediaType.donghua,
          seriesTitle: 'Renegade Immortal',
          itemTitle: 'Episode 84',
          itemUrl: 'https://animexin.dev/renegade-immortal-episode-84/',
          progressPercent: 90,
          lastOpenedAt: now.subtract(const Duration(days: 3)).toIso8601String(),
        );

        final repo = TrackerRepository(
          databaseService: db,
          scraperService: UniversalScraperService(),
          notificationService: _NoopNotifications(),
        );
        vm = TrackerViewModel(repository: repo);
        await vm.reloadData();
      });

      tester.view.physicalSize = const Size(1280, 760);
      tester.view.devicePixelRatio = 1.0;

      final outDir = Directory('docs/screenshots');
      await tester.runAsync(() => outDir.create(recursive: true));

      Future<void> snap(
        String fileName,
        Widget body, {
        String title = 'Universal Release Tracker',
        bool preloadBanners = false,
      }) async {
        final key = GlobalKey();
        await tester.pumpWidget(
          MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: AppTheme.dark().copyWith(
              textTheme: AppTheme.dark().textTheme.apply(fontFamily: 'NotoSans'),
            ),
            home: RepaintBoundary(
              key: key,
              child: Scaffold(
                appBar: AppBar(
                  title: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          color: const Color(0xFF0F111A),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: const Color(0xFF00E5FF).withValues(alpha: 0.25),
                          ),
                        ),
                        padding: const EdgeInsets.all(2),
                        child: Image.asset(
                          'assets/yomitsu_mascot.png',
                          fit: BoxFit.contain,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Text(title),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(
                          color: const Color(0xFF00E5FF).withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(7),
                          border: Border.all(
                            color: const Color(0xFF00E5FF).withValues(alpha: 0.45),
                          ),
                        ),
                        child: const Text(
                          'ヨミツ',
                          style: TextStyle(
                            fontFamily: 'SourceHan',
                            color: Color(0xFF00E5FF),
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                body: body,
              ),
            ),
          ),
        );
        await tester.runAsync(() async {
          final ctx = key.currentContext!;
          await precacheImage(const AssetImage('assets/yomitsu_mascot.png'), ctx);
          if (preloadBanners) {
            for (final s in kBuiltInSources.take(12)) {
              await precacheImage(AssetImage(s.bannerAsset), ctx);
            }
          }
        });
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));

        await tester.runAsync(() async {
          final boundary =
              key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
          final img = await boundary.toImage(pixelRatio: 1.0);
          final byteData = await img.toByteData(format: ui.ImageByteFormat.png);
          if (byteData != null) {
            await File(p.join(outDir.path, fileName))
                .writeAsBytes(byteData.buffer.asUint8List());
          }
        });
      }

      await snap(
        'library.png',
        LibraryTab(viewModel: vm),
        title: 'YoMiTsu • Library',
      );
      await snap(
        'sources.png',
        SourcesTab(viewModel: vm),
        title: 'YoMiTsu • Sources (5 Hubs)',
        preloadBanners: true,
      );
      await snap(
        'history.png',
        HistoryTab(viewModel: vm),
        title: 'YoMiTsu • History',
      );
      await snap(
        'detail_reader.png',
        Container(
          color: const Color(0xFF0E1220),
          padding: const EdgeInsets.all(40),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: const [
                    Text(
                      'THE PRIMORDIAL LAW  •  CH. 1402',
                      style: TextStyle(
                        color: Color(0xFF00E5FF),
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.2,
                      ),
                    ),
                    SizedBox(height: 16),
                    Text(
                      'The Primordial Dao Star',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 32,
                        fontWeight: FontWeight.w800,
                        fontFamily: 'serif',
                      ),
                    ),
                    SizedBox(height: 22),
                    Text(
                      'Beneath the swirling nebula of the Immortal Court, the ancient stone tablet pulsed with celestial light. Each rune translated cleanly into English and cached permanently for offline reading.',
                      style: TextStyle(
                        color: Color(0xFFDCE3F5),
                        fontSize: 19,
                        height: 1.7,
                        fontFamily: 'serif',
                      ),
                    ),
                    SizedBox(height: 14),
                    Text(
                      'English (Auto)  •  Cached Offline in SQLite v4',
                      style: TextStyle(color: Color(0xFF8E9AB8), fontSize: 14, height: 1.5),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 36),
              Container(
                width: 440,
                height: 300,
                decoration: BoxDecoration(
                  color: const Color(0xFF13182B),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: const Color(0xFF232C4A)),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: const [
                    Icon(
                      Icons.smart_display_outlined,
                      size: 72,
                      color: AppTheme.amberGlow,
                    ),
                    SizedBox(height: 12),
                    Text(
                      'Built-In Donghua / Drama / Video Player',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 17,
                      ),
                    ),
                    SizedBox(height: 6),
                    Text(
                      'MP4 / HLS (.m3u8) • Server Switcher • Auto-Play Next',
                      style: TextStyle(color: Colors.white60, fontSize: 13),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        title: 'YoMiTsu • Built-In Readers & Player',
      );

      await tester.runAsync(() async {
        await db.close();
        await tmp.delete(recursive: true);
      });
    },
    skip: !shouldRun,
  );
}
