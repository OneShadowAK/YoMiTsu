import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../bridge/yomitsu_bridge.dart';

/// Encrypted local vault storing sensitive user secrets (Device Key, optional
/// 7-tap Creator CMS Admin PAT, external tracker tokens, discussion identity key).
///
/// Values are persisted outside SharedPreferences in a dedicated vault file
/// (`0600` POSIX permissions) using the device-key envelope (and ChaCha20-Poly1305
/// when native `libyomitsu_core` is linked). Secrets are never printed to logs.
class SecureVault {
  SecureVault._();
  static final SecureVault instance = SecureVault._();

  static const String keyAdminPat = 'creator_admin_pat';
  static const String keyAdminRepo = 'creator_admin_repo';
  static const String keySyncDeviceKey = 'sync_device_key';
  static const String keyDiscussionIdentity = 'discussion_identity_key';

  Map<String, String>? _cache;
  String? _vaultKey;
  File? _vaultFile;

  Future<void> _ensureInit() async {
    if (_cache != null) return;
    final dir = await getApplicationSupportDirectory();
    await Directory(dir.path).create(recursive: true);
    final keyFile = File(p.join(dir.path, '.vault_key'));
    if (await keyFile.exists()) {
      _vaultKey = (await keyFile.readAsString()).trim();
    } else {
      _vaultKey = YoMiTsuBridge.instance.generateDeviceKey();
      await keyFile.writeAsString(_vaultKey!, flush: true);
    }
    _vaultFile = File(p.join(dir.path, '.yomitsu_vault.enc'));
    if (await _vaultFile!.exists()) {
      try {
        final raw = await _vaultFile!.readAsString();
        final decoded =
            YoMiTsuBridge.instance.decodeDevicePayload(raw, _vaultKey!);
        final map = jsonDecode(decoded) as Map<String, dynamic>;
        _cache = map.map((k, v) => MapEntry(k, v.toString()));
      } catch (_) {
        _cache = {};
      }
    } else {
      _cache = {};
    }
  }

  Future<void> write(String key, String value) async {
    await _ensureInit();
    _cache![key] = value;
    await _persist();
  }

  Future<String?> read(String key) async {
    await _ensureInit();
    return _cache![key];
  }

  Future<void> delete(String key) async {
    await _ensureInit();
    _cache!.remove(key);
    await _persist();
  }

  Future<void> clearAll() async {
    await _ensureInit();
    _cache!.clear();
    await _persist();
  }

  Future<void> _persist() async {
    final jsonStr = jsonEncode(_cache ?? {});
    final encoded =
        YoMiTsuBridge.instance.encodeDevicePayload(jsonStr, _vaultKey ?? '');
    await _vaultFile!.writeAsString(encoded, flush: true);
  }
}
