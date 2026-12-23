import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../../../domain/models/media_type.dart';
import '../../../core/app_theme.dart';
import '../view_models/tracker_view_model.dart';

/// Interactive WebView fallback allowing users to browse or manually pass a
/// verification page directly in the UI, then tap `+ Track Current Page`.
class InAppWebViewPage extends StatefulWidget {
  const InAppWebViewPage({
    super.key,
    required this.initialUrl,
    required this.title,
    required this.mediaType,
    required this.viewModel,
  });

  final String initialUrl;
  final String title;
  final MediaType mediaType;
  final TrackerViewModel viewModel;

  @override
  State<InAppWebViewPage> createState() => _InAppWebViewPageState();
}

class _InAppWebViewPageState extends State<InAppWebViewPage> {
  WebViewController? _ctrl;
  late String _currentUrl;
  int _progress = 0;

  bool get _supported => Platform.isAndroid || Platform.isIOS;

  @override
  void initState() {
    super.initState();
    _currentUrl = widget.initialUrl;
    if (_supported) {
      _ctrl = WebViewController()
        ..setJavaScriptMode(JavaScriptMode.unrestricted)
        ..setNavigationDelegate(
          NavigationDelegate(
            onProgress: (p) {
              if (mounted) setState(() => _progress = p);
            },
            onPageFinished: (url) {
              if (mounted) setState(() => _currentUrl = url);
            },
          ),
        )
        ..loadRequest(Uri.parse(widget.initialUrl));
    }
  }

  Future<void> _trackCurrentPage() async {
    final err = await widget.viewModel.addNovel(
      urlOrId: _currentUrl,
      mediaTypeOverride: widget.mediaType,
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(err ?? 'Added "$_currentUrl" to Library!'),
        backgroundColor: err != null ? AppTheme.errorRose : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title, maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          IconButton(
            tooltip: 'Open in external browser',
            onPressed: () {
              final uri = Uri.tryParse(_currentUrl);
              if (uri != null) launchUrl(uri, mode: LaunchMode.externalApplication);
            },
            icon: const Icon(Icons.open_in_new),
          ),
        ],
        bottom: _supported && _progress < 100
            ? PreferredSize(
                preferredSize: const Size.fromHeight(3),
                child: LinearProgressIndicator(value: _progress / 100.0),
              )
            : null,
      ),
      body: _supported && _ctrl != null
          ? WebViewWidget(controller: _ctrl!)
          : Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.public, size: 52, color: AppTheme.amberGlow),
                    const SizedBox(height: 12),
                    const Text(
                      'Embedded WebView is available on Android & iOS.\nOn desktop, open the site in your browser and paste the series URL to track.',
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      onPressed: () {
                        final uri = Uri.tryParse(_currentUrl);
                        if (uri != null) {
                          launchUrl(uri, mode: LaunchMode.externalApplication);
                        }
                      },
                      icon: const Icon(Icons.open_in_new),
                      label: const Text('Open in System Browser'),
                    ),
                  ],
                ),
              ),
            ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _trackCurrentPage,
        icon: const Icon(Icons.add),
        label: const Text('+ Track Current Page'),
      ),
    );
  }
}
