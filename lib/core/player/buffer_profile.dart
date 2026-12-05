import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Buffer/cache profile for the player. Netflix-style: the app adapts to the
/// device instead of asking the user to guess numbers.
///
/// - [auto]: chosen from device RAM + network type (the default).
/// - Manual Low/Balanced/Max for users who want control.
///
/// libmpv cache settings (media_kit passes these straight through):
///   demuxer-max-bytes      - forward demux cache
///   demuxer-max-back-bytes - back cache
///   cache-secs             - target seconds buffered ahead
enum BufferMode { auto, low, balanced, max }

class BufferProfile {
  const BufferProfile({
    required this.mode,
    required this.demuxerMaxBytes,
    required this.demuxerBackBytes,
    required this.cacheSecs,
  });

  final BufferMode mode;
  final int demuxerMaxBytes;
  final int demuxerBackBytes;
  final int cacheSecs;

  /// mpv property map for media_kit's `PlayerConfiguration.properties`.
  Map<String, String> toMpvProperties() => {
        'demuxer-max-bytes': '$demuxerMaxBytes',
        'demuxer-max-back-bytes': '$demuxerBackBytes',
        'cache-secs': '$cacheSecs',
        'cache': 'yes',
      };

  /// Resolve the effective profile: manual mode if set, otherwise Auto
  /// derived from device RAM and current network.
  static Future<BufferProfile> resolve() async {
    final sp = await SharedPreferences.getInstance();
    final stored = sp.getString('buffer_mode') ?? 'auto';
    final mode = BufferMode.values
        .firstWhere((m) => m.name == stored, orElse: () => BufferMode.auto);
    if (mode != BufferMode.auto) return _forMode(mode);

    // ---- AUTO: device class ----
    int ramMb = 2048;
    try {
      // /proc/meminfo is the reliable RAM source on Android; device_info_plus
      // does not expose total RAM in current versions.
      final lines = File('/proc/meminfo').readAsLinesSync();
      final total = lines.firstWhere((l) => l.startsWith('MemTotal'));
      final kb = int.parse(RegExp(r'(\d+)').firstMatch(total)!.group(1)!);
      ramMb = kb ~/ 1024;
    } catch (_) {}

    // ---- AUTO: network class ----
    var onWifi = true;
    try {
      final c = await Connectivity().checkConnectivity();
      onWifi = !c.contains(ConnectivityResult.mobile);
    } catch (_) {}

    // Low-RAM TV sticks get small caches; beefy boxes get big ones.
    if (ramMb < 1500) return _forMode(BufferMode.low);
    if (ramMb < 3000) {
      return onWifi ? _forMode(BufferMode.balanced) : _forMode(BufferMode.low);
    }
    return onWifi ? _forMode(BufferMode.max) : _forMode(BufferMode.balanced);
  }

  static BufferProfile _forMode(BufferMode mode) {
    switch (mode) {
      case BufferMode.low:
        // 1GB-class sticks: keep memory footprint tiny.
        return BufferProfile(
          mode: mode,
          demuxerMaxBytes: 32 * 1024 * 1024,
          demuxerBackBytes: 8 * 1024 * 1024,
          cacheSecs: 20,
        );
      case BufferMode.balanced:
        return BufferProfile(
          mode: mode,
          demuxerMaxBytes: 96 * 1024 * 1024,
          demuxerBackBytes: 32 * 1024 * 1024,
          cacheSecs: 60,
        );
      case BufferMode.max:
        // 4GB+ boxes on wifi: buffer hard to survive source hiccups.
        return BufferProfile(
          mode: mode,
          demuxerMaxBytes: 256 * 1024 * 1024,
          demuxerBackBytes: 64 * 1024 * 1024,
          cacheSecs: 120,
        );
      case BufferMode.auto:
        // Should never be resolved directly; fall back to balanced.
        return _forMode(BufferMode.balanced);
    }
  }
}
