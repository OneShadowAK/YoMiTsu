import 'dart:io';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../ui/core/yomitsu_toast.dart';
import 'social_auth_service.dart';

/// Builds a circular avatar widget that prioritizes a locally uploaded gallery
/// photo, then a remote OAuth photo URL, then a monogram badge.
Widget buildProfileAvatar({
  required SocialUserProfile? profile,
  required String fallbackName,
  double radius = 20,
}) {
  final localPath = profile?.localAvatarPath;
  ImageProvider? imageProvider;
  if (localPath != null && localPath.isNotEmpty && File(localPath).existsSync()) {
    imageProvider = FileImage(File(localPath));
  } else if (profile?.avatarUrl != null && profile!.avatarUrl!.startsWith('http')) {
    imageProvider = NetworkImage(profile.avatarUrl!);
  }
  final bg = profile != null ? Color(profile.provider.argb) : const Color(0xFF5865F2);
  final initial = (profile?.displayName ?? fallbackName).trim().isNotEmpty
      ? (profile?.displayName ?? fallbackName).trim().characters.first.toUpperCase()
      : 'Y';
  return CircleAvatar(
    radius: radius,
    backgroundColor: bg,
    backgroundImage: imageProvider,
    child: imageProvider == null
        ? Text(
            initial,
            style: TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w900,
              fontSize: radius * 0.78,
            ),
          )
        : null,
  );
}

/// Full Discord-style Profile & Account Card modal replacing manual token /
/// username login forms. Offers:
/// - One-tap native **Google Sign-In** (`google_sign_in`)
/// - One-tap **GitHub OAuth** & **Discord OAuth**
/// - Editable custom avatar (device gallery via `image_picker`), display name,
///   `@handle`, presence status (`Online`, `Idle`, `Do Not Disturb`, `Invisible`),
///   and About Me / Bio persisted locally
/// - Optional **Fluxer Server URL** bridge (`YoMitsuApp/yomitsu-discussion`).
class DiscordProfileCardSheet extends StatefulWidget {
  const DiscordProfileCardSheet({
    super.key,
    required this.initialDisplayName,
    this.onSaved,
  });

  final String initialDisplayName;
  final VoidCallback? onSaved;

  static Future<void> show(
    BuildContext context, {
    required String initialDisplayName,
    VoidCallback? onSaved,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: const Color(0xFF111218),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => DiscordProfileCardSheet(
        initialDisplayName: initialDisplayName,
        onSaved: onSaved,
      ),
    );
  }

  @override
  State<DiscordProfileCardSheet> createState() => _DiscordProfileCardSheetState();
}

class _DiscordProfileCardSheetState extends State<DiscordProfileCardSheet> {
  final _nameCtrl = TextEditingController();
  final _handleCtrl = TextEditingController();
  final _bioCtrl = TextEditingController();
  final _fluxerCtrl = TextEditingController();
  UserPresenceStatus _presence = UserPresenceStatus.online;
  String? _localAvatarPath;
  bool _pickingAvatar = false;

  @override
  void initState() {
    super.initState();
    final auth = SocialAuthService.instance;
    final p = auth.profile;
    _nameCtrl.text = p?.displayName ?? widget.initialDisplayName;
    _handleCtrl.text = p?.handle ?? '';
    _bioCtrl.text = p?.bio ?? '';
    _presence = p?.presence ?? UserPresenceStatus.online;
    _localAvatarPath = p?.localAvatarPath;
    _fluxerCtrl.text = auth.fluxerServerUrl;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _handleCtrl.dispose();
    _bioCtrl.dispose();
    _fluxerCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickAvatarFromGallery() async {
    if (_pickingAvatar) return;
    setState(() => _pickingAvatar = true);
    try {
      final picker = ImagePicker();
      final picked = await picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 512,
        maxHeight: 512,
        imageQuality: 85,
      );
      if (picked == null) return;
      final dir = await getApplicationSupportDirectory();
      final ext = p.extension(picked.path).isNotEmpty ? p.extension(picked.path) : '.jpg';
      final saved = File(p.join(dir.path, 'yomitsu_profile_avatar$ext'));
      await File(picked.path).copy(saved.path);
      if (!mounted) return;
      setState(() => _localAvatarPath = saved.path);
      await SocialAuthService.instance.updateLocalProfile(localAvatarPath: saved.path);
      widget.onSaved?.call();
      if (mounted) {
        YoMiTsuToast.show(context, 'Avatar updated', kind: YoMiTsuToastKind.success);
      }
    } catch (e) {
      if (mounted) {
        YoMiTsuToast.show(context, 'Could not pick avatar: $e', kind: YoMiTsuToastKind.error);
      }
    } finally {
      if (mounted) setState(() => _pickingAvatar = false);
    }
  }

