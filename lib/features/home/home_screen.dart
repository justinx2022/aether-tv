import 'dart:convert';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../app/router.dart';
import '../../app/theme.dart';
import '../../core/sources/models.dart';
import '../../core/sources/repository.dart';
import '../../core/storage/store.dart';
import '../focus/tv_focusable.dart';

final homeRowsProvider = FutureProvider<List<HomeRow>>((ref) async {
  final repo = ref.watch(repoProvider);
  // Seed the UI from the on-disk cache first (instant paint), then refresh
  // from the network in the background.
  final prefs = await SharedPreferences.getInstance();
  final raw = prefs.getString('aether.homeCache');
  if (raw != null) {
    try {
      final list = (jsonDecode(raw) as List).map((r) {
        return HomeRow(
          r['title'] as String,
          ((r['items'] as List))
              .map((m) => MediaItem.fromCacheJson((m as Map).cast<String, dynamic>()))
              .toList(),
        );
      }).where((r) => r.items.isNotEmpty).toList();
      if (list.isNotEmpty) {
        repo.homeRows().then((fresh) {
          if (fresh.isNotEmpty) {
            prefs.setString('aether.homeCache', _encodeRows(fresh));
          }
        });
        return list;
      }
    } catch (_) {}
  }
  final rows = await repo.homeRows();
  if (rows.isNotEmpty) {
    await prefs.setString('aether.homeCache', _encodeRows(rows));
  }
  return rows;
});

String _encodeRows(List<HomeRow> rows) => jsonEncode([
      for (final r in rows)
        {
          'title': r.title,
          'items': [for (final i in r.items) i.toCacheJson()],
        }
    ]);

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rowsAsync = ref.watch(homeRowsProvider);
    return Scaffold(
      backgroundColor: TvTheme.bg,
      body: rowsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator(color: TvTheme.accent)),
        error: (e, _) => _ErrorView(onRetry: () => ref.invalidate(homeRowsProvider)),
        data: (rows) => _HomeBody(rows: rows),
      ),
    );
  }
}

class _ErrorView extends StatelessWidget {
  final VoidCallback onRetry;
  const _ErrorView({required this.onRetry});
  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.wifi_off, color: TvTheme.textDim, size: 48),
          const SizedBox(height: 16),
          const Text('Could not reach Aether sources',
              style: TextStyle(color: TvTheme.text, fontSize: 20)),
          const SizedBox(height: 20),
          TvFocusable(
            autofocus: true,
            onSelect: onRetry,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 12),
              decoration: BoxDecoration(
                color: TvTheme.accent,
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Text('Retry', style: TextStyle(color: Colors.white, fontSize: 18)),
            ),
          ),
        ],
      ),
    );
  }
}

class _HomeBody extends StatelessWidget {
  final List<HomeRow> rows;
  const _HomeBody({required this.rows});

  @override
  Widget build(BuildContext context) {
    final history = Store.history()
        .map((e) => _HistoryEntry.fromMap(e))
        .where((e) => e.positionMs > 30000)
        .toList();
    final library = Store.library();
    final hero = rows.isNotEmpty && rows.first.items.isNotEmpty
        ? rows.first.items.first
        : null;

    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(child: _TopNav()),
        if (hero != null) SliverToBoxAdapter(child: _HeroBillboard(item: hero)),
        if (history.isNotEmpty)
          SliverToBoxAdapter(
            child: _Row(
              title: 'Continue Watching',
              height: 210,
              items: [for (final e in history.take(12)) _ContinueCard(entry: e)],
            ),
          ),
        if (library.isNotEmpty)
          SliverToBoxAdapter(
            child: _Row(
              title: 'My List',
              height: 280,
              items: [for (final i in library.take(20)) _PosterCard(item: i)],
            ),
          ),
        for (final row in rows)
          SliverToBoxAdapter(
            child: _Row(
              title: row.title,
              height: 280,
              items: [for (final i in row.items) _PosterCard(item: i)],
            ),
          ),
        const SliverToBoxAdapter(child: SizedBox(height: 40)),
      ],
    );
  }
}

