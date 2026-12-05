import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../core/sources/models.dart';
import '../../core/storage/store.dart';
import '../../app/theme.dart';
import '../focus/tv_focusable.dart';

class PlayerArgs {
  final MediaItem item;
  final EpisodeInfo? episode;
  final List<StreamLink> streams;
  final int startIndex;
  /// Links that resolve after playback starts (progressive loading);
  /// the player appends them so Switch source gains more options.
  final Stream<List<StreamLink>>? lateLinks;
  const PlayerArgs({
    required this.item,
    this.episode,
    required this.streams,
    this.startIndex = 0,
    this.lateLinks,
  });
}

class PlayerScreen extends StatefulWidget {
  final PlayerArgs args;
  const PlayerScreen({super.key, required this.args});

  @override
  State<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends State<PlayerScreen> {
  late final Player _player;
  late final VideoController _controller;
  List<StreamLink> _streams = [];
  int _index = 0;
  int _failovers = 0;
  bool _ready = false;
  bool _deadEnd = false;
  String _deadEndMsg = 'All sources exhausted';
  bool _opened = false;
  bool _showControls = true;
  bool _buffering = true;
  Timer? _hideTimer;
  Timer? _stallTimer;
  Timer? _saveTimer;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;
  bool _disposed = false;

  bool get _hasNextEpisode {
    final eps = widget.args.item.episodes;
    final ep = widget.args.episode;
    if (ep == null || eps.isEmpty) return false;
    final i = eps.indexWhere(
        (e) => e.season == ep.season && e.episode == ep.episode);
    return i >= 0 && i < eps.length - 1;
  }

  EpisodeInfo? get _nextEpisode {
    final eps = widget.args.item.episodes;
    final ep = widget.args.episode;
    if (ep == null || eps.isEmpty) return null;
    final i = eps.indexWhere(
        (e) => e.season == ep.season && e.episode == ep.episode);
    if (i < 0 || i >= eps.length - 1) return null;
    return eps[i + 1];
  }

  @override
  void initState() {
    super.initState();
    WakelockPlus.enable();
    _player = Player(
      configuration: const PlayerConfiguration(
        bufferSize: 32 * 1024 * 1024,
      ),
    );
    _controller = VideoController(_player);
    _streams = List.of(widget.args.streams);
    _opened = _streams.isNotEmpty;
    _index = _streams.isEmpty
        ? 0
        : widget.args.startIndex.clamp(0, _streams.length - 1);

    // Progressive loading: the player may open with zero links and receive
    // them as each source resolves. First batch starts playback instantly;
    // later batches extend the Switch-source list.
    widget.args.lateLinks?.listen((batch) {
      if (_disposed || batch.isEmpty) return;
      final fresh = batch
          .where((l) => _streams.every((s) => s.url != l.url))
          .toList();
      if (fresh.isEmpty || !mounted) return;
      setState(() => _streams.addAll(fresh));
      if (!_opened) {
        _opened = true;
        _open(0, resume: true);
      }
    }, onDone: () {
      if (!_disposed && !_opened && mounted) {
        setState(() {
          _deadEnd = true;
          _deadEndMsg = 'No streams found for this title';
        });
      }
    });

    _player.stream.playing.listen((p) {
      if (p && mounted) setState(() => _ready = true);
    });
    _player.stream.buffering.listen((b) {
      if (!mounted) return;
      setState(() => _buffering = b);
      if (b) {
        _startStallWatch();
      } else {
        _stallTimer?.cancel();
      }
    });
    _player.stream.position.listen((p) {
      if (!mounted) return;
      _position = p;
      _resetStallWatch();
    });
    _player.stream.duration.listen((d) {
      if (!mounted) return;
      _duration = d;
    });
    _player.stream.error.listen((e) {
      if (e.isNotEmpty) _failover('playback error');
    });
    _player.stream.completed.listen((done) {
      if (done) _onEnded();
    });

    _saveTimer = Timer.periodic(const Duration(seconds: 5), (_) => _saveProgress());
    if (_opened) _open(_index, resume: true);
    _armHide();
  }

  int get _bufferBytes {
    switch (Store.bufferMode) {
      case 0:
        return 16 * 1024 * 1024;
      case 2:
        return 64 * 1024 * 1024;
      default:
        return 32 * 1024 * 1024;
    }
  }

  /// Apply decoder settings before opening a stream. Software decode
  /// (hwdec=no) by default — the MediaCodec path hard-crashes libmpv on
  /// some Android TV boxes and can restart the whole TV.
  Future<void> _applyDecoder() async {
    try {
      final p = _player.platform;
      if (p is NativePlayer) {
        await p.setProperty('hwdec', Store.hwDecode ? 'auto-safe' : 'no');
      }
    } catch (_) {}
  }

  Future<void> _open(int index, {bool resume = false}) async {
    if (_disposed || _streams.isEmpty) return;
    _index = index.clamp(0, _streams.length - 1);
    final link = _streams[_index];
    if (mounted) setState(() { _ready = false; _buffering = true; });
    _startStallWatch();
    try {
      await _applyDecoder();
      int resumeMs = 0;
      if (resume) {
        resumeMs = Store.resumePositionMs(widget.args.item.id, widget.args.episode);
      }
      // media_kit applies http headers via Media(httpHeaders:) at open time.
      await _player.open(
        Media(
          link.url,
          httpHeaders: link.headers,
        ),
      );
      if (resumeMs > 3000) {
        await _player.seek(Duration(milliseconds: resumeMs));
      }
      await _player.play();
    } catch (e) {
      _failover('open failed: $e');
    }
  }

  void _startStallWatch() {
    _stallTimer?.cancel();
    _stallTimer = Timer(const Duration(seconds: 20), () => _recover());
  }

  void _resetStallWatch() {
    if (_stallTimer != null && _stallTimer!.isActive) _startStallWatch();
  }

  /// Same link, same position — recovers from stalls without a failover.
  Future<void> _recover() async {
    if (_disposed || _streams.isEmpty) return;
    final pos = _position;
    try {
      await _player.open(Media(_streams[_index].url,
          httpHeaders: _streams[_index].headers));
      if (pos > const Duration(seconds: 3)) await _player.seek(pos);
      await _player.play();
      _startStallWatch();
    } catch (_) {
      _failover('stall recovery failed');
    }
  }

  void _failover(String reason) {
    if (_disposed || _streams.isEmpty) return;
    _failovers++;
    if (_index < _streams.length - 1) {
      _open(_index + 1);
    } else if (_failovers <= _streams.length + 1) {
      // One last retry of the best link.
      _open(0);
    } else {
      if (mounted) setState(() => _deadEnd = true);
    }
  }

  Future<void> _saveProgress() async {
    if (_disposed || _duration.inMilliseconds <= 0) return;
    await Store.recordProgress(
      item: widget.args.item,
      episode: widget.args.episode,
      positionMs: _position.inMilliseconds,
      durationMs: _duration.inMilliseconds,
    );
  }

  Future<void> _onEnded() async {
    await _saveProgress();
    if (Store.autoplayNext && _hasNextEpisode) {
      // Back to details; the next episode tile is right there, pre-marked.
      if (mounted && !_disposed) context.pop();
      return;
    }
    if (mounted && !_disposed) context.pop();
  }

  Future<void> _exit() async {
    await _saveProgress();
    if (mounted && !_disposed) context.pop();
  }

  void _armHide() {
    _hideTimer?.cancel();
    _hideTimer = Timer(const Duration(seconds: 4), () {
      if (mounted) setState(() => _showControls = false);
    });
  }

  void _wake() {
    if (!mounted) return;
    setState(() => _showControls = true);
    _armHide();
  }

  void _togglePlay() {
    _player.state.playing ? _player.pause() : _player.play();
    _wake();
  }

  void _seek(int seconds) {
    final target = _position + Duration(seconds: seconds);
    _player.seek(
        target < Duration.zero ? Duration.zero : target);
    _wake();
  }

  @override
  void dispose() {
    _disposed = true;
    _saveTimer?.cancel();
    _stallTimer?.cancel();
    _hideTimer?.cancel();
    _player.dispose();
    WakelockPlus.disable();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_deadEnd) {
      return Scaffold(
        backgroundColor: Colors.black,
        body: _DeadEnd(
          title: widget.args.item.title,
          subtitle: widget.args.episode?.code,
          message: _deadEndMsg,
          onRetry: () {
            setState(() { _deadEnd = false; _failovers = 0; });
            if (_streams.isEmpty) {
              context.pop();
            } else {
              _open(0, resume: true);
            }
          },
          onExit: _exit,
        ),
      );
    }
    return Scaffold(
      backgroundColor: Colors.black,
      body: GestureDetector(
        onTap: _wake,
        child: Stack(
          fit: StackFit.expand,
          children: [
            // Waiting for the first link to resolve (progressive open).
            if (_streams.isEmpty) ...[
              Container(color: Colors.black),
              const Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircularProgressIndicator(color: TvTheme.accent),
                    SizedBox(height: 12),
                    Text('Finding streams…',
                        style: TextStyle(color: Colors.white70, fontSize: 16)),
                  ],
                ),
              ),
            ] else ...[
              Video(controller: _controller),
              if (!_ready || _buffering)
                const Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CircularProgressIndicator(color: TvTheme.accent),
                      SizedBox(height: 12),
                      Text('Buffering…',
                          style: TextStyle(color: Colors.white70, fontSize: 16)),
                    ],
                  ),
                ),
            ],
            if (_showControls && _streams.isNotEmpty)
              _ControlsOverlay(
                title: widget.args.item.title,
                subtitle: widget.args.episode == null
                    ? null
                    : '${widget.args.episode!.code}${widget.args.episode!.title != null ? ' · ${widget.args.episode!.title}' : ''}',
                sourceLabel:
                    '${_streams[_index].sourceName} · ${_streams[_index].qualityLabel} · failover $_failovers',
                playing: _player.state.playing,
                position: _position,
                duration: _duration,
                canSwap: _streams.length > 1,
                onPlayPause: _togglePlay,
                onBack10: () => _seek(-10),
                onFwd10: () => _seek(10),
                onSwap: () {
                  final next = (_index + 1) % _streams.length;
                  _open(next, resume: true);
                  _wake();
                },
                onExit: _exit,
              ),
          ],
        ),
      ),
    );
  }
}

