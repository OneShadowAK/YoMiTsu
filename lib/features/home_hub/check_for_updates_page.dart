import 'package:material_ui/material_ui.dart';

import '../../data/services/app_update_service.dart';
import '../updates/in_app_update_card.dart';

/// Dedicated in-app OTA Updater screen querying `YoMitsuApp/YoMiTsu` GitHub Releases
/// and performing streaming download, install, and auto-restart completely inside YoMiTsu
/// (zero external browser redirects).
class CheckForUpdatesPage extends StatefulWidget {
  const CheckForUpdatesPage({super.key, this.preloadedInfo});

  final AppUpdateInfo? preloadedInfo;

  @override
  State<CheckForUpdatesPage> createState() => _CheckForUpdatesPageState();
}

class _CheckForUpdatesPageState extends State<CheckForUpdatesPage> {
  final AppUpdateService _svc = AppUpdateService();
  AppUpdateInfo? _info;
  bool _checking = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (widget.preloadedInfo != null) {
      _info = widget.preloadedInfo;
      _checking = false;
    } else {
      _check();
    }
  }

  @override
  void dispose() {
    _svc.close();
    super.dispose();
  }

  Future<void> _check() async {
    setState(() {
      _checking = true;
      _error = null;
    });
    try {
      final res = await _svc.checkLatestRelease();
      if (!mounted) return;
      setState(() {
        _info = res.info;
        _error = res.error;
        _checking = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Could not reach GitHub Releases: $e';
        _checking = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final info = _info;
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'In-App Updater',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        actions: [
          IconButton(
            tooltip: 'Re-check',
            onPressed: _checking ? null : _check,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: _checking
          ? const Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(),
                  SizedBox(height: 12),
                  Text('Checking YoMitsuApp/YoMiTsu releases...'),
                ],
              ),
            )
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (_error != null)
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: const Color(0xFF161923),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: Colors.amber.withValues(alpha: 0.5)),
                    ),
                    child: Text(_error!, style: const TextStyle(color: Colors.amber)),
                  )
                else if (info != null)
                  InAppUpdateCard(
                    info: info,
                    service: _svc,
                  ),
              ],
            ),
    );
  }
}