class _HistoryEntry {
  final MediaItem item;
  final EpisodeInfo? episode;
  final int positionMs;
  final int durationMs;
  _HistoryEntry.fromMap(Map<String, dynamic> m)
      : item = MediaItem(
          id: m['id'] as String? ?? '',
          type: m['type'] as String? ?? 'movie',
          title: m['title'] as String? ?? '',
          posterUrl: m['posterUrl'] as String?,
          backdropUrl: m['backdropUrl'] as String?,
          tmdbId: m['tmdbId'] as String?,
          source: m['source'] as String? ?? 'cinemeta',
        ),
        episode = (m['season'] != null && m['episode'] != null)
            ? EpisodeInfo(
                season: (m['season'] as num).toInt(),
                episode: (m['episode'] as num).toInt(),
                title: m['episodeTitle'] as String?,
              )
            : null,
        positionMs = (m['positionMs'] as num?)?.toInt() ?? 0,
        durationMs = (m['durationMs'] as num?)?.toInt() ?? 0;
}

class _TopNav extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(48, 28, 48, 8),
      child: Row(
        children: [
          const Text('AETHER',
              style: TextStyle(
                  color: TvTheme.accent,
                  fontSize: 26,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 6)),
          const Spacer(),
          TvFocusable(
            onSelect: () => context.push(Routes.explore),
            child: const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Row(children: [
                Icon(Icons.explore, color: TvTheme.text, size: 24),
                SizedBox(width: 8),
                Text('Explore', style: TextStyle(color: TvTheme.text, fontSize: 17)),
              ]),
            ),
          ),
          const SizedBox(width: 20),
          TvFocusable(
            onSelect: () => context.push(Routes.search),
            child: const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Row(children: [
                Icon(Icons.search, color: TvTheme.text, size: 24),
                SizedBox(width: 8),
                Text('Search', style: TextStyle(color: TvTheme.text, fontSize: 17)),
              ]),
            ),
          ),
          const SizedBox(width: 20),
          TvFocusable(
            onSelect: () => context.push(Routes.settings),
            child: const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Row(children: [
                Icon(Icons.settings, color: TvTheme.text, size: 24),
                SizedBox(width: 8),
                Text('Settings', style: TextStyle(color: TvTheme.text, fontSize: 17)),
              ]),
            ),
          ),
        ],
      ),
    );
  }
}

