import 'dart:convert';

import 'models.dart';
import 'http.dart';

/// Native port of the yoturkish source (Turkish series + episodes).
class YoturkishProvider {
  static const _base = 'https://yoturkish.to';
  static const _ua = kUserAgent;
  static const _headers = {
    'User-Agent': _ua,
    'Accept': 'text/html',
    'Referer': '$_base/',
  };

  static final _posterRe = RegExp(
      r'<a\s+[^>]*href="([^"]+)"\s+title="([^"]+)"\s+class="poster">[\s\S]*?<img[^>]+src="([^"]+)"',
      caseSensitive: false);
  static final _episodeRe = RegExp(
      r'<a\s+class="episod"\s+href="([^"]+)">([\s\S]*?)<\/a>',
      caseSensitive: false);

  Future<List<MediaItem>> home() async {
    final html = await getText('$_base/home/', headers: _headers);
    if (html == null) return const [];
    return _parseItems(html);
  }

  Future<List<MediaItem>> category(String kind, int page) async {
    final url = kind == 'new'
        ? '$_base/episodes/page/$page/'
        : '$_base/series/';
    final html = await getText(url, headers: _headers);
    if (html == null) return const [];
    return _parseItems(html);
  }

  Future<List<MediaItem>> search(String q) async {
    final html = await getText('$_base/?s=${Uri.encodeComponent(q)}', headers: _headers);
    if (html == null) return const [];
    return _parseItems(html);
  }

  List<MediaItem> _parseItems(String html) {
    final out = <MediaItem>[];
    for (final m in _posterRe.allMatches(html).take(30)) {
      final title = m.group(2)!.replaceAll('&#8211;', '-').trim();
      var href = m.group(1)!;
      var img = m.group(3)!;
      if (href.startsWith('/')) href = _base + href;
      if (img.startsWith('//')) img = 'https:$img';
      out.add(MediaItem(
        id: href,
        type: 'series',
        title: title,
        posterUrl: img,
        source: 'yoturkish',
      ));
    }
    return out;
  }

  /// Details: title, poster, description, episodes.
  Future<MediaItem?> details(String url) async {
    final html = await getText(url, headers: _headers);
    if (html == null) return null;
    final titleMatch = RegExp(r'<h1[^>]*>([\s\S]*?)</h1>').firstMatch(html);
    final posterMatch = RegExp(r'class="poster"[\s\S]*?<img[^>]+src="([^"]+)"')
        .firstMatch(html);
    final descMatch = RegExp(r'<div class="entry-content">([\s\S]*?)</div>')
        .firstMatch(html);
    final episodes = <EpisodeInfo>[];
    for (final m in _episodeRe.allMatches(html)) {
      final href = m.group(1)!;
      final label = m.group(2)!.replaceAll(RegExp(r'<[^>]+>'), '').trim();
      final sm = RegExp(r'Season\s*(\d+)', caseSensitive: false).firstMatch(label);
      final em = RegExp(r'Episode\s*(\d+)', caseSensitive: false).firstMatch(label);
      episodes.add(EpisodeInfo(
        season: sm != null ? int.parse(sm.group(1)!) : 1,
        episode: em != null ? int.parse(em.group(1)!) : episodes.length + 1,
        title: label,
        // The episode page URL rides in `released` so the resolver can use it.
        released: href.startsWith('/') ? _base + href : href,
      ));
    }
    return MediaItem(
      id: url,
      type: 'series',
      title: _strip(titleMatch?.group(1) ?? 'Turkish Series'),
      posterUrl: _abs(posterMatch?.group(1)),
      description: _strip(descMatch?.group(1) ?? ''),
      episodes: episodes,
      source: 'yoturkish',
      // episode page urls encoded into tmdbId slot is wrong; store separately:
    );
  }

  /// Episode page URLs in the same order as [details] episodes.
  static List<String> episodeUrls(String html) =>
      _episodeRe.allMatches(html).map((m) => m.group(1)!).toList();

