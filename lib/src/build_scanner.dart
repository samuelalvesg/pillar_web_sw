/// Arquivo: build_scanner.dart
/// Módulo: pillar_web_sw / varredura
/// Descrição: Walks build/web and builds the entry table in the format of
///   Flutter's precache_manifest.json, reading the disk (not the flag).
/// Dependências: package:crypto, package:path.
/// Premissas: exclusions mirror the SDK (content_hash.dart) plus *.br, *.gz
///   and the two files this package generates. canvaskit/** is scanned when
///   present (build with --no-web-resources-cdn); those files are not
///   content-hashed, so they get urlHashed false and the hash comes from disk.
///   HTML entries also carry a hash of the part before `<body` (headHash).
/// Edge Cases: symlinks are not followed; the walk order is irrelevant
///   because the result is sorted by url.
library;

import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

import 'manifest_entry.dart';

/// Files this package writes itself; never part of the table.
const generatedFiles = {'app-service-worker.js', 'app-sw-register.js'};

const _excludedNames = {
  'precache_manifest.json',
  'flutter_service_worker.js',
  ...generatedFiles,
};

const _excludedSuffixes = ['.map', '.symbols', '.info.json', '.br', '.gz'];

final _hashedName = RegExp(r'\.[0-9a-f]{8}\.[^./]+$');

/// SDK rule: the file name has `.<8 hex>.` before the extension.
bool isUrlHashed(String url) => _hashedName.hasMatch(url.split('/').last);

/// Whether [url] (relative, '/' separated) stays out of the table.
bool isExcluded(String url) {
  final segments = url.split('/');
  if (segments.any((s) => s.startsWith('.'))) return true;
  if (_excludedNames.contains(url)) return true;
  return _excludedSuffixes.any(url.endsWith);
}

/// First 8 hex chars of the SHA-256 of [bytes].
String shortHash(List<int> bytes) =>
    sha256.convert(bytes).toString().substring(0, 8);

/// Length of [bytes] before the first `<body` (ASCII, case-insensitive), or
/// null when the document has none.
int? bodyOffset(List<int> bytes) {
  const tail = [0x62, 0x6f, 0x64, 0x79]; // "body"
  for (var i = 0; i + 5 <= bytes.length; i++) {
    if (bytes[i] != 0x3c) continue;
    var matches = true;
    for (var j = 0; j < 4 && matches; j++) {
      matches = (bytes[i + 1 + j] | 0x20) == tail[j];
    }
    if (matches) return i;
  }
  return null;
}

bool isHtml(String url) => url.endsWith('.html') || url.endsWith('.htm');

/// Scans [buildDir]; the result is sorted by url.
List<ManifestEntry> scanBuild(Directory buildDir) {
  final entries = <ManifestEntry>[];
  for (final file in buildDir.listSync(recursive: true, followLinks: false)) {
    if (file is! File) continue;
    final url = p.posix.joinAll(
      p.split(p.relative(file.path, from: buildDir.path)),
    );
    if (isExcluded(url)) continue;
    final bytes = file.readAsBytesSync();
    final head = isHtml(url) ? bodyOffset(bytes) : null;
    entries.add(
      ManifestEntry(
        url: url,
        hash: shortHash(bytes),
        size: bytes.length,
        urlHashed: isUrlHashed(url),
        headHash: head == null ? null : shortHash(bytes.sublist(0, head)),
        headSize: head,
      ),
    );
  }
  entries.sort((a, b) => a.url.compareTo(b.url));
  return entries;
}
