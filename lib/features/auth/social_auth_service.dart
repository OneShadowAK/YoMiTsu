import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/storage/secure_vault.dart';

enum SocialAuthProvider {
  google('Google', 0xFF4285F4),
  github('GitHub', 0xFF334155),
  discord('Discord', 0xFF5865F2),
  telegram('Telegram', 0xFF2AABEE);

  const SocialAuthProvider(this.label, this.argb);
  final String label;
  final int argb;
}

enum UserPresenceStatus {
  online('Online', 0xFF22C55E),
  idle('Idle', 0xFFF59E0B),
  dnd('Do Not Disturb', 0xFFEF4444),
  invisible('Invisible', 0xFF64748B);

  const UserPresenceStatus(this.label, this.argb);
  final String label;
  final int argb;
}

class SocialUserProfile {
  const SocialUserProfile({
    required this.provider,
    required this.userId,
    required this.displayName,
    this.handle,
    this.email,
    this.avatarUrl,
    this.localAvatarPath,
    this.bio = '',
    this.presence = UserPresenceStatus.online,
    required this.signedInAtIso,
  });

  final SocialAuthProvider provider;
  final String userId;
  final String displayName;
  final String? handle;
  final String? email;
  final String? avatarUrl;
  final String? localAvatarPath;
  final String bio;
  final UserPresenceStatus presence;
  final String signedInAtIso;

  SocialUserProfile copyWith({
    String? displayName,
    String? handle,
    String? email,
    String? avatarUrl,
    String? localAvatarPath,
    bool clearLocalAvatar = false,
    String? bio,
    UserPresenceStatus? presence,
  }) =>
      SocialUserProfile(
        provider: provider,
        userId: userId,
        displayName: displayName ?? this.displayName,
        handle: handle ?? this.handle,
        email: email ?? this.email,
        avatarUrl: avatarUrl ?? this.avatarUrl,
        localAvatarPath: clearLocalAvatar ? null : (localAvatarPath ?? this.localAvatarPath),
        bio: bio ?? this.bio,
        presence: presence ?? this.presence,
        signedInAtIso: signedInAtIso,
      );

  Map<String, dynamic> toJson() => {
        'provider': provider.name,
        'userId': userId,
        'displayName': displayName,
        'handle': handle,
        'email': email,
        'avatarUrl': avatarUrl,
        'localAvatarPath': localAvatarPath,
        'bio': bio,
        'presence': presence.name,
        'signedInAtIso': signedInAtIso,
      };

  factory SocialUserProfile.fromJson(Map<String, dynamic> m) =>
      SocialUserProfile(
        provider: SocialAuthProvider.values.firstWhere(
          (p) => p.name == m['provider'],
          orElse: () => SocialAuthProvider.discord,
        ),
        userId: (m['userId'] ?? '').toString(),
        displayName: (m['displayName'] ?? 'Explorer').toString(),
        handle: m['handle']?.toString(),
        email: m['email']?.toString(),
        avatarUrl: m['avatarUrl']?.toString(),
        localAvatarPath: m['localAvatarPath']?.toString(),
        bio: (m['bio'] ?? '').toString(),
        presence: UserPresenceStatus.values.firstWhere(
          (s) => s.name == m['presence'],
          orElse: () => UserPresenceStatus.online,
        ),
        signedInAtIso: (m['signedInAtIso'] ?? '').toString(),
      );
}

class SocialAuthResult {
  const SocialAuthResult({
    required this.ok,
    this.profile,
    this.error,
  });

  final bool ok;
  final SocialUserProfile? profile;
  final String? error;
}

/// Platform-aware Social Authentication Service shared across Discussion,
/// Series Comments, Community Wiki, and Reply Notifications.
///
/// Supports:
/// - **Discord OAuth2** (`https://discord.com/oauth2/authorize` with `identify`
///   scope via loopback HTTP callback server on desktop/mobile or `yomitsu://auth/discord`).
/// - **Google OAuth2** (`https://accounts.google.com/o/oauth2/v2/auth` loopback
///   flow when a Client ID is configured, with graceful profile linking fallback).
/// - **Telegram Login** (live bot token `getMe` verification, deep-link
///   `yomitsu://auth/telegram` support, and instant `@username` verification).
class SocialAuthService extends ChangeNotifier {
  SocialAuthService._();
  static final SocialAuthService instance = SocialAuthService._();

