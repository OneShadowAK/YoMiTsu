import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import '../../core/config/github_config.dart';
import '../../core/storage/secure_vault.dart';

/// Tracks unlocked state of the hidden 7-tap Creator CMS.
/// Zero UI footprint exists anywhere in the default app until unlocked.
class CreatorCmsState extends ChangeNotifier {
  CreatorCmsState._();
  static final CreatorCmsState instance = CreatorCmsState._();

  bool _unlocked = false;
  bool get isUnlocked => _unlocked;

  Future<void> refreshUnlockState() async {
    final pat = await SecureVault.instance.read(SecureVault.keyAdminPat);
    _unlocked = pat != null && pat.trim().isNotEmpty;
    notifyListeners();
  }

  Future<void> unlockWithPat(String pat) async {
    await SecureVault.instance.write(SecureVault.keyAdminPat, pat.trim());
    _unlocked = true;
    notifyListeners();
  }

  Future<void> lockAndClear() async {
    await SecureVault.instance.delete(SecureVault.keyAdminPat);
    _unlocked = false;
    notifyListeners();
  }
}

/// Hidden dialog opened ONLY by tapping the YoMiTsu version/logo 7 times on About.
class CreatorKeyVaultDialog extends StatefulWidget {
  const CreatorKeyVaultDialog({super.key});

  @override
  State<CreatorKeyVaultDialog> createState() => _CreatorKeyVaultDialogState();
}

