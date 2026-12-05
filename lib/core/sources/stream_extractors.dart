import 'dart:convert';
import 'dart:typed_data';

import 'package:pointycastle/export.dart';

import 'models.dart';
import 'http.dart';

/// Native port of dev.justin.catalogue stream extractors:
/// VidZee, VidRock (AES-256-GCM), VidSpark, VixSrc, VidApi, Internet Archive.
class StreamExtractors {
  static const _vidrockKeyHex =
      '7f3e9c2a8b5d1f4e6a9c3b7d2e5f8a1c4b6d9e2f5a8c1b4d7e9f2a5c8b1d4e7f';

  /// Resolve all streams for a movie or episode. Extractors run in parallel
  /// with per-source timeouts; results are ranked (fast HLS mirrors first).
  static Future<List<StreamLink>> resolve({
    required String type, // 'movie' | 'series'
    required String title,
    String? tmdbId,
    String? imdbId,
    int season = 0,
    int episode = 0,
    void Function(List<StreamLink> batch)? onBatch,
  }) async {
    final futures = <Future<List<StreamLink>?>>[
      withTimeout(_vidzee(type, tmdbId, season, episode), const Duration(seconds: 7)),
      withTimeout(_vidrock(type, tmdbId, season, episode), const Duration(seconds: 7)),
      withTimeout(_vidspark(type, tmdbId, season, episode), const Duration(seconds: 7)),
      withTimeout(_vixsrc(type, tmdbId, imdbId, season, episode), const Duration(seconds: 7)),
      withTimeout(_vidapi(type, tmdbId, imdbId, season, episode), const Duration(seconds: 6)),
      withTimeout(_archive(title), const Duration(seconds: 6)),
    ];
    final out = <StreamLink>[];
    for (final f in futures) {
      List<StreamLink>? batch;
      try {
        batch = await f;
      } catch (_) {}
      if (batch == null || batch.isEmpty) continue;
      out.addAll(batch);
      // Progressive: hand each source's links to the caller the moment that
      // source finishes, so playback can start before the slower ones land.
      onBatch?.call(batch);
    }
    out.sort((a, b) {
      final r = _rank(a).compareTo(_rank(b));
      return r != 0 ? r : b.quality.compareTo(a.quality);
    });
    return out;
  }

  static int _rank(StreamLink s) {
    final n = s.sourceName;
    if (n.startsWith('VidZee') || n.startsWith('VidRock')) return 0;
    if (n.startsWith('VidSpark')) return 1;
    if (n.startsWith('VixSrc')) return 2;
    if (n.startsWith('VidApi')) return 3;
    return 4; // Archive / direct
  }

  static String _path(String type, String? tmdbId, int season, int episode) =>
      type == 'movie' ? 'movie/$tmdbId' : 'tv/$tmdbId/$season/$episode';

  // ---- 1. VidZee multi-server HLS ----
  static Future<List<StreamLink>> _vidzee(
      String type, String? tmdbId, int season, int episode) async {
    if (tmdbId == null) return const [];
    final servers = type == 'movie' ? ['peak', 'dcloud', 'tik'] : ['dcloud', 'tik'];
    final headers = {
      'User-Agent': kUserAgent,
      'Referer': 'https://player.vidzee.wtf/',
      'Origin': 'https://player.vidzee.wtf',
    };
    final answers = await Future.wait(servers.map((s) => getJson(
        'https://core.vidzee.wtf/streams/${_path(type, tmdbId, season, episode)}?s=${Uri.encodeComponent(s)}',
        headers: headers)));
    final out = <StreamLink>[];
    final seen = <String>{};
    for (var i = 0; i < answers.length; i++) {
      final json = answers[i];
      if (json is Map && json['url'] is String) {
        final url = json['url'] as String;
        if (seen.add(url)) {
          final isHls = !url.contains('.mp4') && !url.contains('.mkv');
          out.add(StreamLink(
            url: url,
            sourceName: 'VidZee ${servers[i]}',
            quality: 1080,
            isM3U8: isHls,
            headers: headers,
          ));
        }
      }
    }
    return out;
  }

