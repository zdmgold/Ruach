import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:ruach/core/config/app_config.dart';
import 'package:ruach/core/ports/flags_port.dart';

/// Fetches the bytes at a URL, or throws.
typedef BytesFetcher = Future<List<int>> Function(Uri url);

/// Downloads the Bible pack manifest and pack files from the website. Only
/// the reader calls it, and only after the player agreed to a download; the
/// site sees the player's IP address like any web request (see the privacy
/// policy). A failure throws, and the installer turns it into "offline".
final class PackService implements PacksPort {
  PackService({
    String? manifestUrl,
    BytesFetcher? fetcher,
    this.timeout = const Duration(seconds: 60),
  })  : _manifestUrl = manifestUrl ?? AppConfig.packManifestUrl,
        _fetcher = fetcher ?? _httpGet;

  final String _manifestUrl;
  final BytesFetcher _fetcher;
  final Duration timeout;

  @override
  Future<String> fetchManifest() async {
    final Uri? uri = Uri.tryParse(_manifestUrl);
    if (uri == null || !uri.hasScheme) {
      throw const HttpException('no site address');
    }
    return utf8.decode(await _fetcher(uri).timeout(timeout));
  }

  @override
  Future<List<int>> download(Uri url) => _fetcher(url).timeout(timeout);

  static Future<List<int>> _httpGet(Uri url) async {
    final HttpClient client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
    try {
      final HttpClientRequest request = await client.getUrl(url);
      final HttpClientResponse response = await request.close();
      if (response.statusCode != 200) {
        throw HttpException('status ${response.statusCode}', uri: url);
      }
      final BytesBuilder builder = BytesBuilder(copy: false);
      await for (final List<int> chunk in response) {
        builder.add(chunk);
      }
      return builder.takeBytes();
    } finally {
      client.close(force: true);
    }
  }
}
