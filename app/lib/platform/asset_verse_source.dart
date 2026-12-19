import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:ruach/core/ports/verse_source.dart';

/// Reads a language's curated verses from the app's bundled assets
/// (`assets/verses/<language>.json`). The files are plain JSON on purpose: the
/// Android build strips a `.gz` suffix and unpacks such assets, so a gzipped
/// asset could not be found by its name on a device.
final class AssetVerseSource implements VerseDataSource {
  AssetVerseSource({AssetBundle? bundle}) : _bundle = bundle ?? rootBundle;

  final AssetBundle _bundle;

  @override
  Future<Object?> load(String language) async {
    final ByteData data;
    try {
      data = await _bundle.load('assets/verses/$language.json');
    } on FlutterError {
      return null;
    }
    final Uint8List bytes = data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
    return jsonDecode(utf8.decode(bytes));
  }
}