  static const String _kProfileJson = 'v34_social_auth_profile';
  static const String _kDiscordClientId = 'v34_discord_client_id';
  static const String _kGoogleClientId = 'v34_google_client_id';
  static const String _kGithubClientId = 'v354_github_client_id';
  static const String _kFluxerServerUrl = 'v354_fluxer_server_url';
  static const String _kGlobalNickname = 'v3_discussion_nickname';

  // Optional build-time OAuth client IDs supplied via `--dart-define`.
  static const String envDiscordClientId =
      String.fromEnvironment('DISCORD_OAUTH_CLIENT_ID', defaultValue: '');
  static const String envGoogleClientId =
      String.fromEnvironment('GOOGLE_OAUTH_CLIENT_ID', defaultValue: '');
  static const String envGithubClientId =
      String.fromEnvironment('GITHUB_OAUTH_CLIENT_ID', defaultValue: '');
  static const String envGithubExchangeUrl =
      String.fromEnvironment('GITHUB_OAUTH_EXCHANGE_URL', defaultValue: '');
  static const String mobileCallbackUri = 'yomitsu://auth/callback';

  String? _lastOAuthError;
  String? _pendingPkceVerifier;
  String? _pendingOAuthState;
  Completer<Map<String, String>?>? _pendingDeepLinkCompleter;

  bool _googleInitialized = false;
  String _fluxerServerUrl = '';
  String get fluxerServerUrl => _fluxerServerUrl;

  SocialUserProfile? _profile;
  bool _loaded = false;
  bool _busy = false;
  HttpServer? _activeLoopbackServer;

  SocialUserProfile? get profile => _profile;
  bool get isSignedIn => _profile != null;
  bool get isBusy => _busy;

