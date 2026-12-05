/// Content model shared by home rows, search and the player.
import 'package:flutter_riverpod/flutter_riverpod.dart';

class MediaItem {
  const MediaItem({
    required this.id,
    required this.title,
    this.posterUrl,
    this.backdropUrl,
    this.year,
    this.type = MediaType.movie,
  });

  final String id;
  final String title;
  final String? posterUrl;
  final String? backdropUrl;
  final int? year;
  final MediaType type;
}

enum MediaType { movie, series }

/// A single resolvable play link produced by any source.
class ResolvedStream {
  const ResolvedStream({
    required this.url,
    required this.sourceName,
    this.quality,
    this.headers = const {},
  });

  final String url;
  final String sourceName;
  final String? quality;
  final Map<String, String> headers;
}

/// One row on the home screen.
class HomeRow {
  const HomeRow({required this.title, required this.items});
  final String title;
  final List<MediaItem> items;
}

/// Contract every merged source backend implements. The UI only ever talks
/// to this interface - adding a new source never touches a widget.
abstract class ContentRepository {
  /// Home screen rows (trending, continue watching, by genre, ...).
  Future<List<HomeRow>> homeRows();

  /// Search across all merged sources.
  Future<List<MediaItem>> search(String query);

  /// Resolve playable streams for an item, best-first.
  Future<List<ResolvedStream>> resolveStreams(MediaItem item);
}

/// Placeholder repo until the merged Aether sources are wired in.
/// The UI never changes when the real one lands - only this class swaps.
class DemoRepository implements ContentRepository {
  @override
  Future<List<HomeRow>> homeRows() async {
    MediaItem m(String t, int i) => MediaItem(
        id: 'demo-$i', title: t, year: 2020 + (i % 5), type: MediaType.movie);
    return [
      HomeRow(
          title: 'Trending now',
          items: List.generate(10, (i) => m('Trending $i', i))),
      HomeRow(
          title: 'Popular movies',
          items: List.generate(10, (i) => m('Movie $i', 10 + i))),
    ];
  }

  @override
  Future<List<MediaItem>> search(String query) async =>
      [MediaItem(id: 'q1', title: '"$query" result', type: MediaType.movie)];

  @override
  Future<List<ResolvedStream>> resolveStreams(MediaItem item) async => [
        const ResolvedStream(
            url: 'https://example.com/demo.mp4',
            sourceName: 'Demo',
            quality: '1080p'),
      ];
}

final contentRepoProvider =
    Provider<ContentRepository>((ref) => DemoRepository());