  /// Resolve the playable HLS for an episode page URL.
  Future<List<StreamLink>> resolveEpisode(String episodeUrl) async {
    final html = await getText(episodeUrl, headers: _headers);
    if (html == null) return const [];
    final tokens = RegExp(r'data-s\d+="([^"]+)"')
        .allMatches(html)
        .map((m) => m.group(1)!)
        .toList();
    if (tokens.isEmpty) return const [];
    final decoded = _decodeDataS(tokens.join('|'));
    final urls = RegExp(r'src="([^"]+)"').allMatches(decoded).map((m) => m.group(1)!);
    final out = <StreamLink>[];
    for (final url in urls) {
      if (!url.startsWith('http')) continue;
      if (url.contains('engifuosi')) {
        final master = await _resolveEngifuosi(url);
        out.addAll(master);
      } else if (url.contains('.m3u8') || url.contains('.mp4')) {
        out.add(StreamLink(
          url: url,
          sourceName: 'Yoturkish',
          quality: parseQuality(url),
          isM3U8: url.contains('.m3u8'),
          headers: {'User-Agent': _ua, 'Referer': '$_base/'},
        ));
      }
    }
    return out;
  }

  Future<List<StreamLink>> _resolveEngifuosi(String url) async {
    final html = await getText(url,
        headers: {'User-Agent': _ua, 'Referer': '$_base/'});
    if (html == null) return const [];
    final m3u8 = _unpackDeanEdwards(html);
    if (m3u8 == null) return const [];
    final out = <StreamLink>[
      StreamLink(
        url: m3u8,
        sourceName: 'Yoturkish',
        quality: 1080,
        isM3U8: true,
        headers: {'User-Agent': _ua, 'Referer': 'https://engifuosi.com/'},
      )
    ];
    // Direct renditions from the master URL pattern.
    final rm = RegExp(
            r'^(https?:\/\/[^\/]+\/hls2\/[^\/]+\/[^\/]+\/)([^\/]+)_,([^.]+)\.urlset\/master\.m3u8(\?.*)?$')
        .firstMatch(m3u8);
    if (rm != null) {
      final base = rm.group(1)!, slug = rm.group(2)!, tags = rm.group(3)!, q = rm.group(4) ?? '';
      for (final t in tags.split(',')) {
        final quality = t == 'x' ? 1080 : t == 'h' ? 720 : t == 'n' ? 480 : 0;
        out.add(StreamLink(
          url: '$base${slug}_$t/index-v1-a1.m3u8$q',
          sourceName: 'Yoturkish ${quality}p',
          quality: quality,
          isM3U8: true,
          headers: {'User-Agent': _ua, 'Referer': 'https://engifuosi.com/'},
        ));
      }
    }
    return out;
  }

  /// decodeDataS: join, strip '|', base64-decode, reverse, shift -5, XOR key.
  static String _decodeDataS(String joined) {
    var s = joined.replaceAll('|', '');
    List<int> bytes;
    try {
      bytes = base64.decode(s);
    } catch (_) {
      return s;
    }
    final reversed = bytes.reversed.toList();
    const key = [86, 110, 51, 72, 106, 87, 56, 102];
    final out = <int>[];
    for (var i = 0; i < reversed.length; i++) {
      var c = (reversed[i] - 5) % 256;
      if (c < 0) c += 256;
      out.add(c ^ key[i % key.length]);
    }
    return String.fromCharCodes(out);
  }

  /// Dean Edwards p/a/c/k/e/d unpacker.
  static String? _unpackDeanEdwards(String html) {
    final m = RegExp(r"}\s*\('(.*)',\s*(.*?),\s*(\d+),\s*'(.*?)'\.split\('\|'\)")
        .firstMatch(html);
    if (m == null) {
      final direct = RegExp(r"""(https?://[^"'\s]+\.m3u8[^"'\s]*)""").firstMatch(html);
      return direct?.group(1);
    }
    final payload = m.group(1)!;
    final radixStr = m.group(2)!.trim();
    final radix = int.tryParse(radixStr) ??
        (radixStr.contains('62') ? 62 : 36);
    final symtab = m.group(4)!.split('|');
    var result = payload.replaceAllMapped(RegExp(r'\b[a-zA-Z0-9_]+\b'), (w) {
      final word = w.group(0)!;
      final idx = int.tryParse(word, radix: radix);
      if (idx != null && idx < symtab.length && symtab[idx].isNotEmpty) {
        return symtab[idx];
      }
      return word;
    });
    final url = RegExp(r"""(https?://[^"'\s]+\.m3u8[^"'\s]*)""").firstMatch(result);
    return url?.group(1);
  }

  static String _strip(String s) => s
      .replaceAll(RegExp(r'<[^>]+>'), '')
      .replaceAll('&nbsp;', ' ')
      .replaceAll('&amp;', '&')
      .trim();

  static String? _abs(String? u) {
    if (u == null) return null;
    if (u.startsWith('//')) return 'https:$u';
    if (u.startsWith('/')) return _base + u;
    return u;
  }
}
