import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme.dart';
import '../../core/sources/models.dart';
import '../../core/storage/store.dart';
import '../../app/router.dart';
import '../../core/sources/repository.dart';
import '../focus/tv_focusable.dart';
import '../player/player_screen.dart';

class DetailsScreen extends ConsumerStatefulWidget {
  final MediaItem item;
  const DetailsScreen({super.key, required this.item});

  @override
  ConsumerState<DetailsScreen> createState() => _DetailsScreenState();
}

class _DetailsScreenState extends ConsumerState<DetailsScreen> {
  MediaItem? _full;
  bool _resolving = false;
  String? _error;
  bool _inList = false;
  int _selectedSeason = 1;

  @override
  void initState() {
    super.initState();
    _inList = Store.inLibrary(widget.item.id);
    _load();
  }

  Future<void> _load() async {
    final repo = ref.read(repoProvider);
    final full = await repo.details(widget.item);
    if (!mounted) return;
    setState(() {
      _full = full ?? widget.item;
      if (_full!.episodes.isNotEmpty) {
        _selectedSeason = _full!.episodes.first.season;
      }
    });
  }

  MediaItem get item => _full ?? widget.item;

  Future<void> _play(EpisodeInfo? episode) async {
    if (_resolving) return;
    setState(() {
      _resolving = true;
      _error = null;
    });
    final repo = ref.read(repoProvider);
    final lateCtl = StreamController<List<StreamLink>>.broadcast();
    final sentUrls = <String>{};
    // Open the player IMMEDIATELY — streams stream into it as each source
    // resolves, so playback starts the instant the first link is ready.
    context.push(
      Routes.player,
      extra: PlayerArgs(
          item: item,
          streams: const [],
          episode: episode,
          lateLinks: lateCtl.stream),
    );
    try {
      final streams = await repo.resolveStreamsLive(item, episode: episode,
          onFirst: (first) {
        sentUrls.addAll(first.map((l) => l.url));
        if (!lateCtl.isClosed) lateCtl.add(first);
      });
      final rest = streams.where((l) => !sentUrls.contains(l.url)).toList();
      if (!lateCtl.isClosed) {
        if (rest.isNotEmpty) lateCtl.add(rest);
        lateCtl.close();
      }
    } catch (e) {
      // Player shows its no-streams dead end when the channel closes empty.
      if (!lateCtl.isClosed) lateCtl.close();
    } finally {
      if (mounted && _resolving) setState(() => _resolving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final episodes = item.episodes;
    final seasons = episodes.map((e) => e.season).toSet().toList()..sort();
    final seasonEpisodes =
        episodes.where((e) => e.season == _selectedSeason).toList();

    return Scaffold(
      backgroundColor: TvTheme.bg,
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(child: _Backdrop(item: item)),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(48, 24, 48, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(item.title,
                                style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 36,
                                    fontWeight: FontWeight.w800)),
                            const SizedBox(height: 8),
                            Row(children: [
                              if (item.rating != null)
                                Text('★ ${item.rating}',
                                    style: const TextStyle(
                                        color: Colors.amber, fontSize: 16)),
                              if (item.rating != null && item.year != null)
                                const SizedBox(width: 14),
                              if (item.year != null)
                                Text(item.year!,
                                    style: const TextStyle(
                                        color: TvTheme.textDim, fontSize: 16)),
                              const SizedBox(width: 14),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 2),
                                decoration: BoxDecoration(
                                  border: Border.all(color: TvTheme.textDim),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: Text(
                                    item.isSeries ? 'SERIES' : 'MOVIE',
                                    style: const TextStyle(
                                        color: TvTheme.textDim, fontSize: 12)),
                              ),
                            ]),
                            if (item.description != null) ...[
                              const SizedBox(height: 14),
                              ConstrainedBox(
                                constraints: const BoxConstraints(maxWidth: 900),
                                child: Text(item.description!,
                                    style: const TextStyle(
                                        color: TvTheme.textDim, fontSize: 15, height: 1.4)),
                              ),
                            ],
                            if (item.cast.isNotEmpty) ...[
                              const SizedBox(height: 10),
                              Text('Cast: ${item.cast.join(', ')}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      color: TvTheme.textDim, fontSize: 14)),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  _error != null
                      ? Text(_error!,
                          style: const TextStyle(color: Colors.redAccent, fontSize: 15))
                      : const SizedBox.shrink(),
                  const SizedBox(height: 8),
                  Row(children: [
                    TvFocusable(
                      autofocus: true,
                      onSelect: () => _play(null),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 34, vertical: 13),
                        decoration: BoxDecoration(
                          color: _resolving ? TvTheme.surfaceHi : TvTheme.accent,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(children: [
                          if (_resolving)
                            const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                    strokeWidth: 2, color: Colors.white))
                          else
                            const Icon(Icons.play_arrow,
                                color: Colors.white, size: 28),
                          const SizedBox(width: 8),
                          Text(
                            _resolving
                                ? 'Finding streams…'
                                : item.isSeries
                                    ? 'Play S01E01'
                                    : 'Play',
                            style: const TextStyle(
                                color: Colors.white,
                                fontSize: 19,
                                fontWeight: FontWeight.w700),
                          ),
                        ]),
                      ),
                    ),
                    const SizedBox(width: 16),
                    TvFocusable(
                      onSelect: () async {
                        await Store.toggleLibrary(item);
                        setState(() => _inList = Store.inLibrary(item.id));
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 24, vertical: 13),
                        decoration: BoxDecoration(
                          color: TvTheme.surfaceHi,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(children: [
                          Icon(
                            _inList ? Icons.check : Icons.add,
                            color: Colors.white,
                            size: 24,
                          ),
                          const SizedBox(width: 8),
                          Text(_inList ? 'In My List' : 'My List',
                              style: const TextStyle(
                                  color: Colors.white, fontSize: 17)),
                        ]),
                      ),
                    ),
                  ]),
                  const SizedBox(height: 32),
                ],
              ),
            ),
          ),
          if (item.isSeries && seasons.isNotEmpty)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(48, 0, 48, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Episodes',
                        style: TextStyle(
                            color: TvTheme.text,
                            fontSize: 24,
                            fontWeight: FontWeight.w700)),
                    const SizedBox(height: 12),
                    SizedBox(
                      height: 56,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        children: [
                          for (final s in seasons)
                            Padding(
                              padding: const EdgeInsets.only(right: 12),
                              child: TvFocusable(
                                autofocus: s == _selectedSeason,
                                onSelect: () =>
                                    setState(() => _selectedSeason = s),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 24, vertical: 12),
                                  decoration: BoxDecoration(
                                    color: s == _selectedSeason
                                        ? TvTheme.accent
                                        : TvTheme.surface,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text('Season $s',
                                      style: TextStyle(
                                          color: s == _selectedSeason
                                              ? Colors.white
                                              : TvTheme.textDim,
                                          fontSize: 16,
                                          fontWeight: FontWeight.w600)),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    ...seasonEpisodes.map((ep) => _EpisodeTile(
                          item: item,
                          episode: ep,
                          watched: Store.isEpisodeWatched(item.id, ep),
                          resumeMs: Store.resumePositionMs(item.id, ep),
                          onPlay: () => _play(ep),
                        )),
                  ],
                ),
              ),
            ),
          const SliverToBoxAdapter(child: SizedBox(height: 40)),
        ],
      ),
    );
  }
}

