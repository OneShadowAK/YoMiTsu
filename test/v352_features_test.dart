import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yomitsu/core/l10n/locale_controller.dart';
import 'package:yomitsu/features/settings/app_language_sheet.dart';
import 'package:yomitsu/l10n/app_localizations.dart';

void main() {
  group('v3.5.2 LocaleController & DynamicUiLocaleCache', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      LocaleController.instance.resetForTesting();
    });

    test('supports all 16 bundled locales, RTL detection, and persistent switching', () async {
      expect(LocaleController.bundledLanguages.length, 16);
      expect(LocaleController.isRtlCode('ar'), isTrue);
      expect(LocaleController.isRtlCode('ur'), isTrue);
      expect(LocaleController.isRtlCode('en'), isFalse);

      final ctrl = LocaleController.instance;
      await ctrl.ensureLoaded();
      expect(ctrl.isAuto, isTrue);

      await ctrl.setLocaleCode('hi');
      expect(ctrl.overrideCode, 'hi');
      expect(ctrl.effectiveLocale, const Locale('hi'));

      ctrl.resetForTesting();
      await ctrl.ensureLoaded();
      expect(ctrl.overrideCode, 'hi');

      await ctrl.setLocaleCode(null);
      expect(ctrl.isAuto, isTrue);
      expect(ctrl.effectiveLocale, isNull);
    });

    test('DynamicUiLocaleCache translates once and serves offline from SharedPreferences', () async {
      var hits = 0;
      final mockClient = MockClient((req) async {
        hits++;
        return http.Response(
          jsonEncode([
            [
              ['HistoriqueTest', 'History', null, null, 1]
            ]
          ]),
          200,
        );
      });
      final cache = DynamicUiLocaleCache(client: mockClient);
      final first = await cache.translateAndCache(
        localeCode: 'sv',
        sourceStrings: const {'navHistory': 'History'},
      );
      expect(first['navHistory'], 'HistoriqueTest');
      expect(hits, 1);

      // Second read hits cache with zero network requests
      final second = await cache.translateAndCache(
        localeCode: 'sv',
        sourceStrings: const {'navHistory': 'History'},
      );
      expect(second['navHistory'], 'HistoriqueTest');
      expect(hits, 1);
      cache.close();
    });

    testWidgets('AppLanguageSheet renders Auto + bundled locales and switches live', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: LocaleController.supportedLocales,
          home: const Scaffold(body: AppLanguageSheet()),
        ),
      );
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.byKey(const Key('app_lang_auto_tile')), findsOneWidget);
      expect(find.byKey(const Key('app_lang_hi')), findsOneWidget);
      await tester.tap(find.byKey(const Key('app_lang_hi')));
      await tester.pump(const Duration(milliseconds: 200));
      expect(LocaleController.instance.overrideCode, 'hi');
      await tester.pump(const Duration(seconds: 4));
    });
  });

  group('v3.5.2 Telegram Community config safety', () {
    test('config/telegram_topics.json contains all 5 topics and zero secrets', () {
      final raw = File('config/telegram_topics.json').readAsStringSync();
      expect(raw.toLowerCase(), isNot(contains('bot_token')));
      expect(raw, isNot(matches(RegExp(r'\d{8,12}:AA[A-Za-z0-9_-]{20,}'))));
      final cfg = jsonDecode(raw) as Map<String, dynamic>;
      expect(cfg['chat_id'], '-1005685072238');
      expect(cfg['invite_link'].toString(), startsWith('https://t.me/'));
      final topics = cfg['topics'] as Map<String, dynamic>;
      for (final key in const [
        'releases',
        'source_health',
        'support',
        'donghua_novels',
        'comics_drama',
      ]) {
        final t = topics[key] as Map<String, dynamic>;
        expect(t['message_thread_id'], isA<int>());
      }
    });
  });
}