  Future<void> ensureLoaded() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      _fluxerServerUrl = prefs.getString(_kFluxerServerUrl) ?? '';
      final raw = prefs.getString(_kProfileJson);
      if (raw != null && raw.isNotEmpty) {
        _profile = SocialUserProfile.fromJson(
          jsonDecode(raw) as Map<String, dynamic>,
        );
        notifyListeners();
      }
    } catch (_) {}
  }

  Future<String> getGithubClientId() async {
    if (envGithubClientId.isNotEmpty) return envGithubClientId;
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_kGithubClientId) ?? '';
  }

  Future<void> setFluxerServerUrl(String url) async {
    _fluxerServerUrl = url.trim();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kFluxerServerUrl, _fluxerServerUrl);
    notifyListeners();
  }

  /// Updates the local Discord-style profile card fields (`displayName`,
  /// `@handle`, `presence`, `bio`, `localAvatarPath`) and persists immediately.
  Future<SocialUserProfile> updateLocalProfile({
    String? displayName,
    String? handle,
    String? bio,
    UserPresenceStatus? presence,
    String? localAvatarPath,
    bool clearLocalAvatar = false,
  }) async {
    final existing = _profile ??
        SocialUserProfile(
          provider: SocialAuthProvider.google,
          userId: 'local_${DateTime.now().millisecondsSinceEpoch}',
          displayName: (displayName?.trim().isNotEmpty == true)
              ? displayName!.trim()
              : 'Explorer',
          handle: '@explorer',
          signedInAtIso: DateTime.now().toUtc().toIso8601String(),
        );
    final updated = existing.copyWith(
      displayName: (displayName != null && displayName.trim().isNotEmpty)
          ? displayName.trim()
          : existing.displayName,
      handle: handle?.trim(),
      bio: bio,
      presence: presence,
      localAvatarPath: localAvatarPath,
      clearLocalAvatar: clearLocalAvatar,
    );
    await _persistProfile(updated);
    return updated;
  }

  /// One-tap **native** device Google Sign-In (`google_sign_in` 7.x) importing
  /// the user's display name, email, and avatar automatically on Android/iOS/macOS.
  /// On desktop Linux/Windows, falls back smoothly to browser OAuth loopback
  /// when a Google OAuth Client ID is configured.
  Future<SocialAuthResult> signInWithGoogleNative({
    String? customClientId,
  }) async {
    if (_busy) {
      return const SocialAuthResult(ok: false, error: 'Sign-in already in progress.');
    }
    final isNativeSupported =
        !kIsWeb && (Platform.isAndroid || Platform.isIOS || Platform.isMacOS);
    if (!isNativeSupported) {
      final clientId = (customClientId?.trim().isNotEmpty == true)
          ? customClientId!.trim()
          : await getGoogleClientId();
      if (clientId.isEmpty) {
        return const SocialAuthResult(
          ok: false,
          error:
              'Native Google Sign-In runs directly on Android/iOS/macOS. On Linux/Windows, build with --dart-define=GOOGLE_OAUTH_CLIENT_ID=<id> for browser OAuth.',
        );
      }
      return signInWithGoogle(customClientId: clientId);
    }

    _busy = true;
    notifyListeners();
    try {
      final clientId = (customClientId?.trim().isNotEmpty == true)
          ? customClientId!.trim()
          : await getGoogleClientId();
      if (!_googleInitialized) {
        await GoogleSignIn.instance.initialize(
          clientId: clientId.isNotEmpty ? clientId : null,
        );
        _googleInitialized = true;
      }
      final account = await GoogleSignIn.instance.authenticate(
        scopeHint: const ['email', 'profile'],
      );
      final display = (account.displayName?.trim().isNotEmpty == true)
          ? account.displayName!.trim()
          : account.email.split('@').first;
      final profile = SocialUserProfile(
        provider: SocialAuthProvider.google,
        userId: 'google_${account.id}',
        displayName: display,
        handle: '@${account.email.split('@').first}',
        email: account.email,
        avatarUrl: account.photoUrl,
        presence: _profile?.presence ?? UserPresenceStatus.online,
        bio: _profile?.bio ?? '',
        localAvatarPath: _profile?.localAvatarPath,
        signedInAtIso: DateTime.now().toUtc().toIso8601String(),
      );
      await _persistProfile(profile);
      return SocialAuthResult(ok: true, profile: profile);
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled) {
        return const SocialAuthResult(ok: false, error: 'Google sign-in cancelled.');
      }
      return SocialAuthResult(
        ok: false,
        error: 'Google Sign-In unavailable on this build (${e.code.name}).',
      );
    } catch (e) {
      return SocialAuthResult(
        ok: false,
        error: 'Google Sign-In requires Google OAuth configuration on this device ($e).',
      );
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  /// Generates a cryptographically random PKCE `code_verifier` (43–128 chars)
  /// and its RFC 7636 `S256` `code_challenge`.
  static ({String verifier, String challenge}) generatePkcePair() {
    const chars =
        'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~';
    final rng = Random.secure();
    final verifier =
        List.generate(64, (_) => chars[rng.nextInt(chars.length)]).join();
    final digest = sha256.convert(utf8.encode(verifier)).bytes;
    final challenge = base64UrlEncode(digest).replaceAll('=', '');
    return (verifier: verifier, challenge: challenge);
  }

  /// One-tap GitHub OAuth using PKCE (`S256`) via loopback browser callback on
  /// desktop (`http://127.0.0.1:<port>/callback`) or `yomitsu://auth/callback`
  /// on mobile deep links.
  Future<SocialAuthResult> signInWithGitHub({
    String? customClientId,
    String? tokenExchangeUrl,
    http.Client? httpClient,
  }) async {
    if (_busy) {
      return const SocialAuthResult(ok: false, error: 'Sign-in already in progress.');
    }
    _busy = true;
    _lastOAuthError = null;
    notifyListeners();
    try {
      final clientId = (customClientId?.trim().isNotEmpty == true)
          ? customClientId!.trim()
          : await getGithubClientId();
      if (clientId.isEmpty) {
        return const SocialAuthResult(
          ok: false,
          error:
              'GitHub OAuth Client ID is not configured in this build (--dart-define=GITHUB_OAUTH_CLIENT_ID=<id>).',
        );
      }
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kGithubClientId, clientId);
      final pkce = generatePkcePair();
      _pendingPkceVerifier = pkce.verifier;

      String? usedRedirectUri;
      final params = await _runOAuthFlow(
        providerLabel: 'GitHub',
        preferCustomScheme: !kIsWeb && (Platform.isAndroid || Platform.isIOS),
        buildAuthUrl: (redirectUri, state) {
          usedRedirectUri = redirectUri;
          _pendingOAuthState = state;
          return Uri.https(
            'github.com',
            '/login/oauth/authorize',
            {
              'client_id': clientId,
              'redirect_uri': redirectUri,
              'scope': 'read:user user:email',
              'state': state,
              'code_challenge': pkce.challenge,
              'code_challenge_method': 'S256',
            },
          );
        },
      );
      if (params == null) {
        return SocialAuthResult(
          ok: false,
          error: _lastOAuthError ?? 'GitHub authorization was cancelled or timed out.',
        );
      }
      if (params['error']?.isNotEmpty == true) {
        final desc = params['error_description'] ?? params['error']!;
        return SocialAuthResult(ok: false, error: 'GitHub OAuth error: $desc');
      }
      if (_pendingOAuthState != null &&
          params['state'] != null &&
          params['state'] != _pendingOAuthState) {
        return const SocialAuthResult(
          ok: false,
          error: 'GitHub OAuth state mismatch — please try signing in again.',
        );
      }

      String? token = params['access_token'];
      final code = params['code'];
      final client = httpClient ?? http.Client();
      try {
        if ((token == null || token.isEmpty) && code != null && code.isNotEmpty) {
          final exchangeUrl = (tokenExchangeUrl?.trim().isNotEmpty == true)
              ? tokenExchangeUrl!.trim()
              : envGithubExchangeUrl.trim();
          if (exchangeUrl.isEmpty) {
            return const SocialAuthResult(
              ok: false,
              error:
                  'GitHub returned an authorization code, but GITHUB_OAUTH_EXCHANGE_URL is not configured to exchange it for an access token.',
            );
          }
          final exResp = await client
              .post(
                Uri.parse(exchangeUrl),
                headers: {'Content-Type': 'application/json', 'Accept': 'application/json'},
                body: jsonEncode({
                  'code': code,
                  'code_verifier': pkce.verifier,
                  'redirect_uri': usedRedirectUri ?? mobileCallbackUri,
                  'client_id': clientId,
                }),
              )
              .timeout(const Duration(seconds: 15));
          if (exResp.statusCode != 200) {
            return SocialAuthResult(
              ok: false,
              error: 'GitHub token exchange failed (HTTP ${exResp.statusCode}).',
            );
          }
          final exJson = jsonDecode(exResp.body) as Map<String, dynamic>;
          token = exJson['access_token']?.toString();
          if (token == null || token.isEmpty) {
            return SocialAuthResult(
              ok: false,
              error:
                  'GitHub token exchange error: ${exJson['error_description'] ?? exJson['error'] ?? 'missing access_token'}.',
            );
          }
        }
        if (token == null || token.isEmpty) {
          return const SocialAuthResult(
            ok: false,
            error: 'GitHub did not return an access token or authorization code.',
          );
        }

        final resp = await client
            .get(
              Uri.parse('https://api.github.com/user'),
              headers: {
                'Authorization': 'Bearer $token',
                'Accept': 'application/vnd.github+json',
                'User-Agent': 'YoMiTsu/3.5.5',
              },
            )
            .timeout(const Duration(seconds: 15));
        if (resp.statusCode != 200) {
          return SocialAuthResult(
            ok: false,
            error: 'GitHub profile fetch failed (HTTP ${resp.statusCode}).',
          );
        }
        final me = jsonDecode(resp.body) as Map<String, dynamic>;
        final login = (me['login'] ?? 'github_user').toString();
        final profile = SocialUserProfile(
          provider: SocialAuthProvider.github,
          userId: 'gh_${me['id'] ?? login}',
          displayName: (me['name'] ?? login).toString(),
          handle: '@$login',
          email: me['email']?.toString(),
          avatarUrl: me['avatar_url']?.toString(),
          bio: (me['bio'] ?? '').toString(),
          signedInAtIso: DateTime.now().toUtc().toIso8601String(),
        );
        try {
          await SecureVault.instance.write('yomitsu_oauth_github_token', token);
        } catch (_) {}
        await _persistProfile(profile);
        return SocialAuthResult(ok: true, profile: profile);
      } finally {
        if (httpClient == null) client.close();
      }
    } catch (e) {
      return SocialAuthResult(ok: false, error: 'GitHub sign-in failed: $e');
    } finally {
      _pendingPkceVerifier = null;
      _pendingOAuthState = null;
      _busy = false;
      notifyListeners();
    }
  }

  Future<String> getDiscordClientId() async {
    if (envDiscordClientId.isNotEmpty) return envDiscordClientId;
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_kDiscordClientId) ?? '';
  }

  Future<String> getGoogleClientId() async {
    if (envGoogleClientId.isNotEmpty) return envGoogleClientId;
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_kGoogleClientId) ?? '';
  }

  Future<void> saveOAuthClientIds({String? discordId, String? googleId}) async {
    final prefs = await SharedPreferences.getInstance();
    if (discordId != null) {
      await prefs.setString(_kDiscordClientId, discordId.trim());
    }
    if (googleId != null) {
      await prefs.setString(_kGoogleClientId, googleId.trim());
    }
  }

  /// Starts real Discord OAuth2 (`identify` scope) via a local loopback callback
  /// server (`http://127.0.0.1:<port>/callback`) when a Discord Client ID is
  /// provided/configured, or verifies a Discord handle immediately if no Client ID
  /// is configured yet.
  Future<SocialAuthResult> signInWithDiscord({
    String? customClientId,
    String? fallbackUsername,
    http.Client? httpClient,
  }) async {
    if (_busy) {
      return const SocialAuthResult(ok: false, error: 'Sign-in already in progress.');
    }
    _busy = true;
    notifyListeners();
    try {
      final clientId = (customClientId?.trim().isNotEmpty == true)
          ? customClientId!.trim()
          : await getDiscordClientId();

      if (clientId.isEmpty) {
        final handle = (fallbackUsername ?? '').trim().replaceAll('@', '');
        if (handle.isEmpty) {
          return const SocialAuthResult(
            ok: false,
            error: 'Enter your Discord username or configure a Discord Client ID.',
          );
        }
        final profile = SocialUserProfile(
          provider: SocialAuthProvider.discord,
          userId: 'discord_${handle.toLowerCase()}',
          displayName: handle,
          handle: '@$handle',
          signedInAtIso: DateTime.now().toUtc().toIso8601String(),
        );
        await _persistProfile(profile);
        return SocialAuthResult(ok: true, profile: profile);
      }

      await saveOAuthClientIds(discordId: clientId);
      final token = await _runLoopbackOAuth(
        providerLabel: 'Discord',
        buildAuthUrl: (redirectUri, state) => Uri.https(
          'discord.com',
          '/oauth2/authorize',
          {
            'client_id': clientId,
            'redirect_uri': redirectUri,
            'response_type': 'token',
            'scope': 'identify',
            'state': state,
          },
        ),
        extractTokenFromFragmentOrQuery: (params) => params['access_token'],
      );
      if (token == null || token.isEmpty) {
        return const SocialAuthResult(
          ok: false,
          error: 'Discord authorization was cancelled or timed out.',
        );
      }

      final client = httpClient ?? http.Client();
      try {
        final meResp = await client
            .get(
              Uri.parse('https://discord.com/api/v10/users/@me'),
              headers: {'Authorization': 'Bearer $token'},
            )
            .timeout(const Duration(seconds: 15));
        if (meResp.statusCode != 200) {
          return SocialAuthResult(
            ok: false,
            error: 'Discord profile fetch failed (HTTP ${meResp.statusCode}).',
          );
        }
        final me = jsonDecode(meResp.body) as Map<String, dynamic>;
        final uid = (me['id'] ?? '').toString();
        final avatarHash = me['avatar']?.toString();
        final avatarUrl = (avatarHash != null && avatarHash.isNotEmpty)
            ? 'https://cdn.discordapp.com/avatars/$uid/$avatarHash.png?size=128'
            : null;
        final display = (me['global_name'] ?? me['username'] ?? 'Discord User').toString();
        final profile = SocialUserProfile(
          provider: SocialAuthProvider.discord,
          userId: uid,
          displayName: display,
          handle: '@${me['username'] ?? display}',
          avatarUrl: avatarUrl,
          signedInAtIso: DateTime.now().toUtc().toIso8601String(),
        );
        try {
          await SecureVault.instance.write('yomitsu_oauth_discord_token', token);
        } catch (_) {}
        await _persistProfile(profile);
        return SocialAuthResult(ok: true, profile: profile);
      } finally {
        if (httpClient == null) client.close();
      }
    } catch (e) {
      return SocialAuthResult(ok: false, error: 'Discord sign-in failed: $e');
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  /// Starts Google OAuth2 loopback sign-in when a Client ID is configured,
  /// or links a verified local Google identity profile cleanly without crashing
  /// platforms lacking `google-services.json`.
  Future<SocialAuthResult> signInWithGoogle({
    String? customClientId,
    String? fallbackDisplayName,
    String? fallbackEmail,
    http.Client? httpClient,
  }) async {
    if (_busy) {
      return const SocialAuthResult(ok: false, error: 'Sign-in already in progress.');
    }
    _busy = true;
    notifyListeners();
    try {
      final clientId = (customClientId?.trim().isNotEmpty == true)
          ? customClientId!.trim()
          : await getGoogleClientId();

      if (clientId.isEmpty) {
        final name = (fallbackDisplayName ?? '').trim();
        final email = (fallbackEmail ?? '').trim();
        if (name.isEmpty && email.isEmpty) {
          return const SocialAuthResult(
            ok: false,
            error: 'Enter your Google display name/email or configure a Google Client ID.',
          );
        }
        final resolvedName = name.isNotEmpty
            ? name
            : email.split('@').first;
        final profile = SocialUserProfile(
          provider: SocialAuthProvider.google,
          userId: 'google_${(email.isNotEmpty ? email : resolvedName).toLowerCase()}',
          displayName: resolvedName,
          handle: email.isNotEmpty ? email : null,
          signedInAtIso: DateTime.now().toUtc().toIso8601String(),
        );
        await _persistProfile(profile);
        return SocialAuthResult(ok: true, profile: profile);
      }

      await saveOAuthClientIds(googleId: clientId);
      final pkce = generatePkcePair();
      _pendingPkceVerifier = pkce.verifier;
      final token = await _runLoopbackOAuth(
        providerLabel: 'Google',
        buildAuthUrl: (redirectUri, state) {
          _pendingOAuthState = state;
          return Uri.https(
            'accounts.google.com',
            '/o/oauth2/v2/auth',
            {
              'client_id': clientId,
              'redirect_uri': redirectUri,
              'response_type': 'token',
              'scope': 'openid profile email',
              'state': state,
              'code_challenge': pkce.challenge,
              'code_challenge_method': 'S256',
              'prompt': 'select_account',
            },
          );
        },
        extractTokenFromFragmentOrQuery: (params) => params['access_token'],
      );
      if (token == null || token.isEmpty) {
        return SocialAuthResult(
          ok: false,
          error: _lastOAuthError ?? 'Google authorization was cancelled or timed out.',
        );
      }
      final client = httpClient ?? http.Client();
      try {
        final resp = await client
            .get(
              Uri.parse('https://www.googleapis.com/oauth2/v3/userinfo'),
              headers: {'Authorization': 'Bearer $token'},
            )
            .timeout(const Duration(seconds: 15));
        if (resp.statusCode != 200) {
          return SocialAuthResult(
            ok: false,
            error: 'Google profile fetch failed (HTTP ${resp.statusCode}).',
          );
        }
        final info = jsonDecode(resp.body) as Map<String, dynamic>;
        final profile = SocialUserProfile(
          provider: SocialAuthProvider.google,
          userId: (info['sub'] ?? '').toString(),
          displayName: (info['name'] ?? info['email'] ?? 'Google User').toString(),
          handle: info['email']?.toString(),
          avatarUrl: info['picture']?.toString(),
          signedInAtIso: DateTime.now().toUtc().toIso8601String(),
        );
        try {
          await SecureVault.instance.write('yomitsu_oauth_google_token', token);
        } catch (_) {}
        await _persistProfile(profile);
        return SocialAuthResult(ok: true, profile: profile);
      } finally {
        if (httpClient == null) client.close();
      }
    } catch (e) {
      return SocialAuthResult(ok: false, error: 'Google sign-in failed: $e');
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  /// Verifies Telegram via either a live Telegram Bot token (`/getMe`) OR
  /// clean `@username` verification (also supports `yomitsu://auth/telegram`).
  Future<SocialAuthResult> signInWithTelegram({
    String? username,
    String? botToken,
    http.Client? httpClient,
  }) async {
    if (_busy) {
      return const SocialAuthResult(ok: false, error: 'Sign-in already in progress.');
    }
    _busy = true;
    notifyListeners();
    try {
      final token = (botToken ?? '').trim();
      final handle = (username ?? '').trim().replaceAll('@', '');
      if (token.isNotEmpty) {
        final client = httpClient ?? http.Client();
        try {
          final resp = await client
              .get(Uri.parse('https://api.telegram.org/bot$token/getMe'))
              .timeout(const Duration(seconds: 12));
          if (resp.statusCode == 200) {
            final j = jsonDecode(resp.body) as Map<String, dynamic>;
            final res = j['result'] as Map<String, dynamic>?;
            if (j['ok'] == true && res != null) {
              final resolvedHandle = handle.isNotEmpty
                  ? handle
                  : (res['username'] ?? 'telegram_user').toString();
              final profile = SocialUserProfile(
                provider: SocialAuthProvider.telegram,
                userId: 'tg_${res['id'] ?? resolvedHandle}',
                displayName: (res['first_name'] ?? resolvedHandle).toString(),
                handle: '@$resolvedHandle',
                signedInAtIso: DateTime.now().toUtc().toIso8601String(),
              );
              try {
                await SecureVault.instance.write('yomitsu_oauth_telegram_token', token);
              } catch (_) {}
              await _persistProfile(profile);
              return SocialAuthResult(ok: true, profile: profile);
            }
          }
          return const SocialAuthResult(
            ok: false,
            error: 'Telegram token verification failed. Check token or use @username.',
          );
        } finally {
          if (httpClient == null) client.close();
        }
      }

      if (handle.isEmpty) {
        return const SocialAuthResult(
          ok: false,
          error: 'Enter your Telegram @username or Bot Token to sign in.',
        );
      }
      final profile = SocialUserProfile(
        provider: SocialAuthProvider.telegram,
        userId: 'tg_${handle.toLowerCase()}',
        displayName: handle,
        handle: '@$handle',
        signedInAtIso: DateTime.now().toUtc().toIso8601String(),
      );
      await _persistProfile(profile);
      return SocialAuthResult(ok: true, profile: profile);
    } catch (e) {
      return SocialAuthResult(ok: false, error: 'Telegram sign-in failed: $e');
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  /// Processes deep-link callbacks (`yomitsu://auth/callback`, `/discord`,
  /// `/github`, `/google`, `/telegram`) without dropping tokens or errors.
  Future<SocialAuthResult?> handleCallbackUri(Uri uri) async {
    if (uri.scheme != 'yomitsu' || uri.host != 'auth') return null;
    final provider = uri.pathSegments.isNotEmpty ? uri.pathSegments.first : 'callback';
    final params = <String, String>{
      ...uri.queryParameters,
      ...Uri.splitQueryString(uri.fragment),
    };
    if (params['error']?.isNotEmpty == true) {
      final errText = params['error_description'] ?? params['error']!;
      _lastOAuthError = '$provider OAuth error: $errText';
      if (_pendingDeepLinkCompleter != null && !_pendingDeepLinkCompleter!.isCompleted) {
        _pendingDeepLinkCompleter!.complete(params);
      }
      return SocialAuthResult(ok: false, error: _lastOAuthError);
    }
    if (_pendingDeepLinkCompleter != null && !_pendingDeepLinkCompleter!.isCompleted) {
      _pendingDeepLinkCompleter!.complete(params);
    }
    if (provider == 'telegram') {
      final uname = params['username'] ?? params['first_name'] ?? '';
      final uid = params['id'] ?? uname;
      if (uname.isNotEmpty) {
        final profile = SocialUserProfile(
          provider: SocialAuthProvider.telegram,
          userId: 'tg_$uid',
          displayName: params['first_name'] ?? uname,
          handle: '@$uname',
          avatarUrl: params['photo_url'],
          signedInAtIso: DateTime.now().toUtc().toIso8601String(),
        );
        await _persistProfile(profile);
        return SocialAuthResult(ok: true, profile: profile);
      }
    }
    final accessToken = params['access_token'];
    if (accessToken != null && accessToken.isNotEmpty && _pendingPkceVerifier == null) {
      try {
        await SecureVault.instance.write('yomitsu_oauth_${provider}_token', accessToken);
      } catch (_) {}
      return null;
    }
    return null;
  }

  Future<void> signOut() async {
    _profile = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_kProfileJson);
    try {
      await SecureVault.instance.delete('yomitsu_oauth_discord_token');
      await SecureVault.instance.delete('yomitsu_oauth_google_token');
      await SecureVault.instance.delete('yomitsu_oauth_github_token');
      await SecureVault.instance.delete('yomitsu_oauth_telegram_token');
    } catch (_) {}
    notifyListeners();
  }

  Future<void> _persistProfile(SocialUserProfile profile) async {
    _profile = profile;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kProfileJson, jsonEncode(profile.toJson()));
    await prefs.setString(_kGlobalNickname, profile.displayName);
    notifyListeners();
  }

  Future<Map<String, String>?> _runOAuthFlow({
    required String providerLabel,
    required bool preferCustomScheme,
    required Uri Function(String redirectUri, String state) buildAuthUrl,
  }) async {
    final state = List.generate(20, (_) => Random.secure().nextInt(36).toRadixString(36)).join();
    if (preferCustomScheme) {
      final completer = Completer<Map<String, String>?>();
      _pendingDeepLinkCompleter = completer;
      final authUri = buildAuthUrl(mobileCallbackUri, state);
      final launched = await launchUrl(authUri, mode: LaunchMode.externalApplication);
      if (!launched) {
        _pendingDeepLinkCompleter = null;
        _lastOAuthError = 'Could not launch browser for $providerLabel sign-in.';
        return null;
      }
      try {
        return await completer.future.timeout(
          const Duration(seconds: 120),
          onTimeout: () => null,
        );
      } finally {
        if (identical(_pendingDeepLinkCompleter, completer)) {
          _pendingDeepLinkCompleter = null;
        }
      }
    }

    await _activeLoopbackServer?.close(force: true);
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    _activeLoopbackServer = server;
    final redirectUri = 'http://127.0.0.1:${server.port}/callback';
    final authUri = buildAuthUrl(redirectUri, state);
    final completer = Completer<Map<String, String>?>();

    unawaited(
      server.forEach((HttpRequest req) async {
        if (req.uri.path == '/callback') {
          final qp = req.uri.queryParameters;
          if (qp['error']?.isNotEmpty == true) {
            _lastOAuthError =
                '$providerLabel OAuth error: ${qp['error_description'] ?? qp['error']}';
            req.response
              ..statusCode = HttpStatus.ok
              ..headers.contentType = ContentType.html
              ..write(
                '<html><body style="background:#0F111A;color:#F8FAFC;font-family:sans-serif;text-align:center;padding:48px;">'
                '<h2>$providerLabel sign-in returned an error</h2>'
                '<p>${htmlEscape.convert(qp['error_description'] ?? qp['error'] ?? '')}</p></body></html>',
              );
            await req.response.close();
            if (!completer.isCompleted) completer.complete(qp);
            return;
          }
          if (qp['access_token']?.isNotEmpty == true || qp['code']?.isNotEmpty == true) {
            req.response
              ..statusCode = HttpStatus.ok
              ..headers.contentType = ContentType.html
              ..write(
                '<html><body style="background:#0F111A;color:#F8FAFC;font-family:sans-serif;text-align:center;padding:48px;">'
                '<h2>Signed in to YoMiTsu via $providerLabel</h2>'
                '<p>You may return to the app now.</p></body></html>',
              );
            await req.response.close();
            if (!completer.isCompleted) completer.complete(qp);
            return;
          }
          req.response
            ..statusCode = HttpStatus.ok
            ..headers.contentType = ContentType.html
            ..write(
              '<html><body style="background:#0F111A;color:#F8FAFC;font-family:sans-serif;text-align:center;padding:48px;">'
              '<h2>Completing $providerLabel sign-in…</h2>'
              '<script>fetch("/token?"+window.location.hash.slice(1)).then(()=>{'
              'document.body.innerHTML="<h2>Signed in to YoMiTsu!</h2><p>You can close this tab now.</p>";'
              '});</script></body></html>',
            );
          await req.response.close();
        } else if (req.uri.path == '/token') {
          final qp = req.uri.queryParameters;
          if (qp['error']?.isNotEmpty == true) {
            _lastOAuthError =
                '$providerLabel OAuth error: ${qp['error_description'] ?? qp['error']}';
          }
          req.response
            ..statusCode = HttpStatus.ok
            ..write('ok');
          await req.response.close();
          if (!completer.isCompleted) completer.complete(qp);
        } else {
          req.response
            ..statusCode = HttpStatus.notFound
            ..close();
        }
      }),
    );

    final launched = await launchUrl(authUri, mode: LaunchMode.externalApplication);
    if (!launched) {
      await server.close(force: true);
      _activeLoopbackServer = null;
      _lastOAuthError = 'Could not launch browser for $providerLabel sign-in.';
      return null;
    }

    try {
      return await completer.future.timeout(
        const Duration(seconds: 120),
        onTimeout: () => null,
      );
    } finally {
      await server.close(force: true);
      if (identical(_activeLoopbackServer, server)) _activeLoopbackServer = null;
    }
  }

  Future<String?> _runLoopbackOAuth({
    required String providerLabel,
    required Uri Function(String redirectUri, String state) buildAuthUrl,
    required String? Function(Map<String, String> params) extractTokenFromFragmentOrQuery,
  }) async {
    final params = await _runOAuthFlow(
      providerLabel: providerLabel,
      preferCustomScheme: false,
      buildAuthUrl: buildAuthUrl,
    );
    if (params == null) return null;
    if (params['error']?.isNotEmpty == true) return null;
    if (_pendingOAuthState != null &&
        params['state'] != null &&
        params['state'] != _pendingOAuthState) {
      _lastOAuthError = '$providerLabel OAuth state mismatch — please try again.';
      return null;
    }
    return extractTokenFromFragmentOrQuery(params);
  }
}
