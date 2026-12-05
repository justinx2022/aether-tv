import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../sources/models.dart';

/// Lightweight persistence: continue-watching history, My List, per-episode
/// watch state and settings — all in SharedPreferences (fast, no native deps).
class Store {
  static late SharedPreferences _prefs;
  static Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
  }

  // ---- Continue watching ----
  static const _historyKey = 'aether.history.v2';

  static List<Map<String, dynamic>> _history() {
    final raw = _prefs.getString(_historyKey);
    if (raw == null) return [];
    try {
      return (jsonDecode(raw) as List).whereType<Map<String, dynamic>>().toList();
    } catch (_) {
      return [];
    }
  }

  static Future<void> _saveHistory(List<Map<String, dynamic>> list) async {
    await _prefs.setString(_historyKey, jsonEncode(list.take(50).toList()));
  }

  /// Record playback progress. [position]/[duration] in ms.
  static Future<void> recordProgress({
    required MediaItem item,
    EpisodeInfo? episode,
    required int positionMs,
    required int durationMs,
  }) async {
    final list = _history();
    final key = historyKey(item.id, episode);
    list.removeWhere((e) => e['key'] == key);
    // Finished (>95%) entries drop off continue-watching.
    if (durationMs > 0 && positionMs / durationMs > 0.95) {
      await _saveHistory(list);
      await markEpisodeWatched(item, episode);
      return;
    }
    list.insert(0, {
      'key': key,
      'id': item.id,
      'type': item.type,
      'title': item.title,
      'posterUrl': item.posterUrl,
      'backdropUrl': item.backdropUrl,
      'source': item.source,
      'tmdbId': item.tmdbId,
      'season': episode?.season,
      'episode': episode?.episode,
      'episodeTitle': episode?.title,
      'positionMs': positionMs,
      'durationMs': durationMs,
      'updatedAt': DateTime.now().millisecondsSinceEpoch,
    });
    await _saveHistory(list);
  }

  static String historyKey(String id, EpisodeInfo? e) =>
      e == null ? id : '$id:${e.season}:${e.episode}';

  static List<Map<String, dynamic>> history() => _history();

  /// Resume position (ms) for an item/episode, or 0.
  static int resumePositionMs(String id, EpisodeInfo? e) {
    final key = historyKey(id, e);
    for (final entry in _history()) {
      if (entry['key'] == key) return (entry['positionMs'] as num?)?.toInt() ?? 0;
    }
    return 0;
  }

  // ---- Episode watch state (per-series track memory) ----
  static const _watchedKey = 'aether.watched.v2';
  static Set<String>? _watchedCache;

  static Set<String> _watched() {
    if (_watchedCache != null) return _watchedCache!;
    _watchedCache =
        (_prefs.getStringList(_watchedKey) ?? <String>[]).toSet();
    return _watchedCache!;
  }

  static Future<void> markEpisodeWatched(MediaItem item, EpisodeInfo? e) async {
    if (e == null) return;
    final w = _watched();
    if (w.add(historyKey(item.id, e))) {
      await _prefs.setStringList(_watchedKey, w.toList());
    }
  }

  static bool isEpisodeWatched(String id, EpisodeInfo e) =>
      _watched().contains(historyKey(id, e));

  // ---- My List (library) ----
  static const _libraryKey = 'aether.library.v2';

  static List<MediaItem> library() {
    final raw = _prefs.getStringList(_libraryKey) ?? const [];
    return raw
        .map((s) {
          try {
            return MediaItem.fromCacheJson(
                (jsonDecode(s) as Map).cast<String, dynamic>());
          } catch (_) {
            return null;
          }
        })
        .whereType<MediaItem>()
        .toList();
  }

  static bool inLibrary(String id) => library().any((m) => m.id == id);

  static Future<void> toggleLibrary(MediaItem item) async {
    final list = library();
    if (list.any((m) => m.id == item.id)) {
      list.removeWhere((m) => m.id == item.id);
    } else {
      list.insert(0, item);
    }
    await _prefs.setStringList(
        _libraryKey, list.take(100).map((m) => jsonEncode(m.toCacheJson())).toList());
  }

  // ---- Settings ----
  static bool get autoplayNext => _prefs.getBool('aether.autoplayNext') ?? true;
  static Future<void> setAutoplayNext(bool v) => _prefs.setBool('aether.autoplayNext', v);

  /// 0 = lean, 1 = balanced, 2 = aggressive buffering.
  static int get bufferMode => _prefs.getInt('aether.bufferMode') ?? 1;
  static Future<void> setBufferMode(int v) => _prefs.setInt('aether.bufferMode', v);

  static bool sourceEnabled(String name) =>
      _prefs.getBool('aether.src.$name') ?? true;
  static Future<void> setSourceEnabled(String name, bool v) =>
      _prefs.setBool('aether.src.$name', v);

  /// Hardware decoding via MediaCodec. OFF by default: on many Android TV
  /// boxes the MediaCodec path hard-crashes libmpv and can restart the whole
  /// TV. Software decode is slower on paper but far more stable.
  static bool get hwDecode => _prefs.getBool('aether.hwDecode') ?? false;
  static Future<void> setHwDecode(bool v) => _prefs.setBool('aether.hwDecode', v);
}
