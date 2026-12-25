import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Universal 18+ Gatekeeper, Auto-Incognito Engine, and Privacy/Security preferences.
class SecurityGatekeeper extends ChangeNotifier {
  SecurityGatekeeper._();
  static final SecurityGatekeeper instance = SecurityGatekeeper._();

  static const _kHide18 = 'v3_hide_18_content';
  static const _kAutoIncognito18 = 'v3_auto_incognito_18';
  static const _kQuickIncognito = 'v3_quick_incognito';
  static const _kHideNsfwShortcuts = 'v3_hide_nsfw_shortcuts';
  static const _kDisableNsfwNotifs = 'v3_disable_nsfw_notifs';
  static const _kDoNotSuggestNsfw = 'v3_no_suggest_nsfw';
  static const _kHideNsfwDiscord = 'v3_hide_nsfw_discord';
  static const _kFlagSecure = 'v3_flag_secure';
  static const _kAppLockPinHash = 'v3_app_lock_pin_hash';

  bool _hide18Content = true;
  bool _autoIncognitoFor18Plus = true;
  bool _quickIncognitoActive = false;
  bool _hideNsfwShortcuts = true;
  bool _disableNsfwNotifications = true;
  bool _doNotSuggestNsfw = true;
  bool _hideNsfwFromDiscordRpc = true;
  bool _flagSecureEnabled = false;
  String? _pinHash;
  bool _isUnlockedThisSession = true;
  bool _loaded = false;

  bool get hide18Content => _hide18Content;
  bool get autoIncognitoFor18Plus => _autoIncognitoFor18Plus;
  bool get quickIncognitoActive => _quickIncognitoActive;
  bool get hideNsfwShortcuts => _hideNsfwShortcuts;
  bool get disableNsfwNotifications => _disableNsfwNotifications;
  bool get doNotSuggestNsfw => _doNotSuggestNsfw;
  bool get hideNsfwFromDiscordRpc => _hideNsfwFromDiscordRpc;
  bool get flagSecureEnabled => _flagSecureEnabled;
  bool get hasAppLockPin => _pinHash != null && _pinHash!.isNotEmpty;
  bool get isUnlockedThisSession => _isUnlockedThisSession;

  Future<void> ensureLoaded() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      _hide18Content = prefs.getBool(_kHide18) ?? false;
      _autoIncognitoFor18Plus = prefs.getBool(_kAutoIncognito18) ?? true;
      _quickIncognitoActive = prefs.getBool(_kQuickIncognito) ?? false;
      _hideNsfwShortcuts = prefs.getBool(_kHideNsfwShortcuts) ?? true;
      _disableNsfwNotifications = prefs.getBool(_kDisableNsfwNotifs) ?? true;
      _doNotSuggestNsfw = prefs.getBool(_kDoNotSuggestNsfw) ?? true;
      _hideNsfwFromDiscordRpc = prefs.getBool(_kHideNsfwDiscord) ?? true;
      _flagSecureEnabled = prefs.getBool(_kFlagSecure) ?? false;
      _pinHash = prefs.getString(_kAppLockPinHash);
      if (hasAppLockPin) {
        _isUnlockedThisSession = false;
      }
      notifyListeners();
    } catch (_) {}
  }

  /// Returns whether history/feed/statistics may be recorded for an item.
  bool shouldRecordActivity({required bool isAdult}) {
    if (_quickIncognitoActive) return false;
    if (isAdult && _autoIncognitoFor18Plus) return false;
    return true;
  }

  /// Returns whether an item should be visible in global search or History.
  bool isItemVisible({required bool isAdult}) {
    if (_hide18Content && isAdult) return false;
    return true;
  }

  /// Returns whether Discord Rich Presence may broadcast this item.
  bool shouldBroadcastDiscord({required bool isAdult}) {
    if (_quickIncognitoActive) return false;
    if (isAdult && (_autoIncognitoFor18Plus || _hideNsfwFromDiscordRpc)) {
      return false;
    }
    return true;
  }

  Future<void> setHide18Content(bool value) async {
    _hide18Content = value;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kHide18, value);
  }

  Future<void> setAutoIncognitoFor18Plus(bool value) async {
    _autoIncognitoFor18Plus = value;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kAutoIncognito18, value);
  }

  Future<void> setQuickIncognito(bool value) async {
    _quickIncognitoActive = value;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kQuickIncognito, value);
  }

  Future<void> setGranularNsfw({
    bool? hideShortcuts,
    bool? disableNotifs,
    bool? noSuggest,
    bool? hideDiscord,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    if (hideShortcuts != null) {
      _hideNsfwShortcuts = hideShortcuts;
      await prefs.setBool(_kHideNsfwShortcuts, hideShortcuts);
    }
    if (disableNotifs != null) {
      _disableNsfwNotifications = disableNotifs;
      await prefs.setBool(_kDisableNsfwNotifs, disableNotifs);
    }
    if (noSuggest != null) {
      _doNotSuggestNsfw = noSuggest;
      await prefs.setBool(_kDoNotSuggestNsfw, noSuggest);
    }
    if (hideDiscord != null) {
      _hideNsfwFromDiscordRpc = hideDiscord;
      await prefs.setBool(_kHideNsfwDiscord, hideDiscord);
    }
    notifyListeners();
  }

  Future<void> setFlagSecure(bool value) async {
    _flagSecureEnabled = value;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kFlagSecure, value);
  }

  static String _hashPin(String pin) {
    // Simple deterministic salted FNV-1a hex digest for local lock verification.
    var h1 = 0x811c9dc5;
    final salted = 'yomitsu-pin-v3:$pin';
    for (final unit in salted.codeUnits) {
      h1 ^= unit;
      h1 = (h1 * 0x01000193) & 0xFFFFFFFF;
    }
    return h1.toRadixString(16).padLeft(8, '0');
  }

  Future<void> setAppLockPin(String? pin) async {
    final prefs = await SharedPreferences.getInstance();
    if (pin == null || pin.trim().isEmpty) {
      _pinHash = null;
      _isUnlockedThisSession = true;
      await prefs.remove(_kAppLockPinHash);
    } else {
      _pinHash = _hashPin(pin.trim());
      _isUnlockedThisSession = true;
      await prefs.setString(_kAppLockPinHash, _pinHash!);
    }
    notifyListeners();
  }

  bool verifyAndUnlockPin(String candidate) {
    if (!hasAppLockPin) {
      _isUnlockedThisSession = true;
      notifyListeners();
      return true;
    }
    if (_hashPin(candidate.trim()) == _pinHash) {
      _isUnlockedThisSession = true;
      notifyListeners();
      return true;
    }
    return false;
  }

  void lockSession() {
    if (hasAppLockPin) {
      _isUnlockedThisSession = false;
      notifyListeners();
    }
  }
}
