import 'dart:async';

import 'package:shared_preferences/shared_preferences.dart';

import '../../core/security/security_gatekeeper.dart';
import '../../core/storage/secure_vault.dart';
import '../../data/services/ad_block_service.dart';

/// Persists first-run onboarding state, version upgrade showcase tracking,
/// and initial RPG setup choices.
class StartupPreferences {
  StartupPreferences._();

  static const String currentAppVersion = '3.3.0';
  static const String _kIsFirstRun = 'v3_is_first_run';
  static const String _kLastOpenedVersion = 'v3_last_opened_version';
  static const String _kDontShowWhatsNewFor = 'v3_dont_show_whats_new_for';
  static const String _kLiveTranslationEnabled = 'v3_live_translation_enabled';
  static const String _kStartingWorldId = 'v3_starting_world_id';
  static const String _kNicknamePref = 'v3_discussion_nickname';
  static const String _kVaultNicknameKey = 'user_nickname';

  static Future<StartupState> load() async {
    final prefs = await SharedPreferences.getInstance();
    final isFirstRun = prefs.getBool(_kIsFirstRun) ?? true;
    final lastVersion = prefs.getString(_kLastOpenedVersion);
    final suppressed = prefs.getString(_kDontShowWhatsNewFor);
    final startingWorldId = prefs.getString(_kStartingWorldId);
    final liveTranslate = prefs.getBool(_kLiveTranslationEnabled) ?? true;
    final nickname = prefs.getString(_kNicknamePref) ?? 'Shadow';

    final shouldShowWhatsNew = !isFirstRun &&
        lastVersion != currentAppVersion &&
        suppressed != '3.0.x';

    return StartupState(
      isFirstRun: isFirstRun,
      lastOpenedVersion: lastVersion,
      shouldShowWhatsNew: shouldShowWhatsNew,
      liveTranslationEnabled: liveTranslate,
      startingWorldId: startingWorldId,
      nickname: nickname,
    );
  }

  static Future<void> completeFirstInstall({
    required String nickname,
    required bool enableBraveShields,
    required bool autoIncognito18Plus,
    required bool enableLiveTranslation,
    String? startingWorldId,
  }) async {
    final cleanNick = nickname.trim().isEmpty ? 'Shadow' : nickname.trim();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kIsFirstRun, false);
    await prefs.setString(_kLastOpenedVersion, currentAppVersion);
    await prefs.setBool(_kLiveTranslationEnabled, enableLiveTranslation);
    await prefs.setString(_kNicknamePref, cleanNick);
    if (startingWorldId != null && startingWorldId.isNotEmpty) {
      await prefs.setString(_kStartingWorldId, startingWorldId);
    } else {
      await prefs.remove(_kStartingWorldId);
    }

    unawaited(
      SecureVault.instance
          .write(_kVaultNicknameKey, cleanNick)
          .catchError((_) {}),
    );
    await AdBlockService.instance.setEnabled(enableBraveShields);
    await SecurityGatekeeper.instance.setAutoIncognitoFor18Plus(
      autoIncognito18Plus,
    );
  }

  static Future<void> markWhatsNewSeen({bool suppressMinorSeries = false}) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kLastOpenedVersion, currentAppVersion);
    if (suppressMinorSeries) {
      await prefs.setString(_kDontShowWhatsNewFor, '3.0.x');
    }
  }
}

class StartupState {
  const StartupState({
    required this.isFirstRun,
    required this.lastOpenedVersion,
    required this.shouldShowWhatsNew,
    required this.liveTranslationEnabled,
    required this.startingWorldId,
    required this.nickname,
  });

  final bool isFirstRun;
  final String? lastOpenedVersion;
  final bool shouldShowWhatsNew;
  final bool liveTranslationEnabled;
  final String? startingWorldId;
  final String nickname;
}
