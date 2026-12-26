import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../../domain/models/media_type.dart';
import '../../../domain/models/reading_stats.dart';
import '../../../features/telemetry/live_telemetry_service.dart';
import '../../core/referer_network_image.dart';
import '../tracker/view_models/tracker_view_model.dart';

/// Kotatsu / Material-You-inspired game-like **Reading Statistics** screen
/// with vibrant bento KPI tiles, 7-day bar chart, RPG rank card backed by
/// `assets/ui_backgrounds/stats_bg.png`, Top series list, and launch card
/// into the full-screen story-style **2026 Reading Wrap**.
class StatisticsWrappedPage extends StatefulWidget {
  const StatisticsWrappedPage({super.key, required this.viewModel});

  final TrackerViewModel viewModel;

  @override
  State<StatisticsWrappedPage> createState() => _StatisticsWrappedPageState();
}

class _StatisticsWrappedPageState extends State<StatisticsWrappedPage> {
  StatsPeriod _period = StatsPeriod.month;
  String _mediaFilter = 'all'; // all | novels | comics | watch
  ReadingStatisticsSnapshot? _snapshot;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    LiveTelemetryService.instance.ensureLoaded();
    LiveTelemetryService.instance.addListener(_onLiveTelemetryTick);
    _load();
  }

  void _onLiveTelemetryTick() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    LiveTelemetryService.instance.removeListener(_onLiveTelemetryTick);
    super.dispose();
  }

  Set<MediaType>? get _filterSet => switch (_mediaFilter) {
        'novels' => {MediaType.novel},
        'comics' => {MediaType.comic, MediaType.hentaiReading},
        'watch' => {
            MediaType.donghua,
            MediaType.anime,
            MediaType.drama,
            MediaType.video,
            MediaType.hentaiStreaming,
          },
        _ => null,
      };

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final snap = await widget.viewModel
          .loadStatistics(
            _period,
            filterTypes: _filterSet,
          )
          .timeout(const Duration(seconds: 8));
      if (!mounted) return;
      setState(() {
        _snapshot = snap;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _snapshot ??= ReadingStatisticsSnapshot(
          period: _period,
          totalSeconds: 0,
          previousPeriodSeconds: 0,
          totalPages: 0,
          totalChapters: 0,
          totalEpisodes: 0,
          uniqueSeriesCount: 0,
          uniqueSourcesCount: 0,
          sessionCount: 0,
          currentStreakDays: 0,
          bestStreakDays: 0,
          last7DaysStreakMask: const [false, false, false, false, false, false, false],
          last7Days: const [],
          peakDayLabel: '—',
          topSeries: const [],
          mediaBreakdown: const {},
          rankTitle: 'Novice Reader',
          rankLevel: 1,
          xpProgress: 0.0,
          readerType: 'Explorer',
        );
        _loading = false;
      });
    }
  }

  void _openWrappedStory(ReadingStatisticsSnapshot snap) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => ReadingWrapStoryPage(snapshot: snap),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final snap = _snapshot;
    return Scaffold(
      backgroundColor: const Color(0xFF000000),
      appBar: AppBar(
        backgroundColor: const Color(0xFF000000),
        title: const Text(
          'Reading statistics',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        actions: [
          if (snap != null)
            IconButton(
              tooltip: 'Open 2026 Reading Wrap',
              onPressed: () => _openWrappedStory(snap),
              icon: const Icon(Icons.auto_awesome, color: Color(0xFFFDE047)),
            ),
        ],
      ),
      body: Column(
        children: [
          // Period pill selector (`Day | Week | Month | Year | All time`)
          Container(
            margin: const EdgeInsets.fromLTRB(16, 4, 16, 10),
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: const Color(0xFF1A1C23),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Row(
              children: StatsPeriod.values.map((p) {
                final active = p == _period;
                return Expanded(
                  child: GestureDetector(
                    onTap: () {
                      if (_period == p) return;
                      _period = p;
                      _load();
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      decoration: BoxDecoration(
                        color: active
                            ? const Color(0xFFC7D2FE)
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      alignment: Alignment.center,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          p.label,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: active ? FontWeight.w800 : FontWeight.w600,
                            color: active
                                ? const Color(0xFF111827)
                                : Colors.white70,
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
          // Filter chips (`All | Novels | Comics | Watch`)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final item in const [
                    ('all', 'All'),
                    ('novels', 'Novels'),
                    ('comics', 'Comics'),
                    ('watch', 'Watch'),
                  ])
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: FilterChip(
                        label: Text(item.$2),
                        selected: _mediaFilter == item.$1,
                        onSelected: (_) {
                          _mediaFilter = item.$1;
                          _load();
                        },
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: _loading || snap == null
                ? const Center(child: CircularProgressIndicator())
                : _buildContent(snap),
          ),
        ],
      ),
    );
  }

  Widget _buildContent(ReadingStatisticsSnapshot snap) {
    final hours = snap.totalSeconds ~/ 3600;
    final mins = (snap.totalSeconds % 3600) ~/ 60;
    final delta = snap.deltaPercent.round();
    final deltaLabel = delta >= 0 ? '+$delta%' : '$delta%';
    final daysInPeriod = switch (_period) {
      StatsPeriod.day => 1,
      StatsPeriod.week => 7,
      StatsPeriod.month => 30,
      StatsPeriod.year => 365,
      StatsPeriod.allTime => 30,
    };
    final avgPerDay = (snap.totalMinutes / daysInPeriod).round();
    final maxMin = snap.last7Days.fold<int>(
      1,
      (m, pt) => pt.minutes > m ? pt.minutes : m,
    );

    final live = LiveTelemetryService.instance;
    final liveTotalMins = (live.totalSeconds / 60).ceil();
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 32),
      children: [
        // Real-Time Live Telemetry Strip (updates automatically while reading/TTS/watching)
        Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            color: const Color(0xFF0E1729),
            border: Border.all(
              color: const Color(0xFF10B981).withValues(alpha: 0.45),
            ),
          ),
          child: Row(
            children: [
              const Icon(Icons.bolt_rounded, color: Color(0xFF10B981), size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'LIVE: ${live.chaptersRead} ch • ${live.pagesViewed} pg • '
                  '${live.episodesWatched} ep • ${liveTotalMins}m • '
                  '${live.currentStreakDays}d streak',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
        // RPG Rank & Level Hero Card (backed by AI stats_bg.png)
        Container(
          padding: const EdgeInsets.all(16),
          margin: const EdgeInsets.only(bottom: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            image: const DecorationImage(
              image: AssetImage('assets/ui_backgrounds/stats_bg.png'),
              fit: BoxFit.cover,
            ),
            border: Border.all(
              color: const Color(0xFF00E5FF).withValues(alpha: 0.35),
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 54,
                height: 54,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: const LinearGradient(
                    colors: [Color(0xFF00E5FF), Color(0xFF7C3AED)],
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF00E5FF).withValues(alpha: 0.4),
                      blurRadius: 12,
                    ),
                  ],
                ),
                alignment: Alignment.center,
                child: Text(
                  'Lv.${snap.rankLevel}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w900,
                    fontSize: 14,
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      snap.rankTitle.toUpperCase(),
                      style: const TextStyle(
                        color: Color(0xFFFDE047),
                        fontSize: 12,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 1.0,
                      ),
                    ),
                    Text(
                      snap.readerType,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 17,
                      ),
                    ),
                    const SizedBox(height: 6),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: LinearProgressIndicator(
                        value: snap.xpProgress,
                        minHeight: 6,
                        backgroundColor: Colors.white12,
                        valueColor: const AlwaysStoppedAnimation(Color(0xFF00E5FF)),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),

        // Bento Row 1: Tall Blue Time Card + Stacked Red Streak & Green Pages
        SizedBox(
          height: 244,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: const Color(0xFF1D4ED8),
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          color: const Color(0xFFFDE68A),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: const Icon(
                          Icons.timer_outlined,
                          color: Color(0xFF1E293B),
                          size: 28,
                        ),
                      ),
                      const Spacer(),
                      const Text(
                        'Time spent',
                        style: TextStyle(color: Colors.white70, fontSize: 13),
                      ),
                      const SizedBox(height: 4),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          hours > 0 ? '${hours}h ${mins}m' : '${mins}m',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 34,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          '🔥 $deltaLabel vs prev',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '≈ ${avgPerDay}m a day',
                        style: const TextStyle(color: Colors.white70, fontSize: 11),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  children: [
                    Expanded(
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: const Color(0xFF88131B),
                          borderRadius: BorderRadius.circular(24),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text(
                              'Day streak',
                              style: TextStyle(color: Colors.white70, fontSize: 12),
                            ),
                            Text(
                              '${snap.currentStreakDays} days',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 22,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                            Row(
                              children: snap.last7DaysStreakMask.map((active) {
                                return Container(
                                  width: 10,
                                  height: 10,
                                  margin: const EdgeInsets.only(right: 5),
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: active
                                        ? Colors.white
                                        : Colors.white24,
                                  ),
                                );
                              }).toList(),
                            ),
                            Text(
                              'Best ${snap.bestStreakDays} days',
                              style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Expanded(
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: const Color(0xFF0B6B3A),
                          borderRadius: BorderRadius.circular(24),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text(
                              'Pages',
                              style: TextStyle(color: Colors.white70, fontSize: 12),
                            ),
                            Text(
                              '${snap.totalPages}',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 24,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.16),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                '${snap.totalChapters} ch • ${snap.totalEpisodes} ep',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),

        // Bento Row 2: 3 Mini Colored KPI Tiles
        Row(
          children: [
            _MiniTile(
              color: const Color(0xFF854D0E),
              value: '${snap.uniqueSeriesCount}',
              label: 'series',
            ),
            const SizedBox(width: 10),
            _MiniTile(
              color: const Color(0xFF5B21B6),
              value: '${snap.sessionCount}',
              label: 'sessions',
            ),
            const SizedBox(width: 10),
            _MiniTile(
              color: const Color(0xFF115E59),
              value: '${snap.avgMinutesPerSession}m',
              label: 'per session',
            ),
          ],
        ),
        const SizedBox(height: 12),

        // Last 7 days vertical bar chart card
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: const Color(0xFF171921),
            borderRadius: BorderRadius.circular(24),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Last 7 days',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFF7F1D1D),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      'Peak · ${snap.peakDayLabel}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              SizedBox(
                height: 150,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: snap.last7Days.map((pt) {
                    final frac = maxMin > 0
                        ? (pt.minutes / maxMin).clamp(0.06, 1.0)
                        : 0.06;
                    final barColor = pt.isPeak
                        ? const Color(0xFFFCA5A5)
                        : const Color(0xFFC7D2FE);
                    return Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            Expanded(
                              child: Container(
                                alignment: Alignment.bottomCenter,
                                decoration: BoxDecoration(
                                  color: const Color(0xFF282B36),
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                child: FractionallySizedBox(
                                  heightFactor: pt.minutes > 0 ? frac : 0.0,
                                  widthFactor: 1.0,
                                  child: Container(
                                    decoration: BoxDecoration(
                                      color: barColor,
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                    padding: const EdgeInsets.only(top: 6),
                                    alignment: Alignment.topCenter,
                                    child: pt.minutes > 0
                                        ? Text(
                                            '${pt.minutes}',
                                            style: const TextStyle(
                                              color: Color(0xFF111827),
                                              fontSize: 10.5,
                                              fontWeight: FontWeight.w900,
                                            ),
                                          )
                                        : null,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              pt.label,
                              style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'minutes read / watched per day',
                style: TextStyle(color: Colors.white54, fontSize: 11.5),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Purple 2026 Reading Wrap Launch Card
        InkWell(
          borderRadius: BorderRadius.circular(24),
          onTap: () => _openWrappedStory(snap),
          child: Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: const Color(0xFF6D4AFF),
              borderRadius: BorderRadius.circular(24),
            ),
            child: Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: const BoxDecoration(
                    color: Color(0xFFE0D9FF),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.auto_awesome,
                    color: Color(0xFF2E1065),
                  ),
                ),
                const SizedBox(width: 14),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Your 2026 Reading Wrap',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      SizedBox(height: 2),
                      Text(
                        'Hours, top series, streaks and your reader type',
                        style: TextStyle(color: Colors.white70, fontSize: 12),
                      ),
                    ],
                  ),
                ),
                Container(
                  width: 40,
                  height: 40,
                  decoration: const BoxDecoration(
                    color: Color(0xFFFDE047),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.chevron_right,
                    color: Color(0xFF111827),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 18),

        // Top series podium
        Row(
          children: [
            const Expanded(
              child: Text(
                'Top series',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 19,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
            Text(
              '${snap.uniqueSeriesCount} series tracked',
              style: const TextStyle(color: Colors.white54, fontSize: 12),
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (snap.topSeries.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 24),
            child: Center(
              child: Text(
                'Start reading or watching to unlock your Top Series & Wrapped card!',
                style: TextStyle(color: Colors.white60),
                textAlign: TextAlign.center,
              ),
            ),
          )
        else
          for (var i = 0; i < snap.topSeries.length; i++)
            _TopSeriesCard(stat: snap.topSeries[i], index: i),
      ],
    );
  }
}

class _MiniTile extends StatelessWidget {
  const _MiniTile({
    required this.color,
    required this.value,
    required this.label,
  });

  final Color color;
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              value,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 22,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Colors.white70, fontSize: 11.5),
            ),
          ],
        ),
      ),
    );
  }
}

class _TopSeriesCard extends StatelessWidget {
  const _TopSeriesCard({required this.stat, required this.index});

  final TopSeriesStat stat;
  final int index;

  @override
  Widget build(BuildContext context) {
    final pillColor = index.isEven
        ? const Color(0xFF2563EB)
        : const Color(0xFF991B1B);
    final h = stat.durationSeconds ~/ 3600;
    final m = (stat.durationSeconds % 3600) ~/ 60;
    final durLabel = h > 0 ? '${h}h ${m}m' : '${m}m';

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF171921),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 58,
            height: 82,
            child: RefererAwareNetworkImage(
              url: stat.coverUrl,
              title: stat.seriesTitle,
              mediaType: stat.mediaType,
              borderRadius: BorderRadius.circular(12),
              cacheWidth: 160,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        stat.seriesTitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                          fontSize: 14.5,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: pillColor,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        durLabel,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  '${stat.sourceId} • ${stat.chaptersCount} ch/ep • ${stat.pagesCount} pages',
                  style: const TextStyle(color: Colors.white60, fontSize: 11.5),
                ),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: LinearProgressIndicator(
                    value: (stat.progressPercent / 100.0).clamp(0.1, 1.0),
                    minHeight: 7,
                    backgroundColor: Colors.white12,
                    valueColor: AlwaysStoppedAnimation(
                      index.isEven
                          ? const Color(0xFFC7D2FE)
                          : const Color(0xFFFCA5A5),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Full-screen Story-Style **2026 Reading Wrap** viewer matching Screenshot #2,
/// featuring tap-to-step, hold-to-pause, top progress segments, organic `2026`
/// badge, summary pills, and **Download Card (PNG)** via `RepaintBoundary`.
class ReadingWrapStoryPage extends StatefulWidget {
  const ReadingWrapStoryPage({super.key, required this.snapshot});

  final ReadingStatisticsSnapshot snapshot;

  @override
  State<ReadingWrapStoryPage> createState() => _ReadingWrapStoryPageState();
}

class _ReadingWrapStoryPageState extends State<ReadingWrapStoryPage> {
  final GlobalKey _captureKey = GlobalKey();
  int _slide = 0;
  bool _paused = false;
  Timer? _autoTimer;

  static const int _totalSlides = 4;

  @override
  void initState() {
    super.initState();
    _autoTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (!_paused && mounted && _slide < _totalSlides - 1) {
        setState(() => _slide++);
      }
    });
  }

  @override
  void dispose() {
    _autoTimer?.cancel();
    super.dispose();
  }

  Future<void> _exportPng() async {
    try {
      final boundary =
          _captureKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null) return;
      final img = await boundary.toImage(pixelRatio: 2.0);
      final data = await img.toByteData(format: ui.ImageByteFormat.png);
      if (data == null) return;
      final dir = await getDownloadsDirectory() ??
          await getApplicationDocumentsDirectory();
      final outDir = Directory(p.join(dir.path, 'YoMiTsu'));
      await outDir.create(recursive: true);
      final f = File(
        p.join(outDir.path, 'yomitsu_wrap_${DateTime.now().year}.png'),
      );
      await f.writeAsBytes(data.buffer.asUint8List(), flush: true);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Saved Wrapped card to:\n${f.path}')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not export card: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.snapshot;
    final hours = (s.totalSeconds / 3600).toStringAsFixed(1);
    final slides = <({Color bg, String badge, String hero, String title, List<String> pills})>[
      (
        bg: const Color(0xFF1D40A6),
        badge: 'Reading Wrap',
        hero: '${DateTime.now().year}',
        title: 'Your year in\nreading & watching',
        pills: [
          '$hours hours',
          '${s.uniqueSeriesCount} series',
          '${s.uniqueSourcesCount} sources',
        ],
      ),
      (
        bg: const Color(0xFF4C1D95),
        badge: 'RPG Rank Unlocked',
        hero: 'Lv.${s.rankLevel}',
        title: '${s.rankTitle}\n(${s.readerType})',
        pills: [
          '${s.totalChapters} chapters',
          '${s.totalEpisodes} episodes',
          '${s.sessionCount} sessions',
        ],
      ),
      (
        bg: const Color(0xFF88131B),
        badge: 'Dedication Streak',
        hero: '${s.bestStreakDays}d',
        title: 'Longest active\nstreak in ${DateTime.now().year}',
        pills: [
          'Current: ${s.currentStreakDays}d',
          'Peak: ${s.peakDayLabel}',
          '${s.totalPages} pages',
        ],
      ),
      (
        bg: const Color(0xFF065F46),
        badge: 'Top Companion',
        hero: s.topSeries.isNotEmpty
            ? '#1'
            : 'YoMiTsu',
        title: s.topSeries.isNotEmpty
            ? s.topSeries.first.seriesTitle
            : 'Keep exploring!',
        pills: [
          if (s.topSeries.isNotEmpty) '${s.topSeries.first.chaptersCount} ch/ep',
          'All realms tracked',
          'ヨミツ',
        ],
      ),
    ];
    final current = slides[_slide];

    return Scaffold(
      backgroundColor: current.bg,
      body: GestureDetector(
        onLongPressStart: (_) => setState(() => _paused = true),
        onLongPressEnd: (_) => setState(() => _paused = false),
        onTapUp: (d) {
          final half = MediaQuery.of(context).size.width / 2;
          setState(() {
            if (d.localPosition.dx < half && _slide > 0) {
              _slide--;
            } else if (_slide < _totalSlides - 1) {
              _slide++;
            } else {
              Navigator.pop(context);
            }
          });
        },
        child: RepaintBoundary(
          key: _captureKey,
          child: Container(
            color: current.bg,
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: List.generate(_totalSlides, (i) {
                        return Expanded(
                          child: Container(
                            height: 3.5,
                            margin: const EdgeInsets.symmetric(horizontal: 3),
                            decoration: BoxDecoration(
                              color: i <= _slide
                                  ? Colors.white
                                  : Colors.white.withValues(alpha: 0.25),
                              borderRadius: BorderRadius.circular(999),
                            ),
                          ),
                        );
                      }),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        IconButton(
                          onPressed: () => Navigator.pop(context),
                          icon: const Icon(Icons.close, color: Colors.white),
                        ),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Reading Wrap',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 15,
                                ),
                              ),
                              Text(
                                '${DateTime.now().year} · ${_slide + 1} of $_totalSlides',
                                style: const TextStyle(
                                  color: Colors.white70,
                                  fontSize: 11.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: 'Save card PNG',
                          onPressed: _exportPng,
                          icon: const Icon(Icons.download, color: Colors.white),
                        ),
                        IconButton(
                          tooltip: 'Copy summary',
                          onPressed: () async {
                            await Clipboard.setData(
                              ClipboardData(
                                text:
                                    'YoMiTsu ${DateTime.now().year} Wrap: $hours hrs, '
                                    '${s.uniqueSeriesCount} series, ${s.rankTitle} (Lv.${s.rankLevel})',
                              ),
                            );
                            if (!context.mounted) return;
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('Wrapped summary copied!')),
                            );
                          },
                          icon: const Icon(Icons.share, color: Colors.white),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFDCE7FF),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        '✦ ${current.badge}',
                        style: const TextStyle(
                          color: Color(0xFF0F172A),
                          fontWeight: FontWeight.w800,
                          fontSize: 12,
                        ),
                      ),
                    ),
                    const Spacer(),
                    Center(
                      child: Stack(
                        clipBehavior: Clip.none,
                        alignment: Alignment.center,
                        children: [
                          Container(
                            width: 240,
                            height: 190,
                            decoration: BoxDecoration(
                              color: const Color(0xFFDCE7FF),
                              borderRadius: BorderRadius.circular(64),
                            ),
                            alignment: Alignment.center,
                            padding: const EdgeInsets.all(16),
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                current.hero,
                                style: const TextStyle(
                                  color: Color(0xFF0F172A),
                                  fontSize: 64,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ),
                          ),
                          Positioned(
                            top: -16,
                            right: -14,
                            child: Container(
                              width: 54,
                              height: 54,
                              decoration: const BoxDecoration(
                                color: Color(0xFFFDE047),
                                shape: BoxShape.circle,
                              ),
                            ),
                          ),
                          Positioned(
                            bottom: -14,
                            left: -14,
                            child: Container(
                              width: 44,
                              height: 44,
                              decoration: const BoxDecoration(
                                color: Color(0xFFFDBA74),
                                shape: BoxShape.circle,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Spacer(),
                    Text(
                      current.title,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 34,
                        height: 1.08,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (var i = 0; i < current.pills.length; i++)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 7,
                            ),
                            decoration: BoxDecoration(
                              color: const [
                                Color(0xFFDBEAFE),
                                Color(0xFFFDE047),
                                Color(0xFFFECACA),
                              ][i % 3],
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              current.pills[i],
                              style: const TextStyle(
                                color: Color(0xFF0F172A),
                                fontWeight: FontWeight.w800,
                                fontSize: 12.5,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    Text(
                      _paused
                          ? 'Paused — release to continue.'
                          : 'Tap to step through, hold to pause.',
                      style: const TextStyle(color: Colors.white70, fontSize: 13),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
