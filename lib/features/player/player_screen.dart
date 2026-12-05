import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../app/theme.dart';
import '../../core/player/buffer_profile.dart';
import '../focus/tv_focusable.dart';

/// Fresh TV-first player. One player for everything (media_kit/libmpv):
/// - Video never touches the Flutter renderer (libmpv renders direct to a
///   platform surface), so 4K HDR stays smooth even on low-end TV sticks.
/// - D-pad: OK = play/pause, Left/Right = seek 10s, Up = show controls,
///   Back = hide controls (or exit when already hidden).
/// - Controls auto-hide after 4s of no input, Netflix-style.
class PlayerScreen extends StatefulWidget {
  const PlayerScreen({super.key, required this.streamUrl, required this.title});
  final String streamUrl;
  final String title;

  @override
  State<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends State<PlayerScreen> {
  late final Player _player;
  late final VideoController _controller;
  bool _controlsVisible = true;
  bool _playing = false;
  bool _buffering = false;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;

  @override
  void initState() {
    super.initState();
    _player = Player();
    _controller = VideoController(_player,
        configuration: const VideoControllerConfiguration(
            enableHardwareAcceleration: true));
    _listen();
    _open();
    WakelockPlus.enable();
  }

  Future<void> _open() async {
    final profile = await BufferProfile.resolve();
    // Apply buffer tuning before opening the stream. PlatformPlayer does not
    // expose setProperty in its public type; the native platform does.
    final platform = _player.platform;
    if (platform != null) {
      for (final e in profile.toMpvProperties().entries) {
        await (platform as dynamic).setProperty(e.key, e.value);
      }
      await (platform as dynamic).setProperty('hwdec', 'auto-safe');
    }
    await _player.open(Media(widget.streamUrl));
  }

  void _listen() {
    _player.stream.playing.listen((p) => mounted ? setState(() => _playing = p) : null);
    _player.stream.buffering.listen((b) => mounted ? setState(() => _buffering = b) : null);
    _player.stream.position.listen((p) => mounted ? setState(() => _position = p) : null);
    _player.stream.duration.listen((d) => mounted ? setState(() => _duration = d) : null);
    _player.stream.error.listen((e) {
      if (e.isNotEmpty && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Playback error: $e')));
      }
    });
  }

  void _bumpControls() {
    if (!_controlsVisible) setState(() => _controlsVisible = true);
    _scheduleHide();
  }

  void _scheduleHide() {
    Future.delayed(const Duration(seconds: 4), () {
      if (mounted && _controlsVisible) setState(() => _controlsVisible = false);
    });
  }

  void _togglePlay() {
    _bumpControls();
    _player.playOrPause();
  }

  void _seek(int secs) {
    _bumpControls();
    final target = _position + Duration(seconds: secs);
    _player.seek(
        target < Duration.zero ? Duration.zero : target);
  }

  Future<void> _exit() async {
    WakelockPlus.disable();
    await _player.dispose();
    if (mounted) Navigator.of(context).maybePop();
  }

  @override
  void dispose() {
    WakelockPlus.disable();
    _player.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Focus(
        autofocus: true,
        onKeyEvent: (node, event) {
          if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
            return KeyEventResult.ignored;
          }
          switch (event.logicalKey.keyLabel) {
            case 'Select':
            case 'Enter':
            case 'Go Back' when _controlsVisible:
              if (event.logicalKey.keyLabel == 'Go Back') {
                setState(() => _controlsVisible = false);
              } else {
                _togglePlay();
              }
              return KeyEventResult.handled;
            case 'Arrow Right':
              _seek(10);
              return KeyEventResult.handled;
            case 'Arrow Left':
              _seek(-10);
              return KeyEventResult.handled;
            case 'Arrow Up':
              _bumpControls();
              return KeyEventResult.handled;
            case 'Go Back':
              _exit();
              return KeyEventResult.handled;
            case 'Media Play Pause':
              _togglePlay();
              return KeyEventResult.handled;
            case 'Media Fast Forward':
              _seek(30);
              return KeyEventResult.handled;
            case 'Media Rewind':
              _seek(-30);
              return KeyEventResult.handled;
          }
          return KeyEventResult.ignored;
        },
        child: Stack(
          fit: StackFit.expand,
          children: [
            Video(
              controller: _controller,
              controls: NoVideoControls, // D-pad handles everything.
            ),
            if (_buffering)
              const Center(
                  child: CircularProgressIndicator(color: TvTheme.accent)),
            if (_controlsVisible)
              _ControlsOverlay(
                title: widget.title,
                playing: _playing,
                position: _position,
                duration: _duration,
                onPlayPause: _togglePlay,
                onSeekForward: () => _seek(10),
                onSeekBack: () => _seek(-10),
                onExit: _exit,
              ),
          ],
        ),
      ),
    );
  }
}

class _ControlsOverlay extends StatelessWidget {
  const _ControlsOverlay({
    required this.title,
    required this.playing,
    required this.position,
    required this.duration,
    required this.onPlayPause,
    required this.onSeekForward,
    required this.onSeekBack,
    required this.onExit,
  });

  final String title;
  final bool playing;
  final Duration position;
  final Duration duration;
  final VoidCallback onPlayPause;
  final VoidCallback onSeekForward;
  final VoidCallback onSeekBack;
  final VoidCallback onExit;

  String _fmt(Duration d) {
    final h = d.inHours, m = d.inMinutes.remainder(60), s = d.inSeconds.remainder(60);
    return h > 0 ? '$h:${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}' : '$m:${s.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final progress = duration.inMilliseconds > 0
        ? position.inMilliseconds / duration.inMilliseconds
        : 0.0;
    return Container(
      color: Colors.black.withValues(alpha: 0.55),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(48, 32, 48, 0),
            child: Row(
              children: [
                TvFocusable(
                  autofocus: true,
                  onSelect: onExit,
                  child: const Padding(
                    padding: EdgeInsets.all(10),
                    child: Icon(Icons.arrow_back, color: Colors.white, size: 30),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Text(title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 24, fontWeight: FontWeight.w600, color: Colors.white)),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(48, 0, 48, 40),
            child: Column(
              children: [
                Row(
                  children: [
                    TvFocusable(
                      onSelect: onSeekBack,
                      child: const Padding(
                        padding: EdgeInsets.all(12),
                        child: Icon(Icons.replay_10, color: Colors.white, size: 36),
                      ),
                    ),
                    const SizedBox(width: 24),
                    TvFocusable(
                      onSelect: onPlayPause,
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Icon(
                          playing ? Icons.pause_circle : Icons.play_circle,
                          color: TvTheme.accent,
                          size: 64,
                        ),
                      ),
                    ),
                    const SizedBox(width: 24),
                    TvFocusable(
                      onSelect: onSeekForward,
                      child: const Padding(
                        padding: EdgeInsets.all(12),
                        child: Icon(Icons.forward_10, color: Colors.white, size: 36),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    Text(_fmt(position),
                        style: const TextStyle(color: Colors.white, fontSize: 15)),
                    const SizedBox(width: 12),
                    Expanded(
                      child: LinearProgressIndicator(
                        value: progress,
                        minHeight: 5,
                        backgroundColor: Colors.white24,
                        valueColor: const AlwaysStoppedAnimation(TvTheme.accent),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Text(_fmt(duration),
                        style: const TextStyle(color: Colors.white70, fontSize: 15)),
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
