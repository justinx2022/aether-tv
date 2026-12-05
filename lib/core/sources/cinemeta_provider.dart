import 'models.dart';
import 'http.dart';

/// Native port of dev.justin.catalogue metadata layer (Cinemeta + TMDB fallback).
class CinemetaProvider {
  static const _catalogBase = 'https://cinemeta-catalogs.strem.io/top/catalog';
  static const _metaBase = 'https://v3-cinemeta.strem.io';
  static const _tmdbKey = '4e44d9029b1270a757cddc766a1bcb63';

  MediaItem _fromMetaEntry(Map<String, dynamic> m, String type) {
    return MediaItem(
      id: m['imdb_id'] as String? ?? m['id'] as String? ?? '',
      type: type,
      title: m['name'] as String? ?? '',
      posterUrl: m['poster'] as String?,
      backdropUrl: m['background'] as String?,
      logoUrl: m['logo'] as String?,
      year: m['releaseInfo'] as String?,
      rating: m['imdbRating'] as String?,
      description: m['description'] as String?,
    );
  }

  /// Paged genre catalogue for the Explore screen.
  Future<List<MediaItem>> catalog(String type, String genre, int skip) async {
    final genreSeg = genre.isEmpty ? '' : '/genre=${Uri.encodeComponent(genre)}';
    final skipSeg = skip > 0 ? '/skip=$skip' : '';
    final url = '$_catalogBase/$type/top$genreSeg$skipSeg.json';
    final json = await getJson(url);
    final metas = (json is Map && json['metas'] is List)
        ? (json['metas'] as List).whereType<Map<String, dynamic>>().toList()
        : <Map<String, dynamic>>[];
    return metas.map((m) => _fromMetaEntry(m, type)).toList();
  }

  /// Home rows: Trending Movies / Series + genre rows, fetched in parallel.
  Future<List<HomeRow>> homeRows() async {
    final defs = [
      ('Trending Movies', 'movie', 'top', ''),
      ('Trending Series', 'series', 'top', ''),
      ('Action Movies', 'movie', 'top', 'Action'),
      ('Sci-Fi Movies', 'movie', 'top', 'Sci-Fi'),
      ('Comedy Series', 'series', 'top', 'Comedy'),
    ];
    final results = await Future.wait(defs.map((d) async {
      final genreSeg = d.$4.isEmpty ? '' : '/genre=${Uri.encodeComponent(d.$4)}';
      final url = '$_catalogBase/${d.$2}/${d.$3}$genreSeg.json';
      final json = await getJson(url);
      final metas = (json is Map && json['metas'] is List)
          ? (json['metas'] as List).whereType<Map<String, dynamic>>().toList()
          : <Map<String, dynamic>>[];
      return HomeRow(
          d.$1, metas.take(24).map((m) => _fromMetaEntry(m, d.$2)).toList());
    }));
    return results.where((r) => r.items.isNotEmpty).toList();
  }

  /// Search Cinemeta movies+series in parallel, merged.
  Future<List<MediaItem>> search(String q) async {
    final enc = Uri.encodeComponent(q);
    final results = await Future.wait([
      getJson('$_metaBase/catalog/movie/top/search=$enc.json'),
      getJson('$_metaBase/catalog/series/top/search=$enc.json'),
    ]);
    final out = <MediaItem>[];
    for (var i = 0; i < results.length; i++) {
      final json = results[i];
      if (json is Map && json['metas'] is List) {
        final type = i == 0 ? 'movie' : 'series';
        out.addAll((json['metas'] as List)
            .whereType<Map<String, dynamic>>()
            .take(20)
            .map((m) => _fromMetaEntry(m, type)));
      }
    }
    return out;
  }

  /// Full metadata (episodes for series). Falls back to TMDB search for the
  /// tmdb id when Cinemeta doesn't include one.
  Future<MediaItem?> details(String id, String type) async {
    final json = await getJson('$_metaBase/meta/$type/$id.json');
    if (json is! Map || json['meta'] is! Map) return null;
    final m = (json['meta'] as Map).cast<String, dynamic>();
    var tmdbId = m['moviedb_id']?.toString();
    if (tmdbId == null || tmdbId.isEmpty) {
      tmdbId = await _tmdbLookup(m['name'] as String? ?? '');
    }
    final episodes = <EpisodeInfo>[];
    if (m['videos'] is List) {
      for (final v in (m['videos'] as List).whereType<Map<String, dynamic>>()) {
        final season = (v['season'] as num?)?.toInt() ?? 0;
        final episode = (v['episode'] as num?)?.toInt() ?? 0;
        if (season <= 0 || episode <= 0) continue;
        episodes.add(EpisodeInfo(
          season: season,
          episode: episode,
          title: v['title'] as String? ?? v['name'] as String?,
          thumbnail: v['thumbnail'] as String?,
          overview: v['overview'] as String?,
          released: v['released'] as String?,
        ));
      }
    }
    episodes.sort((a, b) {
      final c = a.season.compareTo(b.season);
      return c != 0 ? c : a.episode.compareTo(b.episode);
    });
    return MediaItem(
      id: m['id'] as String? ?? id,
      type: type,
      title: m['name'] as String? ?? '',
      posterUrl: m['poster'] as String?,
      backdropUrl: m['background'] as String?,
      logoUrl: m['logo'] as String?,
      description: m['description'] as String?,
      year: m['releaseInfo'] as String?,
      rating: m['imdbRating'] as String?,
      tmdbId: tmdbId,
      episodes: episodes,
      cast: (m['cast'] as List?)?.whereType<String>().take(8).toList() ?? const [],
    );
  }

  Future<String?> _tmdbLookup(String title) async {
    if (title.isEmpty) return null;
    final json = await getJson(
        'https://api.themoviedb.org/3/search/multi?api_key=$_tmdbKey&query=${Uri.encodeComponent(title)}');
    if (json is Map && json['results'] is List) {
      final list = json['results'] as List;
      if (list.isNotEmpty && list.first is Map) {
        return (list.first as Map)['id']?.toString();
      }
    }
    return null;
  }
}
