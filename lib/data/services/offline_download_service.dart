import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'anti_bot_http_client.dart';

enum OfflineDownloadScope {
  single('This Chapter'),
  nextTen('Next 10'),
  unread('Unread / Pending'),
  all('Full Series');

  const OfflineDownloadScope(this.label);
  final String label;
}

@immutable
class EpubChapterPayload {
  const EpubChapterPayload({
    required this.title,
    required this.paragraphs,
  });

  final String title;
  final List<String> paragraphs;
}

@immutable
class OfflineDownloadProgress {
  const OfflineDownloadProgress({
    required this.completed,
    required this.total,
    required this.currentLabel,
    this.outputPath,
    this.error,
  });

  final int completed;
  final int total;
  final String currentLabel;
  final String? outputPath;
  final String? error;

  double get fraction => total > 0 ? (completed / total).clamp(0.0, 1.0) : 0.0;
}

/// Offline downloader packaging Novels into valid `.epub` eBooks and Comics into
/// local offline reader caches + exportable `.cbz` archives across Android, iOS
/// Files, Linux, Windows, and macOS.
class OfflineDownloadService {
  OfflineDownloadService({AntiBotHttpClient? client})
      : _client = client ?? AntiBotHttpClient.shared;

  final AntiBotHttpClient _client;

  static String _escapeXml(String raw) => raw
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;')
      .replaceAll("'", '&apos;');

  static String sanitizeFileName(String name) {
    final cleaned = name
        .replaceAll(RegExp(r'[<>:"/\\|?*\x00-\x1F]+'), '_')
        .replaceAll(RegExp(r'\s+'), '_')
        .trim();
    if (cleaned.isEmpty) return 'yomitsu_export';
    return cleaned.length > 80 ? cleaned.substring(0, 80) : cleaned;
  }

  Future<Directory> resolveExportDirectory({Directory? overrideDir}) async {
    if (overrideDir != null) {
      await overrideDir.create(recursive: true);
      return overrideDir;
    }
    try {
      if (Platform.isLinux || Platform.isWindows || Platform.isMacOS) {
        final dl = await getDownloadsDirectory();
        if (dl != null) {
          final target = Directory(p.join(dl.path, 'YoMiTsu'));
          await target.create(recursive: true);
          return target;
        }
      }
      final docs = await getApplicationDocumentsDirectory();
      final target = Directory(p.join(docs.path, 'YoMiTsu_Downloads'));
      await target.create(recursive: true);
      return target;
    } catch (_) {
      final support = await getApplicationSupportDirectory();
      final target = Directory(p.join(support.path, 'offline_downloads'));
      await target.create(recursive: true);
      return target;
    }
  }

  Future<Directory> resolveComicCacheDir(String seriesKey, String chapterId) async {
    final support = await getApplicationSupportDirectory();
    final safeSeries = sanitizeFileName(seriesKey);
    final safeChap = sanitizeFileName(chapterId);
    final dir = Directory(p.join(support.path, 'offline_comics', safeSeries, safeChap));
    await dir.create(recursive: true);
    return dir;
  }