class _DeadEnd extends StatelessWidget {
  final String title;
  final String? subtitle;
  final String message;
  final VoidCallback onRetry;
  final VoidCallback onExit;
  const _DeadEnd({
    required this.title,
    this.subtitle,
    this.message = 'All sources exhausted',
    required this.onRetry,
    required this.onExit,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.cloud_off, color: TvTheme.textDim, size: 56),
          const SizedBox(height: 18),
          Text(message,
              style: const TextStyle(
                  color: Colors.white,
                  fontSize: 24,
                  fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Text(
            subtitle == null ? title : '$title · $subtitle',
            style: const TextStyle(color: TvTheme.textDim, fontSize: 16),
          ),
          const SizedBox(height: 28),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              TvFocusable(
                onSelect: onRetry,
                borderRadius: 10,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 26, vertical: 13),
                  color: TvTheme.accent,
                  child: const Text('Retry',
                      style: TextStyle(
                          color: Colors.white, fontWeight: FontWeight.w700)),
                ),
              ),
              const SizedBox(width: 16),
              TvFocusable(
                onSelect: onExit,
                borderRadius: 10,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 26, vertical: 13),
                  color: TvTheme.surface,
                  child: const Text('Back',
                      style: TextStyle(
                          color: Colors.white, fontWeight: FontWeight.w600)),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ControlsOverlay extends StatelessWidget {
  final String title;
  final String? subtitle;
  final String sourceLabel;
  final bool playing;
  final Duration position;
  final Duration duration;
  final bool canSwap;
  final VoidCallback onPlayPause;
  final VoidCallback onBack10;
  final VoidCallback onFwd10;
  final VoidCallback onSwap;
  final VoidCallback onExit;

  const _ControlsOverlay({
    required this.title,
    this.subtitle,
    required this.sourceLabel,
    required this.playing,
    required this.position,
    required this.duration,
    required this.canSwap,
    required this.onPlayPause,
    required this.onBack10,
    required this.onFwd10,
    required this.onSwap,
    required this.onExit,
  });

  String _fmt(Duration d) {
    final h = d.inHours;
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return h > 0 ? '$h:$m:$s' : '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final progress = duration > Duration.zero
        ? position.inMilliseconds / duration.inMilliseconds
        : 0.0;
    return Container(
      color: Colors.black.withValues(alpha: 0.45),
      child: Column(
        children: [
          // Top bar
          Padding(
            padding: const EdgeInsets.fromLTRB(28, 22, 28, 0),
            child: Row(
              children: [
                TvFocusable(
                  onSelect: onExit,
                  borderRadius: 10,
                  child: const Padding(
                    padding: EdgeInsets.all(8),
                    child: Icon(Icons.arrow_back, color: Colors.white, size: 28),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 22,
                              fontWeight: FontWeight.w700)),
                      if (subtitle != null)
                        Text(subtitle!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                color: Colors.white70, fontSize: 14)),
                    ],
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(sourceLabel,
                      style:
                          const TextStyle(color: Colors.white70, fontSize: 12)),
                ),
              ],
            ),
          ),
          const Spacer(),
          // Center controls
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              TvFocusable(
                onSelect: onBack10,
                borderRadius: 40,
                child: const Padding(
                  padding: EdgeInsets.all(14),
                  child: Icon(Icons.replay_10, color: Colors.white, size: 40),
                ),
              ),
              const SizedBox(width: 34),
              TvFocusable(
                onSelect: onPlayPause,
                borderRadius: 48,
                autofocus: true,
                child: Container(
                  padding: const EdgeInsets.all(18),
                  decoration: const BoxDecoration(
                    color: TvTheme.accent,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    playing ? Icons.pause : Icons.play_arrow,
                    color: Colors.white,
                    size: 44,
                  ),
                ),
              ),
              const SizedBox(width: 34),
              TvFocusable(
                onSelect: onFwd10,
                borderRadius: 40,
                child: const Padding(
                  padding: EdgeInsets.all(14),
                  child: Icon(Icons.forward_10, color: Colors.white, size: 40),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          // Progress + bottom bar
          Padding(
            padding: const EdgeInsets.fromLTRB(28, 0, 28, 26),
            child: Column(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(3),
                  child: LinearProgressIndicator(
                    value: progress.toDouble().clamp(0.0, 1.0),
                    minHeight: 6,
                    backgroundColor: Colors.white24,
                    valueColor:
                        const AlwaysStoppedAnimation(TvTheme.accent),
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Text('${_fmt(position)} / ${_fmt(duration)}',
                        style: const TextStyle(
                            color: Colors.white70, fontSize: 13)),
                    const Spacer(),
                    if (canSwap)
                      TvFocusable(
                        onSelect: onSwap,
                        borderRadius: 8,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 8),
                          color: Colors.white.withValues(alpha: 0.14),
                          child: const Text('Switch source',
                              style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600)),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