class _Backdrop extends StatelessWidget {
  final MediaItem item;
  const _Backdrop({required this.item});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 320,
      width: double.infinity,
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
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Colors.transparent,
                  TvTheme.bg.withValues(alpha: 0.4),
                  TvTheme.bg,
                ],
                stops: const [0.0, 0.6, 1.0],
              ),
            ),
          ),
          Positioned(
            left: 40,
            top: 28,
            child: TvFocusable(
              autofocus: true,
              onSelect: () => context.pop(),
              child: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.5),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Icons.arrow_back, color: Colors.white, size: 28),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _EpisodeTile extends StatelessWidget {
  final MediaItem item;
  final EpisodeInfo episode;
  final bool watched;
  final int resumeMs;
  final VoidCallback onPlay;

  const _EpisodeTile({
    required this.item,
    required this.episode,
    required this.watched,
    required this.resumeMs,
    required this.onPlay,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TvFocusable(
        onSelect: onPlay,
        borderRadius: 10,
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: TvTheme.surface,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: SizedBox(
                  width: 170,
                  height: 96,
                  child: episode.thumbnail != null
                      ? CachedNetworkImage(
                          imageUrl: episode.thumbnail!,
                          fit: BoxFit.cover,
                          errorWidget: (_, __, ___) =>
                              Container(color: TvTheme.surfaceHi),
                        )
                      : Container(color: TvTheme.surfaceHi),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      Text(episode.code,
                          style: const TextStyle(
                              color: TvTheme.accent,
                              fontSize: 15,
                              fontWeight: FontWeight.w700)),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(episode.title ?? 'Episode ${episode.episode}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                color: Colors.white,
                                fontSize: 17,
                                fontWeight: FontWeight.w600,
                                decoration:
                                    watched ? TextDecoration.lineThrough : null,
                                decorationColor: TvTheme.textDim)),
                      ),
                      if (resumeMs > 0)
                        Padding(
                          padding: const EdgeInsets.only(left: 8),
                          child: Icon(Icons.play_arrow, color: TvTheme.accent, size: 20),
                        ),
                    ]),
                    if (episode.overview != null &&
                        episode.overview!.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(episode.overview!,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              color: TvTheme.textDim, fontSize: 13, height: 1.3)),
                    ],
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