  Future<void> _saveCard() async {
    final auth = SocialAuthService.instance;
    final updated = await auth.updateLocalProfile(
      displayName: _nameCtrl.text,
      handle: _handleCtrl.text,
      bio: _bioCtrl.text.trim(),
      presence: _presence,
      localAvatarPath: _localAvatarPath,
    );
    await auth.setFluxerServerUrl(_fluxerCtrl.text);
    widget.onSaved?.call();
    if (!mounted) return;
    YoMiTsuToast.show(
      context,
      'Profile saved',
      subtitle: '${updated.displayName} • ${updated.presence.label}',
      kind: YoMiTsuToastKind.success,
    );
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final auth = SocialAuthService.instance;
    return ListenableBuilder(
      listenable: auth,
      builder: (_, _) {
        final profile = auth.profile;
        return SafeArea(
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              16,
              0,
              16,
              18 + MediaQuery.of(context).viewInsets.bottom,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Discord-style profile header card with banner + editable avatar + presence dot
                  Container(
                    key: const Key('discord_profile_card'),
                    decoration: BoxDecoration(
                      color: const Color(0xFF1A1B22),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: Colors.white12),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          height: 64,
                          decoration: const BoxDecoration(
                            gradient: LinearGradient(
                              colors: [Color(0xFF5865F2), Color(0xFF0EA5E9)],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Transform.translate(
                                offset: const Offset(0, -26),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    InkWell(
                                      key: const Key('profile_pick_avatar_btn'),
                                      onTap: _pickAvatarFromGallery,
                                      borderRadius: BorderRadius.circular(99),
                                      child: Stack(
                                        children: [
                                          Container(
                                            padding: const EdgeInsets.all(4),
                                            decoration: const BoxDecoration(
                                              color: Color(0xFF1A1B22),
                                              shape: BoxShape.circle,
                                            ),
                                            child: buildProfileAvatar(
                                              profile: profile?.copyWith(
                                                    localAvatarPath: _localAvatarPath,
                                                  ) ??
                                                  SocialUserProfile(
                                                    provider: SocialAuthProvider.google,
                                                    userId: 'preview',
                                                    displayName: _nameCtrl.text,
                                                    localAvatarPath: _localAvatarPath,
                                                    signedInAtIso: '',
                                                  ),
                                              fallbackName: widget.initialDisplayName,
                                              radius: 30,
                                            ),
                                          ),
                                          Positioned(
                                            right: 2,
                                            bottom: 2,
                                            child: Container(
                                              width: 18,
                                              height: 18,
                                              decoration: BoxDecoration(
                                                color: Color(_presence.argb),
                                                shape: BoxShape.circle,
                                                border: Border.all(
                                                  color: const Color(0xFF1A1B22),
                                                  width: 3,
                                                ),
                                              ),
                                            ),
                                          ),
                                          Positioned(
                                            left: 0,
                                            bottom: 0,
                                            child: Container(
                                              padding: const EdgeInsets.all(4),
                                              decoration: const BoxDecoration(
                                                color: Color(0xFF2B2D38),
                                                shape: BoxShape.circle,
                                              ),
                                              child: const Icon(
                                                Icons.camera_alt_rounded,
                                                size: 12,
                                                color: Colors.white,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Padding(
                                        padding: const EdgeInsets.only(bottom: 4),
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              _nameCtrl.text.trim().isNotEmpty
                                                  ? _nameCtrl.text.trim()
                                                  : 'Explorer',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                color: Colors.white,
                                                fontSize: 17,
                                                fontWeight: FontWeight.w900,
                                              ),
                                            ),
                                            Text(
                                              profile != null
                                                  ? '${profile.provider.label}${profile.email != null ? ' • ${profile.email}' : (profile.handle ?? '')}'
                                                  : 'Not linked yet • Tap sign-in below',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                color: Colors.white60,
                                                fontSize: 11.5,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                    if (profile != null)
                                      TextButton(
                                        onPressed: () async {
                                          await auth.signOut();
                                          widget.onSaved?.call();
                                        },
                                        child: const Text('Sign out'),
                                      ),
                                  ],
                                ),
                              ),
                              // One-tap OAuth buttons (zero manual token/username forms!)
                              const Text(
                                'One-Tap Sign In',
                                style: TextStyle(
                                  color: Colors.white70,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  FilledButton.icon(
                                    key: const Key('oauth_google_one_tap_btn'),
                                    style: FilledButton.styleFrom(
                                      backgroundColor: const Color(0xFF4285F4),
                                      foregroundColor: Colors.white,
                                    ),
                                    onPressed: auth.isBusy
                                        ? null
                                        : () async {
                                            final res = await auth.signInWithGoogleNative();
                                            if (!context.mounted) return;
                                            if (res.ok && res.profile != null) {
                                              setState(() {
                                                _nameCtrl.text = res.profile!.displayName;
                                                _handleCtrl.text = res.profile!.handle ?? '';
                                              });
                                              widget.onSaved?.call();
                                              YoMiTsuToast.show(
                                                context,
                                                'Signed in with Google',
                                                subtitle: res.profile!.email ?? res.profile!.displayName,
                                                kind: YoMiTsuToastKind.success,
                                              );
                                            } else {
                                              YoMiTsuToast.show(
                                                context,
                                                res.error ?? 'Google Sign-In unavailable',
                                                kind: YoMiTsuToastKind.warning,
                                              );
                                            }
                                          },
                                    icon: const Icon(Icons.g_mobiledata_rounded, size: 22),
                                    label: const Text('Continue with Google'),
                                  ),
                                  FilledButton.tonalIcon(
                                    key: const Key('oauth_github_one_tap_btn'),
                                    onPressed: auth.isBusy
                                        ? null
                                        : () async {
                                            final res = await auth.signInWithGitHub();
                                            if (!context.mounted) return;
                                            if (res.ok && res.profile != null) {
                                              setState(() {
                                                _nameCtrl.text = res.profile!.displayName;
                                                _handleCtrl.text = res.profile!.handle ?? '';
                                                _bioCtrl.text = res.profile!.bio;
                                              });
                                              widget.onSaved?.call();
                                              YoMiTsuToast.show(
                                                context,
                                                'Signed in with GitHub',
                                                subtitle: res.profile!.handle,
                                                kind: YoMiTsuToastKind.success,
                                              );
                                            } else {
                                              YoMiTsuToast.show(
                                                context,
                                                res.error ?? 'GitHub OAuth unavailable',
                                                kind: YoMiTsuToastKind.warning,
                                              );
                                            }
                                          },
                                    icon: const Icon(Icons.code_rounded, size: 17),
                                    label: const Text('GitHub'),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 14),
                              const Text(
                                'Presence Status',
                                style: TextStyle(
                                  color: Colors.white70,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: UserPresenceStatus.values.map((st) {
                                  final selected = _presence == st;
                                  return ChoiceChip(
                                    key: Key('presence_chip_${st.name}'),
                                    avatar: Icon(
                                      Icons.circle,
                                      size: 10,
                                      color: Color(st.argb),
                                    ),
                                    label: Text(st.label, style: const TextStyle(fontSize: 11.5)),
                                    selected: selected,
                                    onSelected: (_) => setState(() => _presence = st),
                                  );
                                }).toList(),
                              ),
                              const SizedBox(height: 12),
                              TextField(
                                key: const Key('profile_display_name_field'),
                                controller: _nameCtrl,
                                onChanged: (_) => setState(() {}),
                                decoration: const InputDecoration(
                                  isDense: true,
                                  labelText: 'Display Name',
                                  prefixIcon: Icon(Icons.badge_outlined, size: 18),
                                ),
                              ),
                              const SizedBox(height: 10),
                              TextField(
                                key: const Key('profile_handle_field'),
                                controller: _handleCtrl,
                                decoration: const InputDecoration(
                                  isDense: true,
                                  labelText: 'Username Handle',
                                  hintText: '@reader',
                                  prefixIcon: Icon(Icons.alternate_email_rounded, size: 18),
                                ),
                              ),
                              const SizedBox(height: 10),
                              TextField(
                                key: const Key('profile_bio_field'),
                                controller: _bioCtrl,
                                maxLines: 2,
                                maxLength: 190,
                                decoration: const InputDecoration(
                                  isDense: true,
                                  labelText: 'About Me / Bio',
                                  hintText: 'Reading novels, comics & donghua...',
                                ),
                              ),
                              const SizedBox(height: 6),
                              TextField(
                                key: const Key('fluxer_server_url_field'),
                                controller: _fluxerCtrl,
                                decoration: const InputDecoration(
                                  isDense: true,
                                  labelText: 'Optional Self-Hosted Fluxer Server URL',
                                  hintText: 'https://discussion.yomitsu.app',
                                  prefixIcon: Icon(Icons.dns_outlined, size: 18),
                                ),
                              ),
                              const SizedBox(height: 12),
                              SizedBox(
                                width: double.infinity,
                                child: FilledButton.icon(
                                  key: const Key('profile_save_btn'),
                                  onPressed: _saveCard,
                                  icon: const Icon(Icons.check_rounded, size: 18),
                                  label: const Text('Save Profile'),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