  // ---- 2. VidRock multi-CDN HLS (AES-256-GCM URLs) ----
  static Future<List<StreamLink>> _vidrock(
      String type, String? tmdbId, int season, int episode) async {
    if (tmdbId == null) return const [];
    final headers = {
      'User-Agent': kUserAgent,
      'Referer': 'https://vidrock.net/${_path(type, tmdbId, season, episode)}',
      'Origin': 'https://vidrock.net',
    };
    final json = await getJson('https://vidrock.net/api/${_path(type, tmdbId, season, episode)}',
        headers: headers);
    if (json is! Map) return const [];
    final out = <StreamLink>[];
    for (final name in ['Nova', 'Atlas', 'Astra', 'Lyra', 'Elara']) {
      final obj = json[name];
      if (obj is Map && obj['url'] is String) {
        final plain = _decryptVidrock(obj['url'] as String);
        if (plain != null && plain.contains('.m3u8')) {
          out.add(StreamLink(
            url: plain,
            sourceName: 'VidRock $name',
            quality: 1080,
            isM3U8: true,
            headers: headers,
          ));
        }
      }
    }
    return out;
  }

  static String? _decryptVidrock(String b64url) {
    try {
      final raw = base64Url.decode(base64Url.normalize(b64url));
      if (raw.length < 28) return null;
      final iv = Uint8List.sublistView(Uint8List.fromList(raw), 0, 12);
      final cipherTag = Uint8List.sublistView(Uint8List.fromList(raw), 12);
      final key = Uint8List.fromList([
        for (var i = 0; i < _vidrockKeyHex.length; i += 2)
          int.parse(_vidrockKeyHex.substring(i, i + 2), radix: 16)
      ]);
      final c = GCMBlockCipher(AESEngine())
        ..init(false, AEADParameters(KeyParameter(key), 128, iv, Uint8List(0)));
      final plain = c.process(cipherTag);
      final s = String.fromCharCodes(plain);
      return s.startsWith('http') ? s : null;
    } catch (_) {
      return null;
    }
  }

  // ---- 3. VidSpark (Vidora Cloudflare CDN) ----
  static Future<List<StreamLink>> _vidspark(
      String type, String? tmdbId, int season, int episode) async {
    if (tmdbId == null) return const [];
    final json = await getJson(
        'https://vidspark.to/api/vidora/v1/${_path(type, tmdbId, season, episode)}',
        headers: {
          'User-Agent': kUserAgent,
          'Referer': 'https://vidspark.to/',
          'x-player-key':
              '3a67e8866ae1d2bb9e81fe7f73315a56eb3bdf5e3e755c7554c8be6910aa6b13',
        });
    if (json is! Map || json['sources'] is! List) return const [];
    final out = <StreamLink>[];
    for (final s in (json['sources'] as List).whereType<Map<String, dynamic>>()) {
      final url = s['url'];
      if (url is String && url.startsWith('http')) {
        out.add(StreamLink(
          url: url,
          sourceName: 'VidSpark Cloudflare',
          quality: 1080,
          isM3U8: !url.contains('.mp4'),
          headers: {'User-Agent': kUserAgent, 'Referer': 'https://vidspark.to/'},
        ));
      }
    }
    return out;
  }

