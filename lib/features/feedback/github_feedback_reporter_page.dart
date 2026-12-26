import 'dart:io';

import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../ui/core/yomitsu_toast.dart';
import '../home_hub/ota_sources_service.dart';
import 'github_issue_reporter_service.dart';

/// Dedicated in-app reporter for bugs, broken sources, and feature requests.
/// Attaches a device screenshot via `image_picker`, optionally appends diagnostics,
/// and submits straight to `YoMitsuApp/YoMiTsu` Issues (with automatic pre-filled
/// GitHub `issues/new` URL fallback when no GitHub token/relay is configured).
class GitHubFeedbackReporterPage extends StatefulWidget {
  const GitHubFeedbackReporterPage({
    super.key,
    this.initialType = IssueReportType.brokenSource,
    this.initialPanel = IssuePanelScope.novel,
    this.initialSourceName,
    this.initialErrorTrace,
  });

  final IssueReportType initialType;
  final IssuePanelScope initialPanel;
  final String? initialSourceName;
  final String? initialErrorTrace;

  @override
  State<GitHubFeedbackReporterPage> createState() =>
      _GitHubFeedbackReporterPageState();
}

class _GitHubFeedbackReporterPageState
    extends State<GitHubFeedbackReporterPage> {
  final _formKey = GlobalKey<FormState>();
  final _titleCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  final _sourceCtrl = TextEditingController();
  final _tokenCtrl = TextEditingController();
  final _reporter = GitHubIssueReporterService();
  final _picker = ImagePicker();

  late IssueReportType _type = widget.initialType;
  late IssuePanelScope _panel = widget.initialPanel;
  bool _includeDiagnostics = true;
  bool _showTokenField = false;
  bool _submitting = false;
  String _version = '3.5.1';
  XFile? _screenshot;
  List<int>? _screenshotBytes;
  IssueSubmissionResult? _lastResult;

  @override
  void initState() {
    super.initState();
    if (widget.initialSourceName != null) {
      _sourceCtrl.text = widget.initialSourceName!;
    }
    OtaSourcesService.instance.ensureLoaded();
    _initMeta();
  }

  Future<void> _initMeta() async {
    final v = await GitHubIssueReporterService.resolveVersion();
    final t = await GitHubIssueReporterService.loadConfiguredToken();
    if (!mounted) return;
    setState(() {
      _version = v;
      if (t != null && t.isNotEmpty) _tokenCtrl.text = t;
    });
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _descCtrl.dispose();
    _sourceCtrl.dispose();
    _tokenCtrl.dispose();
    _reporter.close();
    super.dispose();
  }

  List<String> _sourcesForPanel(IssuePanelScope panel) {
    final all = OtaSourcesService.instance.sources;
    final matchKey = switch (panel) {
      IssuePanelScope.novel => 'novel',
      IssuePanelScope.comic => 'comic',
      IssuePanelScope.anime => 'anime',
      IssuePanelScope.donghua => 'donghua',
      IssuePanelScope.drama => 'drama',
      _ => null,
    };
    if (matchKey == null) return const [];
    final names = <String>{};
    for (final s in all) {
      final w = (s['world'] ?? s['media_type'] ?? '').toString().toLowerCase();
      if (w.contains(matchKey)) {
        final name = (s['name'] ?? s['id'] ?? '').toString().trim();
        if (name.isNotEmpty) names.add(name);
      }
    }
    final list = names.toList()..sort();
    return list;
  }

  Future<void> _pickScreenshot() async {
    try {
      final picked = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 1600,
        imageQuality: 85,
      );
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      if (!mounted) return;
      setState(() {
        _screenshot = picked;
        _screenshotBytes = bytes;
      });
    } catch (e) {
      if (!mounted) return;
      YoMiTsuToast.show(context, 'Could not pick screenshot: $e');
    }
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _submitting = true);
    if (_tokenCtrl.text.trim().isNotEmpty) {
      await GitHubIssueReporterService.saveUserToken(_tokenCtrl.text.trim());
    }
    final res = await _reporter.submitIssue(
      type: _type,
      panel: _panel,
      title: _titleCtrl.text,
      description: _descCtrl.text,
      affectedSource: _sourceCtrl.text,
      includeDiagnostics: _includeDiagnostics,
      errorTrace: widget.initialErrorTrace,
      screenshotBytes: _screenshotBytes,
      screenshotFileName: _screenshot?.name,
      overrideToken: _tokenCtrl.text.trim().isEmpty ? null : _tokenCtrl.text.trim(),
    );
    if (!mounted) return;
    setState(() {
      _submitting = false;
      _lastResult = res;
    });

    if (res.issueNumber != null && !res.usedWebFallback) {
      YoMiTsuToast.show(
        context,
        'Issue #${res.issueNumber} created on GitHub!',
      );
    } else if (res.prefilledUrl != null) {
      YoMiTsuToast.show(
        context,
        res.error ??
            'Opening pre-filled GitHub Issue form${_screenshot != null ? ' — attach your screenshot there!' : '.'}',
      );
      final uri = Uri.tryParse(res.prefilledUrl!);
      if (uri != null) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      }
    } else {
      YoMiTsuToast.show(context, res.error ?? 'Could not submit issue.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final sources = _sourcesForPanel(_panel);
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Report Issue / Feedback',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(18),
                gradient: const LinearGradient(
                  colors: [Color(0xFF1A1E2E), Color(0xFF0F131F)],
                ),
                border: Border.all(
                  color: const Color(0xFF00E5FF).withValues(alpha: 0.35),
                ),
              ),
              child: const Row(
                children: [
                  Icon(Icons.bug_report_rounded, color: Color(0xFF00E5FF), size: 26),
                  SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'File broken sources, glitches, or feature requests straight to YoMitsuApp/YoMiTsu GitHub Issues.',
                      style: TextStyle(fontSize: 12.5, color: Colors.white70),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            const Text('Report Type', style: TextStyle(fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: IssueReportType.values
                  .map(
                    (t) => ChoiceChip(
                      key: Key('report_type_${t.name}'),
                      label: Text(t.label),
                      selected: _type == t,
                      onSelected: (_) => setState(() => _type = t),
                    ),
                  )
                  .toList(),
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<IssuePanelScope>(
              key: const Key('report_panel_dropdown'),
              initialValue: _panel,
              decoration: const InputDecoration(
                labelText: 'Affected Panel',
                border: OutlineInputBorder(),
              ),
              items: IssuePanelScope.values
                  .map((p) => DropdownMenuItem(value: p, child: Text(p.label)))
                  .toList(),
              onChanged: (v) {
                if (v != null) setState(() => _panel = v);
              },
            ),
            const SizedBox(height: 12),
            if (sources.isNotEmpty)
              Autocomplete<String>(
                initialValue: TextEditingValue(text: _sourceCtrl.text),
                optionsBuilder: (val) {
                  final q = val.text.trim().toLowerCase();
                  if (q.isEmpty) return sources.take(25);
                  return sources.where((s) => s.toLowerCase().contains(q)).take(25);
                },
                onSelected: (s) => _sourceCtrl.text = s,
                fieldViewBuilder: (ctx, ctrl, focus, onSubmitted) {
                  return TextFormField(
                    controller: ctrl,
                    focusNode: focus,
                    onChanged: (v) => _sourceCtrl.text = v,
                    decoration: const InputDecoration(
                      labelText: 'Affected Source (Optional)',
                      hintText: 'e.g. KissKH, DramaCool, MangaDex...',
                      border: OutlineInputBorder(),
                    ),
                  );
                },
              )
            else
              TextFormField(
                controller: _sourceCtrl,
                decoration: const InputDecoration(
                  labelText: 'Affected Source / Feature (Optional)',
                  border: OutlineInputBorder(),
                ),
              ),
            const SizedBox(height: 12),
            TextFormField(
              key: const Key('report_title_field'),
              controller: _titleCtrl,
              decoration: const InputDecoration(
                labelText: 'Title',
                hintText: 'Short summary of the bug or request',
                border: OutlineInputBorder(),
              ),
              validator: (v) =>
                  (v == null || v.trim().length < 4) ? 'Enter a short title.' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              key: const Key('report_desc_field'),
              controller: _descCtrl,
              minLines: 4,
              maxLines: 8,
              decoration: const InputDecoration(
                labelText: 'Detailed Description',
                hintText: 'Steps to reproduce, URL/series affected, expected behavior...',
                border: OutlineInputBorder(),
              ),
              validator: (v) => (v == null || v.trim().length < 10)
                  ? 'Please describe the issue (10+ characters).'
                  : null,
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFF121622),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.white12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.screenshot_outlined, size: 18, color: Color(0xFF38BDF8)),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Text(
                          'Attach Device Screenshot',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                      TextButton.icon(
                        key: const Key('report_pick_screenshot_btn'),
                        onPressed: _pickScreenshot,
                        icon: const Icon(Icons.photo_library_outlined, size: 16),
                        label: Text(_screenshot == null ? 'Pick Image' : 'Replace'),
                      ),
                    ],
                  ),
                  if (_screenshotBytes != null) ...[
                    const SizedBox(height: 8),
                    Stack(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: Image.memory(
                            Uint8List.fromList(_screenshotBytes!),
                            height: 170,
                            width: double.infinity,
                            fit: BoxFit.cover,
                          ),
                        ),
                        Positioned(
                          top: 6,
                          right: 6,
                          child: IconButton.filled(
                            style: IconButton.styleFrom(backgroundColor: Colors.black87),
                            icon: const Icon(Icons.close_rounded, size: 18, color: Colors.white),
                            onPressed: () => setState(() {
                              _screenshot = null;
                              _screenshotBytes = null;
                            }),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _screenshot?.name ?? 'screenshot.png',
                      style: const TextStyle(fontSize: 11, color: Colors.white60),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 10),
            SwitchListTile(
              key: const Key('report_diagnostics_toggle'),
              contentPadding: EdgeInsets.zero,
              title: const Text('Include Auto-Collected Diagnostics'),
              subtitle: Text('App v$_version • ${Platform.operatingSystem}${widget.initialErrorTrace != null ? ' • last error trace' : ''}'),
              value: _includeDiagnostics,
              onChanged: (v) => setState(() => _includeDiagnostics = v),
            ),
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: const Text(
                'Optional: Direct GitHub Token',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
              ),
              subtitle: const Text(
                'Leave blank to open GitHub\'s pre-filled form automatically.',
                style: TextStyle(fontSize: 11.5),
              ),
              initiallyExpanded: _showTokenField,
              onExpansionChanged: (e) => _showTokenField = e,
              children: [
                TextField(
                  controller: _tokenCtrl,
                  obscureText: true,
                  decoration: const InputDecoration(
                    labelText: 'GitHub PAT (issues + contents scope)',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 8),
              ],
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              key: const Key('report_submit_btn'),
              onPressed: _submitting ? null : _submit,
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 14),
                backgroundColor: const Color(0xFF00E5FF),
                foregroundColor: const Color(0xFF090C14),
              ),
              icon: _submitting
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.send_rounded),
              label: Text(
                _submitting ? 'Submitting...' : 'Submit Report to GitHub',
                style: const TextStyle(fontWeight: FontWeight.w900),
              ),
            ),
            if (_lastResult != null) ...[
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFF161923),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: _lastResult!.ok ? const Color(0xFF10B981) : const Color(0xFFF59E0B),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _lastResult!.issueNumber != null && !_lastResult!.usedWebFallback
                          ? 'Created Issue #${_lastResult!.issueNumber}'
                          : 'Pre-filled GitHub Issue Ready',
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 6),
                    if (_lastResult!.issueUrl != null || _lastResult!.prefilledUrl != null)
                      TextButton.icon(
                        onPressed: () {
                          final raw = _lastResult!.issueUrl ?? _lastResult!.prefilledUrl!;
                          final uri = Uri.tryParse(raw);
                          if (uri != null) {
                            launchUrl(uri, mode: LaunchMode.externalApplication);
                          }
                        },
                        icon: const Icon(Icons.open_in_new_rounded, size: 16),
                        label: Text(_lastResult!.issueUrl ?? 'Open Pre-Filled GitHub Issue'),
                      ),
                    if (_lastResult!.prefilledUrl != null)
                      TextButton.icon(
                        onPressed: () {
                          Clipboard.setData(ClipboardData(text: _lastResult!.prefilledUrl!));
                          YoMiTsuToast.show(context, 'Copied issue URL.');
                        },
                        icon: const Icon(Icons.copy_rounded, size: 16),
                        label: const Text('Copy Link'),
                      ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
