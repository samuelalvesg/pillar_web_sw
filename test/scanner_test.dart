/// Arquivo: scanner_test.dart
/// Módulo: pillar_web_sw / testes
/// Descrição: Unit tests for the disk scan, exclusions, urlHashed rule,
///   manifest cross-check and release_id.
/// Dependências: package:test, support.dart.
/// Premissas: fixtures live in temp dirs.
/// Edge Cases: absent and malformed manifests.
library;

import 'dart:io';

import 'package:pillar_web_sw/pillar_web_sw.dart';
import 'package:pillar_web_sw/src/build_scanner.dart'
    show bodyOffset, shortHash;
import 'package:test/test.dart';

import 'support.dart';

void main() {
  group('scanBuild', () {
    test('keeps only cacheable files, sorted, in manifest format', () {
      final entries = scanBuild(fixture(baseBuild()));
      expect(entries.map((e) => e.url), [
        'assets/AssetManifest.bin',
        'assets/bible/nvi.2a2a2a2a.json',
        'flutter.js',
        'flutter_bootstrap.js',
        'index.html',
        'main.dart.js',
        'manifest.json',
        'version.json',
      ]);
    });

    test('hash is 8 hex of SHA-256 and size is the byte length', () {
      final dir = fixture({'a.txt': 'abc'});
      final e = scanBuild(dir).single;
      expect(e.hash, 'ba7816bf');
      expect(e.size, 3);
    });

    test('excludes dotfiles in nested folders', () {
      final dir = fixture({
        'index.html': 'i',
        'assets/.hidden': 'h',
        '.dir/file.js': 'f',
      });
      expect(scanBuild(dir).map((e) => e.url), ['index.html']);
    });

    test('scans local canvaskit/** as not hashed, without symbols/maps', () {
      final dir = fixture({
        'index.html': 'i',
        'canvaskit/canvaskit.js': 'js',
        'canvaskit/canvaskit.wasm': 'wasm',
        'canvaskit/canvaskit.js.symbols': 'sym',
        'canvaskit/chromium/canvaskit.wasm': 'chromium',
        'canvaskit/skwasm.wasm.map': 'map',
      });
      final entries = scanBuild(dir);
      expect(entries.map((e) => e.url), [
        'canvaskit/canvaskit.js',
        'canvaskit/canvaskit.wasm',
        'canvaskit/chromium/canvaskit.wasm',
        'index.html',
      ]);
      expect(
        entries
            .where((e) => e.url.startsWith('canvaskit/'))
            .map((e) => e.urlHashed),
        everyElement(isFalse),
      );
    });

    test('HTML entries carry the hash of the part before <body', () {
      const head = '<!DOCTYPE html><html><head></head>\n';
      final dir = fixture({
        'index.html': '$head<BODY class="x">a</body></html>',
        'legal/terms.html': '<html><head></head><body>t</body></html>',
        'nobody.html': '<html>x</html>',
        'flutter.js': '<body>',
      });
      final byUrl = {for (final e in scanBuild(dir)) e.url: e};
      expect(byUrl['index.html']!.headSize, head.length);
      expect(byUrl['index.html']!.headHash, shortHash(head.codeUnits));
      expect(byUrl['legal/terms.html']!.headHash, hasLength(8));
      expect(byUrl['nobody.html']!.headHash, isNull);
      expect(byUrl['flutter.js']!.headHash, isNull);
      expect(byUrl['flutter.js']!.toJson().containsKey('headHash'), isFalse);
    });

    test('bodyOffset ignores case and lookalikes', () {
      expect(bodyOffset('ab<body>'.codeUnits), 2);
      expect(bodyOffset('<BoDy'.codeUnits), 0);
      expect(bodyOffset('<bod'.codeUnits), isNull);
      expect(bodyOffset('<div><b>x</b>'.codeUnits), isNull);
    });

    test('urlHashed follows the SDK rule', () {
      expect(isUrlHashed('main.dart.0a1b2c3d.wasm'), isTrue);
      expect(isUrlHashed('assets/x/font.ffffffff.otf'), isTrue);
      expect(isUrlHashed('main.dart.js'), isFalse);
      expect(isUrlHashed('main.0a1b2c3.js'), isFalse);
      expect(isUrlHashed('main.0A1B2C3D.js'), isFalse);
      expect(isUrlHashed('dir.0a1b2c3d/main.js'), isFalse);
    });
  });

  group('checkAgainstManifest', () {
    test('absent manifest is not an error', () {
      final dir = fixture(baseBuild());
      expect(checkAgainstManifest(dir, scanBuild(dir)), isEmpty);
    });

    test('matching urlHashed entries pass', () {
      final dir = fixture(baseBuild());
      final hashed = scanBuild(dir).firstWhere((e) => e.urlHashed);
      writeManifest(dir, [hashed.toJson()]);
      expect(checkAgainstManifest(dir, scanBuild(dir)), isEmpty);
    });

    test('divergent urlHashed hash is reported by file name', () {
      final dir = fixture(baseBuild());
      writeManifest(dir, [
        {
          'url': 'assets/bible/nvi.2a2a2a2a.json',
          'hash': '00000000',
          'size': 3,
          'urlHashed': true,
        },
      ]);
      final problems = checkAgainstManifest(dir, scanBuild(dir));
      expect(problems.single, contains('assets/bible/nvi.2a2a2a2a.json'));
    });

    test('non-urlHashed entries are not compared', () {
      final dir = fixture(baseBuild());
      writeManifest(dir, [
        {
          'url': 'index.html',
          'hash': '00000000',
          'size': 1,
          'urlHashed': false,
        },
      ]);
      expect(checkAgainstManifest(dir, scanBuild(dir)), isEmpty);
    });

    test('urlHashed entry missing from disk is reported', () {
      final dir = fixture(baseBuild());
      writeManifest(dir, [
        {
          'url': '/gone.0a0a0a0a.js',
          'hash': '0a0a0a0a',
          'size': 1,
          'urlHashed': true,
        },
      ]);
      expect(
        checkAgainstManifest(dir, scanBuild(dir)).single,
        contains('gone.0a0a0a0a.js'),
      );
    });

    test('malformed manifest is a divergence, not a crash', () {
      final dir = fixture(baseBuild());
      File('${dir.path}/precache_manifest.json').writeAsStringSync('{oops');
      expect(checkAgainstManifest(dir, scanBuild(dir)), hasLength(1));
    });
  });

  group('release id', () {
    String idOf(Map<String, String> files) {
      final entries = scanBuild(fixture(files));
      return computeReleaseId(classify(entries, const WebSwConfig()).core);
    }

    test('same content gives same id regardless of creation order', () {
      final a = idOf({'a.js': '1', 'b.js': '2'});
      final b = idOf({'b.js': '2', 'a.js': '1'});
      expect(a, b);
      expect(a, matches(RegExp(r'^[0-9a-f]{8}$')));
    });

    test('a changed byte changes the id', () {
      expect(idOf({'a.js': '1'}), isNot(idOf({'a.js': '2'})));
    });

    test('on-demand content does not change the id', () {
      const config = WebSwConfig(core: ['*.js'], onDemand: ['*.json']);
      String id(String json) {
        final e = scanBuild(fixture({'a.js': '1', 'b.json': json}));
        return computeReleaseId(classify(e, config).core);
      }

      expect(id('x'), id('y'));
    });
  });
}