  // ---- 4. VixSrc multi-audio master HLS ----
  static Future<List<StreamLink>> _vixsrc(String type, String? tmdbId,
      String? imdbId, int season, int episode) async {
    final ids = [if (tmdbId != null) tmdbId, if (imdbId != null && imdbId != tmdbId) imdbId];
    if (ids.isEmpty) return const [];
    const domain = 'https://vixsrc.to';
    for (final id in ids) {
      final api = type == 'movie' ? '/api/movie/$id' : '/api/tv/$id/$season/$episode';
      final json = await getJson('$domain$api',
          headers: {'User-Agent': kUserAgent, 'Referer': domain, 'Origin': domain});
      if (json is! Map || json['src'] is! String) continue;
      final src = json['src'] as String;
      final embedUrl = src.startsWith('http') ? src : domain + src;
      final html = await getText(embedUrl,
          headers: {'User-Agent': kUserAgent, 'Referer': domain});
      if (html == null) continue;
      String? m1(RegExp r) =>
          r.firstMatch(html)?.group(1);
      final token = m1(RegExp(r"""token["']\s*:\s*["']([^"']+)""")) ??
          m1(RegExp(r"""token\s*=\s*["']([^"']+)"""));
      final expires = m1(RegExp(r"""expires["']\s*:\s*["']([^"']+)""")) ??
          m1(RegExp(r"""expires\s*=\s*["']([^"']+)"""));
      final playlist = m1(RegExp(r"""url\s*:\s*["']([^"']+)""")) ??
          m1(RegExp(r"""source\s*:\s*["']([^"']+)"""));
      if (token != null && expires != null && playlist != null) {
        final sep = playlist.contains('?') ? '&' : '?';
        return [
          StreamLink(
            url: '$playlist${sep}token=$token&expires=$expires&h=1',
            sourceName: 'VixSrc Multi-Audio',
            quality: 1080,
            isM3U8: true,
            headers: {
              'User-Agent': kUserAgent,
              'Referer': embedUrl,
              'Origin': domain,
            },
          )
        ];
      }
    }
    return const [];
  }

  // ---- 5. VidApi legacy fallback ----
  static Future<List<StreamLink>> _vidapi(String type, String? tmdbId,
      String? imdbId, int season, int episode) async {
    if (tmdbId == null) return const [];
    final tv = type == 'movie' ? '' : '&season=$season&episode=$episode';
    final json = await getJson(
        'https://streamdata.vaplayer.ru/api.php?$tmdbId&type=${type == 'movie' ? 'movie' : 'tv'}$tv',
        headers: {
          'User-Agent': kUserAgent,
          'Referer': 'https://brightpathsignals.com/',
          'Origin': 'https://brightpathsignals.com',
        });
    if (json is! Map) return const [];
    final data = json['data'];
    if (data is! Map || data['stream_urls'] == null) return const [];
    final list = data['stream_urls'];
    final urls = list is List ? list : (list is Map ? list.values.toList() : []);
    final out = <StreamLink>[];
    for (var i = 0; i < urls.length; i++) {
      final u = urls[i];
      if (u is String && (u.contains('.m3u8') || u.contains('.mp4'))) {
        final isHls = !u.contains('.mp4') && !u.contains('.mkv');
        out.add(StreamLink(
          url: u,
          sourceName: 'VidApi ${i + 1}',
          quality: parseQuality(u),
          isM3U8: isHls,
          headers: {'User-Agent': kUserAgent},
        ));
      }
    }
    return out;
  }

  // ---- 6. Internet Archive public-domain fallback ----
  static Future<List<StreamLink>> _archive(String title) async {
    if (title.isEmpty) return const [];
    final json = await getJson(
        'https://archive.org/advancedsearch.php?q=${Uri.encodeComponent(title)}%20AND%20mediatype%3Amovies&fl%5B%5D=identifier&fl%5B%5D=title&rows=5&page=1&output=json');
    if (json is! Map || json['response'] is! Map) return const [];
    final docs = (json['response'] as Map)['docs'];
    if (docs is! List) return const [];
    final out = <StreamLink>[];
    for (final d in docs.whereType<Map<String, dynamic>>().take(3)) {
      final id = d['identifier'];
      if (id is! String) continue;
      final files = await getJson('https://archive.org/metadata/$id');
      if (files is! Map || files['files'] is! List) continue;
      for (final f in (files['files'] as List).whereType<Map<String, dynamic>>()) {
        final name = f['name'] as String? ?? '';
        if (name.endsWith('.mp4') || name.endsWith('.m4v')) {
          out.add(StreamLink(
            url: 'https://archive.org/download/$id/${Uri.encodeComponent(name)}',
            sourceName: 'Internet Archive',
            quality: parseQuality(name),
            headers: {'User-Agent': kUserAgent},
          ));
          break;
        }
      }
    }
    return out;
  }
}
