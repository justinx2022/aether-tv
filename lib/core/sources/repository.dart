import 'dart:async';

import 'package:dio/dio.dart';

import 'models.dart';
import 'http.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'cinemeta_provider.dart';
import 'stream_extractors.dart';
import 'yoturkish_provider.dart';
import '../storage/store.dart';

/// Tracks per-source health (success rate + latency) so the resolver can
/// rank sources by how well they've been performing in this session.
class SourceHealth {
  final Map<String, int> _success = {};
  final Map<String, int> _fail = {};
  final Map<String, Duration> _latency = {};

  void record(String source, bool ok, Duration latency) {
    if (ok) {
      _success[source] = (_success[source] ?? 0) + 1;
      _latency[source] = latency;
    } else {
      _fail[source] = (_fail[source] ?? 0) + 1;
    }
  }

  double score(String source) {
    final s = _success[source] ?? 0;
    final f = _fail[source] ?? 0;
    final total = s + f;
    if (total == 0) return 0.5; // unknown → neutral
    var score = s / total;
    final lat = _latency[source];
    if (lat != null && s > 0) {
      // Faster sources get a small bonus (max ~0.15).
      score += (0.15 * (1 - (lat.inMilliseconds / 4000).clamp(0.0, 1.0)));
    }
    return score;
  }

  Map<String, double> snapshot() {
    final names = {..._success.keys, ..._fail.keys};
    return {for (final n in names) n: score(n)};
  }
}

/// The Aether repository: one facade over Cinemeta + stream extractors +
/// yoturkish, with link probing, failover and health tracking.
class AetherRepository {
  final CinemetaProvider cinemeta = CinemetaProvider();
  final YoturkishProvider yoturkish = YoturkishProvider();
  final SourceHealth health = SourceHealth();

  /// Cached home rows (offline fallback).
  List<HomeRow>? _cachedRows;
  DateTime? _cacheTime;

  Future<List<HomeRow>> homeRows() async {
    if (_cachedRows != null &&
        _cacheTime != null &&
        DateTime.now().difference(_cacheTime!) < const Duration(minutes: 30)) {
      return _cachedRows!;
    }
    try {
      final rows = await cinemeta.homeRows();
      if (rows.isNotEmpty) {
        _cachedRows = rows;
        _cacheTime = DateTime.now();
      }
      return rows;
    } catch (_) {
      return _cachedRows ?? const [];
    }
  }

  Future<List<MediaItem>> search(String q) async {
    final results = await Future.wait([
      cinemeta.search(q),
      yoturkish.search(q),
    ]);
    return [...results[0], ...results[1]];
  }

  /// Full details for an item (Cinemeta by id, yoturkish by page URL).
  Future<MediaItem?> details(MediaItem item) async {
    if (item.source == 'yoturkish') {
      return yoturkish.details(item.id);
    }
    return cinemeta.details(item.id, item.type);
  }

  /// Resolve playable streams for an item (movie) or episode (series).
  /// Probes links in parallel and returns them ordered: alive first, ranked
  /// by source priority then health. The first entry is the pick; the rest
  /// are automatic failovers.
  Future<List<StreamLink>> resolveStreams(MediaItem item,
      {EpisodeInfo? episode}) async {
    List<StreamLink> links;
    if (item.source == 'yoturkish') {
      // For yoturkish, each EpisodeInfo.released holds the episode page URL.
      links = await yoturkish.resolveEpisode(episode?.released ?? item.id);
    } else {
      links = await StreamExtractors.resolve(
        type: item.type,
        title: item.title,
        tmdbId: item.tmdbId,
        imdbId: item.id.startsWith('tt') ? item.id : null,
        season: episode?.season ?? 0,
        episode: episode?.episode ?? 0,
      );
    }
    if (links.isEmpty) return const [];
    // Respect the Settings source toggles (drop disabled sources).
    links = links.where((l) => _sourceEnabledFor(l.sourceName)).toList();
    if (links.isEmpty) return const [];
    return _probeAndOrder(links);
  }