  /// Returns locally cached comic page image paths if this chapter was downloaded offline.
  Future<List<String>> getCachedComicPages(String seriesKey, String chapterId) async {
    try {
      final dir = await resolveComicCacheDir(seriesKey, chapterId);
      final files = dir
          .listSync()
          .whereType<File>()
          .where((f) {
            final l = f.path.toLowerCase();
            return l.endsWith('.jpg') ||
                l.endsWith('.jpeg') ||
                l.endsWith('.png') ||
                l.endsWith('.webp');
          })
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path));
      return files.map((f) => f.path).toList();
    } catch (_) {
      return const [];
    }
  }

  /// Pure-Dart valid EPUB 2/3 archive builder (`mimetype` stored first, uncompressed).
  Uint8List buildEpubBytes({
    required String title,
    required String author,
    required List<EpubChapterPayload> chapters,
    String? description,
    String? coverUrl,
    Uint8List? coverBytes,
    String language = 'en',
  }) {
    final archive = Archive();
    final uid = 'yomitsu-${sanitizeFileName(title)}-${DateTime.now().millisecondsSinceEpoch}';

    // 1. mimetype MUST be the first entry and stored uncompressed per EPUB spec.
    final mimeBytes = utf8.encode('application/epub+zip');
    final mimeFile = ArchiveFile.noCompress('mimetype', mimeBytes.length, mimeBytes);
    archive.addFile(mimeFile);

    // 2. META-INF/container.xml
    const containerXml = '''<?xml version="1.0" encoding="UTF-8"?>
<container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container">
  <rootfiles>
    <rootfile full-path="OEBPS/content.opf" media-type="application/oebps-package+xml"/>
  </rootfiles>
</container>''';
    final containerBytes = utf8.encode(containerXml);
    archive.addFile(
      ArchiveFile('META-INF/container.xml', containerBytes.length, containerBytes),
    );

    // 3. Optional cover image
    final hasCover = coverBytes != null && coverBytes.isNotEmpty;
    if (hasCover) {
      archive.addFile(ArchiveFile('OEBPS/cover.jpg', coverBytes.length, coverBytes));
    }

    // 4. Stylesheet
    const css = 'body{font-family:serif;line-height:1.6;margin:4%;}h1{font-size:1.4em;margin-bottom:1em;}p{margin:0.6em 0;}';
    final cssBytes = utf8.encode(css);
    archive.addFile(ArchiveFile('OEBPS/style.css', cssBytes.length, cssBytes));

    // 5. Chapter XHTML files + manifest/spine/toc entries
    final manifestItems = StringBuffer()
      ..writeln('<item id="ncx" href="toc.ncx" media-type="application/x-dtbncx+xml"/>')
      ..writeln('<item id="style" href="style.css" media-type="text/css"/>');
    if (hasCover) {
      manifestItems.writeln(
        '<item id="cover-image" href="cover.jpg" media-type="image/jpeg" properties="cover-image"/>',
      );
    }

    final spineItems = StringBuffer();
    final navPoints = StringBuffer();

    for (var i = 0; i < chapters.length; i++) {
      final idx = i + 1;
      final chap = chapters[i];
      final fileName = 'chapter_${idx.toString().padLeft(4, '0')}.xhtml';
      final bodyHtml = chap.paragraphs
          .map((para) => '<p>${_escapeXml(para)}</p>')
          .join('\n');
      final xhtml = '''<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE html>
<html xmlns="http://www.w3.org/1999/xhtml" xml:lang="${_escapeXml(language)}">
<head>
  <title>${_escapeXml(chap.title)}</title>
  <link rel="stylesheet" type="text/css" href="style.css"/>
</head>
<body>
  <h1>${_escapeXml(chap.title)}</h1>
  $bodyHtml
</body>
</html>''';
      final xBytes = utf8.encode(xhtml);
      archive.addFile(ArchiveFile('OEBPS/$fileName', xBytes.length, xBytes));

      final id = 'ch$idx';
      manifestItems.writeln(
        '<item id="$id" href="$fileName" media-type="application/xhtml+xml"/>',
      );
      spineItems.writeln('<itemref idref="$id"/>');
      navPoints.writeln('''    <navPoint id="navPoint-$idx" playOrder="$idx">
      <navLabel><text>${_escapeXml(chap.title)}</text></navLabel>
      <content src="$fileName"/>
    </navPoint>''');
    }

    final opf = '''<?xml version="1.0" encoding="UTF-8"?>
<package xmlns="http://www.idpf.org/2007/opf" version="3.0" unique-identifier="uid">
  <metadata xmlns:dc="http://purl.org/dc/elements/1.1/">
    <dc:identifier id="uid">${_escapeXml(uid)}</dc:identifier>
    <dc:title>${_escapeXml(title)}</dc:title>
    <dc:creator>${_escapeXml(author.isEmpty ? 'Unknown' : author)}</dc:creator>
    <dc:language>${_escapeXml(language)}</dc:language>
    ${description != null && description.isNotEmpty ? '<dc:description>${_escapeXml(description)}</dc:description>' : ''}
    <dc:publisher>YoMiTsu (ヨミツ)</dc:publisher>
  </metadata>
  <manifest>
$manifestItems
  </manifest>
  <spine toc="ncx">
$spineItems
  </spine>
</package>''';
    final opfBytes = utf8.encode(opf);
    archive.addFile(ArchiveFile('OEBPS/content.opf', opfBytes.length, opfBytes));

    final ncx = '''<?xml version="1.0" encoding="UTF-8"?>
<ncx xmlns="http://www.daisy.org/z3986/2005/ncx/" version="2005-1">
  <head>
    <meta name="dtb:uid" content="${_escapeXml(uid)}"/>
    <meta name="dtb:depth" content="1"/>
  </head>
  <docTitle><text>${_escapeXml(title)}</text></docTitle>
  <navMap>
$navPoints
  </navMap>
</ncx>''';
    final ncxBytes = utf8.encode(ncx);
    archive.addFile(ArchiveFile('OEBPS/toc.ncx', ncxBytes.length, ncxBytes));

    final encoded = ZipEncoder().encode(archive);
    return Uint8List.fromList(encoded);
  }

  /// Writes a valid `.epub` file to the export directory and returns its saved [File].
  Future<File> exportNovelEpub({
    required String title,
    required String author,
    required List<EpubChapterPayload> chapters,
    String? description,
    String? coverUrl,
    Directory? overrideDir,
  }) async {
    Uint8List? coverBytes;
    if (coverUrl != null && coverUrl.startsWith('http')) {
      try {
        final r = await _client.get(
          Uri.parse(coverUrl),
          timeout: const Duration(seconds: 10),
          autoSolveJsChallenges: false,
        );
        if (r.statusCode == 200 && r.bodyBytes.isNotEmpty) {
          coverBytes = r.bodyBytes;
        }
      } catch (_) {}
    }

    final bytes = buildEpubBytes(
      title: title,
      author: author,
      chapters: chapters,
      description: description,
      coverUrl: coverUrl,
      coverBytes: coverBytes,
    );

    final dir = await resolveExportDirectory(overrideDir: overrideDir);
    final file = File(p.join(dir.path, '${sanitizeFileName(title)}.epub'));
    await file.writeAsBytes(bytes, flush: true);
    return file;
  }

  /// Packages downloaded comic page bytes into a valid `.cbz` archive.
  Uint8List buildCbzBytes(List<({String name, Uint8List bytes})> pages) {
    final archive = Archive();
    for (var i = 0; i < pages.length; i++) {
      final page = pages[i];
      final ext = p.extension(page.name).isNotEmpty ? p.extension(page.name) : '.jpg';
      final entryName = '${(i + 1).toString().padLeft(4, '0')}$ext';
      archive.addFile(ArchiveFile(entryName, page.bytes.length, page.bytes));
    }
    final encoded = ZipEncoder().encode(archive);
    return Uint8List.fromList(encoded);
  }

  /// Downloads comic chapter page images into offline storage and optionally writes a `.cbz`.
  Future<({Directory cacheDir, File? cbzFile, int savedCount})>
      downloadComicChapter({
    required String seriesKey,
    required String seriesTitle,
    required String chapterId,
    required String chapterTitle,
    required List<String> imageUrls,
    Map<String, String> headers = const {},
    bool exportCbz = true,
    Directory? overrideExportDir,
    void Function(int done, int total)? onProgress,
  }) async {
    final cacheDir = await resolveComicCacheDir(seriesKey, chapterId);
    final savedPages = <({String name, Uint8List bytes})>[];
    for (var i = 0; i < imageUrls.length; i++) {
      final url = imageUrls[i];
      try {
        final r = await _client.get(
          Uri.parse(url),
          extraHeaders: headers.isNotEmpty ? headers : null,
          autoSolveJsChallenges: false,
          timeout: const Duration(seconds: 20),
        );
        if (r.statusCode == 200 && r.bodyBytes.isNotEmpty) {
          final ext = _guessImgExt(url);
          final fname = '${(i + 1).toString().padLeft(4, '0')}$ext';
          final f = File(p.join(cacheDir.path, fname));
          await f.writeAsBytes(r.bodyBytes, flush: true);
          savedPages.add((name: fname, bytes: r.bodyBytes));
        }
      } catch (_) {}
      onProgress?.call(i + 1, imageUrls.length);
    }

    File? cbzFile;
    if (exportCbz && savedPages.isNotEmpty) {
      final exportDir = await resolveExportDirectory(overrideDir: overrideExportDir);
      final name = '${sanitizeFileName(seriesTitle)}_-_${sanitizeFileName(chapterTitle)}.cbz';
      cbzFile = File(p.join(exportDir.path, name));
      await cbzFile.writeAsBytes(buildCbzBytes(savedPages), flush: true);
    }
    return (cacheDir: cacheDir, cbzFile: cbzFile, savedCount: savedPages.length);
  }

  String _guessImgExt(String url) {
    final lower = url.toLowerCase().split('?').first;
    if (lower.endsWith('.png')) return '.png';
    if (lower.endsWith('.webp')) return '.webp';
    if (lower.endsWith('.jpeg')) return '.jpeg';
    return '.jpg';
  }
}