class _CreatorKeyVaultDialogState extends State<CreatorKeyVaultDialog> {
  final _patCtrl = TextEditingController();
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _patCtrl.dispose();
    super.dispose();
  }

  Future<void> _unlock() async {
    final token = _patCtrl.text.trim();
    if (token.length < 12) {
      setState(() => _error = 'Enter a valid Admin Token / GitHub PAT.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    await CreatorCmsState.instance.unlockWithPat(token);
    if (mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      key: const Key('creator_key_vault_dialog'),
      title: const Text('Creator Key Vault'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            'Enter your scoped GitHub PAT for yomitsu-originals. It is stored strictly inside the encrypted local vault.',
            style: TextStyle(fontSize: 12),
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('creator_pat_input'),
            controller: _patCtrl,
            obscureText: true,
            decoration: const InputDecoration(
              labelText: 'Admin Token / GitHub PAT',
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(_error!, style: const TextStyle(color: Colors.redAccent, fontSize: 12)),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const Key('creator_unlock_button'),
          onPressed: _saving ? null : _unlock,
          child: const Text('Unlock CMS'),
        ),
      ],
    );
  }
}

/// Multi-media Admin Creator CMS publishing directly to `yomitsu-originals`
/// via the GitHub Contents API.
class CreatorCmsDashboard extends StatefulWidget {
  const CreatorCmsDashboard({super.key});

  @override
  State<CreatorCmsDashboard> createState() => _CreatorCmsDashboardState();
}

class _CreatorCmsDashboardState extends State<CreatorCmsDashboard> {
  String _mediaType = 'novel';
  final _seriesIdCtrl = TextEditingController();
  final _titleCtrl = TextEditingController();
  final _chapterCtrl = TextEditingController(text: '1');
  final _chapterTitleCtrl = TextEditingController();
  final _bodyCtrl = TextEditingController();
  bool _publishing = false;
  String? _statusMsg;

  @override
  void dispose() {
    _seriesIdCtrl.dispose();
    _titleCtrl.dispose();
    _chapterCtrl.dispose();
    _chapterTitleCtrl.dispose();
    _bodyCtrl.dispose();
    super.dispose();
  }

  Future<void> _publish() async {
    final pat = await SecureVault.instance.read(SecureVault.keyAdminPat);
    if (pat == null || pat.isEmpty) {
      setState(() => _statusMsg = 'Creator Vault is locked.');
      return;
    }
    final seriesId = _seriesIdCtrl.text.trim().replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '-');
    final chNum = _chapterCtrl.text.trim();
    if (seriesId.isEmpty || _chapterTitleCtrl.text.trim().isEmpty) {
      setState(() => _statusMsg = 'Series ID and chapter/episode title are required.');
      return;
    }
    setState(() {
      _publishing = true;
      _statusMsg = null;
    });
    try {
      final path = 'series/$seriesId/chapters/$chNum.json';
      final payload = jsonEncode({
        'series_id': seriesId,
        'series_title': _titleCtrl.text.trim(),
        'media_type': _mediaType,
        'number': int.tryParse(chNum) ?? 1,
        'title': _chapterTitleCtrl.text.trim(),
        'published_at': DateTime.now().toUtc().toIso8601String(),
        'content': _bodyCtrl.text,
      });
      final uri = Uri.parse('${GitHubConfig.originalsApiBaseUrl}/$path');
      final resp = await http.put(
        uri,
        headers: {
          'Authorization': 'Bearer $pat',
          'Accept': 'application/vnd.github+json',
          'User-Agent': 'YoMiTsu-CreatorCMS/3.0',
          'Content-Type': 'application/json',
        },
        body: jsonEncode({
          'message': 'publish($seriesId): $_mediaType #$chNum',
          'content': base64Encode(utf8.encode(payload)),
        }),
      );
      setState(() {
        _statusMsg = resp.statusCode == 200 || resp.statusCode == 201
            ? 'Published to ${GitHubConfig.owner}/${GitHubConfig.originalsRepo}/$path'
            : 'GitHub API returned HTTP ${resp.statusCode}';
      });
    } catch (e) {
      setState(() => _statusMsg = 'Publish failed: $e');
    } finally {
      if (mounted) setState(() => _publishing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Creator CMS'),
        actions: [
          IconButton(
            tooltip: 'Lock & Clear Vault Token',
            icon: const Icon(Icons.lock_rounded),
            onPressed: () async {
              await CreatorCmsState.instance.lockAndClear();
              if (context.mounted) Navigator.pop(context);
            },
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          DropdownButtonFormField<String>(
            initialValue: _mediaType,
            decoration: const InputDecoration(labelText: 'Media Type'),
            items: const [
              DropdownMenuItem(value: 'novel', child: Text('Novel / YoMiTsu One Novel')),
              DropdownMenuItem(value: 'comic', child: Text('Comic (Pages / CBZ)')),
              DropdownMenuItem(value: 'donghua', child: Text('Donghua (Streams + Subs)')),
              DropdownMenuItem(value: 'anime', child: Text('Anime (Streams + Subs)')),
              DropdownMenuItem(value: 'drama', child: Text('Drama (Streams + Subs)')),
            ],
            onChanged: (v) => setState(() => _mediaType = v ?? 'novel'),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _seriesIdCtrl,
            decoration: const InputDecoration(labelText: 'Series ID (slug)'),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _titleCtrl,
            decoration: const InputDecoration(labelText: 'Series Title'),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              SizedBox(
                width: 90,
                child: TextField(
                  controller: _chapterCtrl,
                  decoration: const InputDecoration(labelText: 'No.'),
                  keyboardType: TextInputType.number,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: _chapterTitleCtrl,
                  decoration: const InputDecoration(labelText: 'Chapter / Episode Title'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _bodyCtrl,
            minLines: 6,
            maxLines: 14,
            decoration: InputDecoration(
              labelText: _mediaType == 'novel'
                  ? 'Markdown Prose / Imported Text'
                  : 'JSON Manifest (image URLs or stream mirrors + .srt/.ass subs)',
              alignLabelWithHint: true,
              border: const OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 14),
          FilledButton.icon(
            onPressed: _publishing ? null : _publish,
            icon: const Icon(Icons.cloud_upload_rounded),
            label: Text(_publishing ? 'Publishing...' : 'Publish to yomitsu-originals'),
          ),
          if (_statusMsg != null) ...[
            const SizedBox(height: 10),
            Text(_statusMsg!, style: const TextStyle(fontSize: 13)),
          ],
        ],
      ),
    );
  }
}