  /// Progressive variant of [resolveStreams]: fires [onFirst] with the first
  /// probed batch of links as soon as any extractor yields results, so the
  /// player can open immediately. The full ranked set is still returned by
  /// the Future (late arrivals are appended by the player via a stream).
  Future<List<StreamLink>> resolveStreamsLive(MediaItem item,
      {EpisodeInfo? episode, void Function(List<StreamLink>)? onFirst}) async {
    List<StreamLink> links;
    if (item.source == 'yoturkish') {
      links = await yoturkish.resolveEpisode(episode?.released ?? item.id);
      final enabled =
          links.where((l) => _sourceEnabledFor(l.sourceName)).toList();
      final ordered =
          enabled.isEmpty ? const <StreamLink>[] : await _probeAndOrder(enabled);
      if (ordered.isNotEmpty) onFirst?.call(ordered);
      links = ordered;
      return links;
    }
    var fired = false;
    links = await StreamExtractors.resolve(
      type: item.type,
      title: item.title,
      tmdbId: item.tmdbId,
      imdbId: item.id.startsWith('tt') ? item.id : null,
      season: episode?.season ?? 0,
      episode: episode?.episode ?? 0,
      onBatch: (batch) {
        if (fired) return;
        final enabled =
            batch.where((l) => _sourceEnabledFor(l.sourceName)).toList();
        if (enabled.isEmpty) return;
        fired = true;
        // No probing here — speed beats certainty for the first link. The
        // player's own failover chain covers any dead link instantly.
        onFirst?.call(enabled);
      },
    );
    if (links.isEmpty) return const [];
    links = links.where((l) => _sourceEnabledFor(l.sourceName)).toList();
    if (links.isEmpty) return const [];
    return _probeAndOrder(links);
  }

  /// Maps a stream's source name to its Settings toggle key.
  bool _sourceEnabledFor(String sourceName) {
    if (sourceName.startsWith('VidZee')) return Store.sourceEnabled('VidZee');
    if (sourceName.startsWith('VidRock')) return Store.sourceEnabled('VidRock');
    if (sourceName.startsWith('VidSpark')) return Store.sourceEnabled('VidSpark');
    if (sourceName.startsWith('VixSrc')) return Store.sourceEnabled('VixSrc');
    if (sourceName.startsWith('VidApi')) return Store.sourceEnabled('VidApi');
    if (sourceName.startsWith('Internet Archive') ||
        sourceName.startsWith('Archive')) {
      return Store.sourceEnabled('Internet Archive');
    }
    if (sourceName.startsWith('Yoturkish') ||
        sourceName.startsWith('yoturkish')) {
      return Store.sourceEnabled('Yoturkish');
    }
    return true;
  }

  /// Probe links concurrently (Range GET 0-2048, 4s timeout) and order the
  /// alive ones by (source rank, health, quality). Dead links go last.
  Future<List<StreamLink>> _probeAndOrder(List<StreamLink> links) async {
    final probed = await Future.wait(links.take(8).map((l) async {
      final sw = Stopwatch()..start();
      final ok = await _probe(l);
      sw.stop();
      health.record(l.sourceName, ok, sw.elapsed);
      return MapEntry(l, ok);
    }));
    int rank(StreamLink l) {
      final n = l.sourceName;
      if (n.startsWith('VidZee') || n.startsWith('VidRock')) return 0;
      if (n.startsWith('VidSpark')) return 1;
      if (n.startsWith('VixSrc')) return 2;
      if (n.startsWith('VidApi')) return 3;
      return 4;
    }

    probed.sort((a, b) {
      if (a.value != b.value) return a.value ? -1 : 1; // alive first
      final r = rank(a.key).compareTo(rank(b.key));
      if (r != 0) return r;
      final hs = health.score(b.key.sourceName).compareTo(health.score(a.key.sourceName));
      if (hs != 0) return hs;
      return b.key.quality.compareTo(a.key.quality);
    });
    return probed.map((e) => e.key).toList();
  }

  Future<bool> _probe(StreamLink l) async {
    try {
      final dio = Dio(BaseOptions(
        connectTimeout: const Duration(seconds: 4),
        receiveTimeout: const Duration(seconds: 4),
        followRedirects: true,
        validateStatus: (s) => s != null && s < 400,
      ));
      final res = await dio.get(l.url,
          options: Options(
            headers: {...l.headers, 'Range': 'bytes=0-2048'},
            responseType: ResponseType.bytes,
          ));
      return res.statusCode != null && res.statusCode! < 400;
    } catch (_) {
      return false;
    }
  }
}

final repoProvider = Provider<AetherRepository>((ref) => AetherRepository());