class _HeroBillboard extends StatelessWidget {
  final MediaItem item;
  const _HeroBillboard({required this.item});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(48, 12, 48, 8),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: SizedBox(
          height: 380,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (item.backdropUrl != null)
                CachedNetworkImage(
                  imageUrl: item.backdropUrl!,
                  fit: BoxFit.cover,
                  errorWidget: (_, __, ___) => Container(color: TvTheme.surface),
                )
              else
                Container(color: TvTheme.surface),
              Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.centerLeft,
                    end: Alignment.centerRight,
                    colors: [
                      TvTheme.bg.withValues(alpha: 0.92),
                      TvTheme.bg.withValues(alpha: 0.0)
                    ],
                    stops: const [0.35, 0.85],
                  ),
                ),
              ),
              Positioned(
                left: 36,
                bottom: 44,
                width: 560,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(item.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 44,
                            fontWeight: FontWeight.w800)),
                    const SizedBox(height: 10),
                    Row(children: [
                      if (item.rating != null)
                        Text('★ ${item.rating}',
                            style: const TextStyle(color: Colors.amber, fontSize: 17)),
                      if (item.rating != null && item.year != null)
                        const SizedBox(width: 14),
                      if (item.year != null)
                        Text(item.year!,
                            style: const TextStyle(color: TvTheme.textDim, fontSize: 17)),
                    ]),
                    if (item.description != null) ...[
                      const SizedBox(height: 10),
                      Text(item.description!,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: TvTheme.textDim, fontSize: 15)),
                    ],
                    const SizedBox(height: 22),
                    Row(children: [
                      TvFocusable(
                        autofocus: true,
                        onSelect: () => context.push(Routes.details, extra: item),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 30, vertical: 12),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Row(children: [
                            Icon(Icons.play_arrow, color: Colors.black, size: 28),
                            SizedBox(width: 6),
                            Text('Play',
                                style: TextStyle(
                                    color: Colors.black,
                                    fontSize: 19,
                                    fontWeight: FontWeight.w700)),
                          ]),
                        ),
                      ),
                      const SizedBox(width: 16),
                      TvFocusable(
                        onSelect: () => context.push(Routes.details, extra: item),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 12),
                          decoration: BoxDecoration(
                            color: TvTheme.surfaceHi,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Row(children: [
                            Icon(Icons.info_outline, color: Colors.white, size: 24),
                            SizedBox(width: 8),
                            Text('More Info',
                                style: TextStyle(color: Colors.white, fontSize: 18)),
                          ]),
                        ),
                      ),
                    ]),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  final String title;
  final double height;
  final List<Widget> items;
  const _Row({required this.title, required this.height, required this.items});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(48, 0, 48, 10),
            child: Text(title,
                style: const TextStyle(
                    color: TvTheme.text, fontSize: 21, fontWeight: FontWeight.w700)),
          ),
          SizedBox(
            height: height,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 48),
              children: [
                for (final w in items)
                  Padding(padding: const EdgeInsets.only(right: 14), child: w),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PosterCard extends StatelessWidget {
  final MediaItem item;
  const _PosterCard({required this.item});

  @override
  Widget build(BuildContext context) {
    return TvFocusable(
      onSelect: () => context.push(Routes.details, extra: item),
      borderRadius: 10,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: SizedBox(
          width: 190,
          height: 280,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (item.posterUrl != null)
                CachedNetworkImage(
                  imageUrl: item.posterUrl!,
                  fit: BoxFit.cover,
                  placeholder: (_, __) => Container(color: TvTheme.surface),
                  errorWidget: (_, __, ___) => _PosterFallback(item: item),
                )
              else
                _PosterFallback(item: item),
              // Always-visible title strip so cards are never blank.
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: Container(
                  padding: const EdgeInsets.fromLTRB(10, 22, 10, 8),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.bottomCenter,
                      end: Alignment.topCenter,
                      colors: [
                        Colors.black.withValues(alpha: 0.85),
                        Colors.transparent
                      ],
                      stops: const [0.0, 0.8],
                    ),
                  ),
                  child: Text(item.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13,
                          fontWeight: FontWeight.w600)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Fallback shown when a poster is missing or fails to load — never blank.
class _PosterFallback extends StatelessWidget {
  final MediaItem item;
  const _PosterFallback({required this.item});

  @override
  Widget build(BuildContext context) {
    return Container(
      color: TvTheme.surface,
      padding: const EdgeInsets.all(12),
      alignment: Alignment.center,
      child: Text(item.title,
          textAlign: TextAlign.center,
          maxLines: 4,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
              color: TvTheme.text,
              fontSize: 15,
              fontWeight: FontWeight.w600)),
    );
  }
}

class _ContinueCard extends StatelessWidget {
  final _HistoryEntry entry;
  const _ContinueCard({required this.entry});

  @override
  Widget build(BuildContext context) {
    final progress = entry.durationMs > 0
        ? (entry.positionMs / entry.durationMs).clamp(0.0, 1.0)
        : 0.0;
    return TvFocusable(
      onSelect: () => context.push(Routes.details, extra: entry.item),
      borderRadius: 10,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: SizedBox(
          width: 330,
          height: 190,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (entry.item.backdropUrl != null)
                CachedNetworkImage(
                  imageUrl: entry.item.backdropUrl!,
                  fit: BoxFit.cover,
                  errorWidget: (_, __, ___) => Container(color: TvTheme.surface),
                )
              else if (entry.item.posterUrl != null)
                CachedNetworkImage(
                  imageUrl: entry.item.posterUrl!,
                  fit: BoxFit.cover,
                  errorWidget: (_, __, ___) => Container(color: TvTheme.surface),
                )
              else
                Container(color: TvTheme.surface),
              Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.bottomCenter,
                    end: Alignment.topCenter,
                    colors: [
                      Colors.black.withValues(alpha: 0.85),
                      Colors.transparent
                    ],
                    stops: const [0.0, 0.55],
                  ),
                ),
              ),
              Positioned(
                left: 14,
                right: 14,
                bottom: 12,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(entry.item.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 17,
                            fontWeight: FontWeight.w600)),
                    if (entry.episode != null)
                      Text(entry.episode!.code,
                          style: const TextStyle(color: TvTheme.textDim, fontSize: 13)),
                    const SizedBox(height: 8),
                    LinearProgressIndicator(
                      value: progress,
                      minHeight: 4,
                      backgroundColor: Colors.white24,
                      valueColor: const AlwaysStoppedAnimation(TvTheme.accent),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
