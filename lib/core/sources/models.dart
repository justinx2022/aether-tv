/// Core models shared by all native source providers.
library;

class EpisodeInfo {
  final int season;
  final int episode;
  final String? title;
  final String? thumbnail;
  final String? overview;
  final String? released;

  const EpisodeInfo({
    required this.season,
    required this.episode,
    this.title,
    this.thumbnail,
    this.overview,
    this.released,
  });

  String get code => 'S${season.toString().padLeft(2, '0')}E${episode.toString().padLeft(2, '0')}';

  factory EpisodeInfo.fromJson(Map<String, dynamic> j) => EpisodeInfo(
        season: (j['season'] as num?)?.toInt() ?? 0,
        episode: (j['episode'] as num?)?.toInt() ?? 0,
        title: j['title'] as String?,
        thumbnail: j['thumbnail'] as String?,
        overview: j['overview'] as String?,
        released: j['released'] as String?,
      );
}

class MediaItem {
  final String id; // imdb id (tt...) or provider slug
  final String type; // 'movie' | 'series'
  final String title;
  final String? posterUrl;
  final String? backdropUrl;
  final String? logoUrl;
  final String? description;
  final String? year;
  final String? rating;
  final String? tmdbId;
  final List<EpisodeInfo> episodes;
  final List<String> cast;
  final String source; // provider that produced this item

  const MediaItem({
    required this.id,
    required this.type,
    required this.title,
    this.posterUrl,
    this.backdropUrl,
    this.logoUrl,
    this.description,
    this.year,
    this.rating,
    this.tmdbId,
    this.episodes = const [],
    this.cast = const [],
    this.source = 'cinemeta',
  });

  bool get isSeries => type == 'series';

  Map<String, dynamic> toCacheJson() => {
        'id': id,
        'type': type,
        'title': title,
        'posterUrl': posterUrl,
        'backdropUrl': backdropUrl,
        'logoUrl': logoUrl,
        'description': description,
        'year': year,
        'rating': rating,
        'tmdbId': tmdbId,
        'source': source,
      };

  factory MediaItem.fromCacheJson(Map<String, dynamic> j) => MediaItem(
        id: j['id'] as String? ?? '',
        type: j['type'] as String? ?? 'movie',
        title: j['title'] as String? ?? '',
        posterUrl: j['posterUrl'] as String?,
        backdropUrl: j['backdropUrl'] as String?,
        logoUrl: j['logoUrl'] as String?,
        description: j['description'] as String?,
        year: j['year'] as String?,
        rating: j['rating'] as String?,
        tmdbId: j['tmdbId'] as String?,
        source: j['source'] as String? ?? 'cinemeta',
      );
}

class StreamLink {
  final String url;
  final String sourceName;
  final int quality; // 0 unknown, 480/720/1080/2160
  final bool isM3U8;
  final Map<String, String> headers;

  const StreamLink({
    required this.url,
    required this.sourceName,
    this.quality = 0,
    this.isM3U8 = false,
    this.headers = const {},
  });

  String get qualityLabel =>
      quality >= 2160 ? '4K' : quality > 0 ? '${quality}p' : 'Auto';
}

class HomeRow {
  final String title;
  final List<MediaItem> items;
  const HomeRow(this.title, this.items);
}
