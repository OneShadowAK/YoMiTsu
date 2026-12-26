import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:yomitsu/core/config/github_config.dart';

void main() {
  group('v3.5.2 Release, Drama & Captcha Flow Integrity', () {
    test('release.yml wires notify-telegram using secrets.TELEGRAM_BOT_TOKEN', () {
      final yml = File('.github/workflows/release.yml').readAsStringSync();
      expect(yml, contains('notify-telegram:'));
      expect(yml, contains('scripts/notify_telegram.py'));
      expect(yml, contains('secrets.TELEGRAM_BOT_TOKEN'));
    });

    test('pubspec.yaml declares v3.5.3+18, flutter_localizations & generate: true', () {
      final pub = File('pubspec.yaml').readAsStringSync();
      expect(pub, contains('version: 3.5.3+18'));
      expect(pub, contains('flutter_localizations:'));
      expect(pub, contains('generate: true'));
      expect(GitHubConfig.telegramCommunityUrl, startsWith('https://t.me/'));
    });

    test('VerificationWebViewDialog keeps 500ms cookie & DOM clearance polling', () {
      final src = File('lib/ui/core/verification_webview_dialog.dart').readAsStringSync();
      expect(src, contains('Duration(milliseconds: 500)'));
      expect(src, contains('cf_clearance'));
      expect(src, contains('__ddg1'));
    });

    test('EpisodePlayerPage renders separated DramaDownloadPill badges', () {
      final src = File('lib/ui/features/tracker/views/episode_player_page.dart').readAsStringSync();
      expect(src, contains('DramaDownloadPill'));
    });
  });
}
