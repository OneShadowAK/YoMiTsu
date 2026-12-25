import 'package:material_ui/material_ui.dart';

import '../../core/bridge/yomitsu_bridge.dart';

/// Multi-language Novel Translator & Custom Glossary Manager sheet.
class NovelTranslatorSheet extends StatefulWidget {
  const NovelTranslatorSheet({
    super.key,
    required this.targetLanguage,
    required this.bilingualMode,
    required this.glossary,
    required this.onApply,
  });

  final String targetLanguage;
  final bool bilingualMode;
  final List<GlossaryRule> glossary;
  final void Function({
    required String targetLanguage,
    required bool bilingualMode,
    required List<GlossaryRule> glossary,
  }) onApply;

  @override
  State<NovelTranslatorSheet> createState() => _NovelTranslatorSheetState();
}

class _NovelTranslatorSheetState extends State<NovelTranslatorSheet> {
  late String _lang = widget.targetLanguage;
  late bool _bilingual = widget.bilingualMode;
  late List<GlossaryRule> _glossary = List.from(widget.glossary);
  final _srcCtrl = TextEditingController();
  final _dstCtrl = TextEditingController();

  @override
  void dispose() {
    _srcCtrl.dispose();
    _dstCtrl.dispose();
    super.dispose();
  }

  void _addGlossary() {
    final src = _srcCtrl.text.trim();
    final dst = _dstCtrl.text.trim();
    if (src.isEmpty || dst.isEmpty) return;
    setState(() {
      _glossary = [..._glossary, GlossaryRule(sourceTerm: src, targetTerm: dst)];
      _srcCtrl.clear();
      _dstCtrl.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          16,
          16,
          16,
          16 + MediaQuery.of(context).viewInsets.bottom,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Novel Translator & Glossary',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: _lang,
                decoration: const InputDecoration(
                  labelText: 'Google Translate Target Language (100+)',
                ),
                items: kYoMiTsuSupportedLanguages
                    .map(
                      (l) => DropdownMenuItem(
                        value: l.code,
                        child: Text('${l.name} (${l.code})'),
                      ),
                    )
                    .toList(),
                onChanged: (v) => setState(() => _lang = v ?? 'en'),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Bilingual Paragraph-by-Paragraph'),
                subtitle: const Text('Keep original text above each translated paragraph'),
                value: _bilingual,
                onChanged: (v) => setState(() => _bilingual = v),
              ),
              const Divider(),
              const Text(
                'Token-Shielded Glossary',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _srcCtrl,
                      decoration: const InputDecoration(hintText: 'Source term'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _dstCtrl,
                      decoration: const InputDecoration(hintText: 'Preferred term'),
                    ),
                  ),
                  IconButton.filled(
                    onPressed: _addGlossary,
                    icon: const Icon(Icons.add_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              ..._glossary.asMap().entries.map(
                    (e) => ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text('${e.value.sourceTerm} → ${e.value.targetTerm}'),
                      trailing: IconButton(
                        icon: const Icon(Icons.delete_outline_rounded, size: 18),
                        onPressed: () =>
                            setState(() => _glossary.removeAt(e.key)),
                      ),
                    ),
                  ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: () {
                    widget.onApply(
                      targetLanguage: _lang,
                      bilingualMode: _bilingual,
                      glossary: _glossary,
                    );
                    Navigator.pop(context);
                  },
                  icon: const Icon(Icons.check_rounded),
                  label: const Text('Apply Translator & Glossary'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
