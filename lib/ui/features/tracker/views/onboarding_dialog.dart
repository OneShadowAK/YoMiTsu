import 'package:material_ui/material_ui.dart';

/// Clean 3-step interactive onboarding walkthrough shown on first launch
/// or reopened anytime from the `?` button in the app bar.
class OnboardingDialog extends StatefulWidget {
  const OnboardingDialog({super.key, required this.onComplete});

  final VoidCallback onComplete;

  @override
  State<OnboardingDialog> createState() => _OnboardingDialogState();
}

class _OnboardingDialogState extends State<OnboardingDialog> {
  final PageController _controller = PageController();
  int _page = 0;

  static const List<({IconData icon, String title, String body, List<String> bullets})>
      _steps = [
    (
      icon: Icons.public,
      title: 'Track Novels, Donghua, Anime & Comics',
      body: 'Paste a URL or Qidian Book ID — the smart multi-tier engine picks the right backend automatically.',
      bullets: [
        'Qidian: Book ID (e.g., 1042108416) or qidian.com/book/... URL (+ Auto-EN)',
        'QuickNovel engines: AllNovel, NovelFull, ReadNovelFull, FreeWebNovel, FanMTL, WuxiaBox, MTLNovel & Madara',
        'Kotatsu-Redo comics: AsuraScans (JSON API), Weeb Central (HTMX), FlameComics, MangaKatana, MangaHere, MangaRead, Manhwatop, Toonily, ArenaScan, ThunderScans & Kiryuu',
        'Donghua & Drama: AnimeXin, DonghuaStream (base64 mirror decoder), AniList GraphQL & KissKH API',
        'RSS / Atom / WordPress / Any Website: auto-discovers feeds or scans chapter links, with optional CSS selector override',
      ],
    ),
    (
      icon: Icons.notifications_active_outlined,
      title: 'Background Tracking When Closed',
      body: 'Get native OS notifications even when you are not staring at the app.',
      bullets: [
        'Android: WorkManager checks every 15 minutes when connected. Set Battery to Unrestricted in Settings so Doze does not delay alerts.',
        'Linux Desktop: Closing the window minimizes to the system tray while polling continues. Use Quit in the tray menu to exit.',
        'Baseline scrape: First check records the current release quietly unless enabled in Settings.',
      ],
    ),
    (
      icon: Icons.backup_outlined,
      title: 'Manage Releases, Quiet Hours & Backups',
      body: 'Built for translators and daily readers with full local SQLite persistence.',
      bullets: [
        'Filter Library and Releases by Novels, Donghua, Anime, Comics, or Custom.',
        'Toggle Pending ↔ Completed, open links directly, or Share / Copy links.',
        'Switch History layouts anytime across Cards, Grid, and Compact modes.',
        'Mute noisy series per card, schedule Quiet Hours, and Export/Import .json backups anytime.',
        'Cancelable in-app GitHub Releases self-updater checks every 6 hours.',
      ],
    ),
  ];

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _next() {
    if (_page < _steps.length - 1) {
      _controller.nextPage(
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOutCubic,
      );
    } else {
      widget.onComplete();
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Dialog(
      insetPadding: const EdgeInsets.all(20),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520, maxHeight: 540),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(24),
          child: Column(
            children: [
              Container(
                padding: const EdgeInsets.all(18),
                decoration: const BoxDecoration(
                  color: Color(0xFF0E1324),
                  image: DecorationImage(
                    image: AssetImage('assets/ui_backgrounds/welcome_guide_bg.png'),
                    fit: BoxFit.cover,
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(18),
                      child: Image.asset(
                        'assets/app_icon.png',
                        width: 68,
                        height: 68,
                        fit: BoxFit.cover,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'YoMiTsu (ヨミツ)',
                            style: theme.textTheme.titleMedium?.copyWith(
                              color: Colors.white,
                              fontWeight: FontWeight.w900,
                              fontSize: 19,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Read • Watch • Track (${_page + 1}/${_steps.length})',
                            style: theme.textTheme.labelLarge?.copyWith(
                              color: const Color(0xFF00E5FF),
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  IconButton(
                    tooltip: 'Close guide',
                    onPressed: () {
                      widget.onComplete();
                      Navigator.of(context).pop();
                    },
                    icon: const Icon(Icons.close),
                  ),
                ],
                ),
              ),
              const SizedBox(height: 12),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: PageView.builder(
                  controller: _controller,
                  itemCount: _steps.length,
                  onPageChanged: (idx) => setState(() => _page = idx),
                  itemBuilder: (context, idx) {
                    final step = _steps[idx];
                    return SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: 48,
                            height: 48,
                            decoration: BoxDecoration(
                              color: scheme.primaryContainer,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Icon(
                              step.icon,
                              color: scheme.onPrimaryContainer,
                              size: 26,
                            ),
                          ),
                          const SizedBox(height: 14),
                          Text(
                            step.title,
                            style: theme.textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            step.body,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 14),
                          ...step.bullets.map(
                            (b) => Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Icon(
                                    Icons.check_circle_outline,
                                    size: 18,
                                    color: scheme.primary,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      b,
                                      style: theme.textTheme.bodyMedium,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
                ),
              ),
              const SizedBox(height: 12),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 18),
                child: Row(
                children: [
                  Row(
                    children: List.generate(_steps.length, (idx) {
                      final active = idx == _page;
                      return AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        margin: const EdgeInsets.only(right: 6),
                        width: active ? 22 : 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: active ? scheme.primary : scheme.outlineVariant,
                          borderRadius: BorderRadius.circular(999),
                        ),
                      );
                    }),
                  ),
                  const Spacer(),
                  if (_page > 0)
                    TextButton(
                      onPressed: () => _controller.previousPage(
                        duration: const Duration(milliseconds: 220),
                        curve: Curves.easeOutCubic,
                      ),
                      child: const Text('Back'),
                    ),
                  const SizedBox(width: 6),
                  FilledButton(
                    onPressed: _next,
                    child: Text(_page == _steps.length - 1 ? 'Get Started' : 'Next'),
                  ),
                ],
              ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
