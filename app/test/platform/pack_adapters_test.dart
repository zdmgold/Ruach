import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ruach/platform/pack_service.dart';
import 'package:ruach/platform/pack_storage.dart';

import '../support/pack_fixture.dart';

void main() {
  group('PackService', () {
    test('reads the manifest and downloads through the fetcher', () async {
      final List<Uri> asked = <Uri>[];
      final PackService s = PackService(
        manifestUrl: 'https://example.test/scripture/manifest.json',
        fetcher: (Uri u) async {
          asked.add(u);
          return utf8.encode('{"schema":1}');
        },
      );
      expect(await s.fetchManifest(), '{"schema":1}');
      expect(await s.download(Uri.parse('https://example.test/a.gz')), utf8.encode('{"schema":1}'));
      expect(asked.length, 2);
    });

    test('no site address or a failure throws, never hangs', () async {
      expect(PackService(manifestUrl: '').fetchManifest(), throwsA(isA<HttpException>()));
      final PackService slow = PackService(
        manifestUrl: 'https://example.test/m.json',
        fetcher: (Uri u) => Future<List<int>>.delayed(const Duration(seconds: 5), () => <int>[]),
        timeout: const Duration(milliseconds: 20),
      );
      expect(slow.fetchManifest(), throwsA(isA<Exception>()));
    });
  });

  group('DirectoryPackStorage', () {
    late Directory dir;
    late DirectoryPackStorage storage;

    setUp(() {
      dir = Directory.systemTemp.createTempSync('ruach_packs');
      storage = DirectoryPackStorage(dir);
    });

    tearDown(() => dir.deleteSync(recursive: true));

    test('install, list, load and delete', () async {
      expect(await storage.installed(), isEmpty);
      expect(await storage.load('en'), isNull);
      await storage.install('en', gzipJson(packJson()));
      await storage.install('pt_BR', gzipJson(packJson(language: 'pt_BR')));
      expect(await storage.installed(), <String>{'en', 'pt_BR'});
      expect(((await storage.load('en'))! as Map<String, Object?>)['language'], 'en');
      await storage.delete('en');
      expect(await storage.installed(), <String>{'pt_BR'});
      await storage.delete('en');
    });

    test('an interrupted install leaves no pack, and delete clears the part file', () async {
      File('${dir.path}/en.json.gz.part').writeAsBytesSync(<int>[1, 2, 3]);
      expect(await storage.installed(), isEmpty);
      await storage.delete('en');
      expect(File('${dir.path}/en.json.gz.part').existsSync(), isFalse);
    });

    test('reinstalling replaces the pack', () async {
      await storage.install('en', gzipJson(packJson(versesPer: 3)));
      await storage.install('en', gzipJson(packJson(versesPer: 5)));
      final Map<String, Object?> pack = (await storage.load('en'))! as Map<String, Object?>;
      expect(((pack['books']! as Map<String, Object?>)['Gen']! as List<Object?>)[0], hasLength(5));
    });
  });
}
