import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import '../services/native_channel.dart';

class VideoPlayerScreen extends StatefulWidget {
  final List<String> videoPaths;
  final int initialIndex;

  const VideoPlayerScreen({
    super.key,
    required this.videoPaths,
    required this.initialIndex,
  });

  @override
  State<VideoPlayerScreen> createState() => _VideoPlayerScreenState();
}

class _VideoPlayerScreenState extends State<VideoPlayerScreen> {
  late int _currentIndex;
  MethodChannel? _viewChannel;
  Timer? _pollTimer;

  bool _showControls = true;
  bool _isPlaying = true;
  bool _isLandscape = false;
  int _positionMs = 0;
  int _durationMs = 0;

  String get _currentPath => widget.videoPaths[_currentIndex];

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex.clamp(0, widget.videoPaths.length - 1);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    _pollTimer = Timer.periodic(const Duration(milliseconds: 500), (_) {
      _syncState();
    });
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.portraitUp,
      DeviceOrientation.portraitDown,
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    super.dispose();
  }

  void _onPlatformViewCreated(int viewId) {
    _viewChannel = MethodChannel('com.zaid.filemanager/video_view_$viewId');
  }

  Future<void> _syncState() async {
    if (_viewChannel == null || !mounted) return;
    try {
      final res = await _viewChannel!.invokeMapMethod<String, dynamic>('getState');
      if (res == null || !mounted) return;
      final playing = res['isPlaying'] as bool? ?? false;
      final pos = (res['positionMs'] as num?)?.toInt() ?? 0;
      final dur = (res['durationMs'] as num?)?.toInt() ?? 0;
      setState(() {
        _isPlaying = playing;
        _positionMs = pos;
        if (dur > 0) _durationMs = dur;
      });
    } catch (_) {}
  }

  Future<void> _togglePlay() async {
    if (_viewChannel == null) return;
    if (_isPlaying) {
      await _viewChannel!.invokeMethod('pause');
      setState(() => _isPlaying = false);
    } else {
      await _viewChannel!.invokeMethod('play');
      setState(() => _isPlaying = true);
    }
  }

  Future<void> _seekBy(int deltaMs) async {
    final target = (_positionMs + deltaMs).clamp(0, _durationMs > 0 ? _durationMs : 9999999);
    await _viewChannel?.invokeMethod('seekTo', {'positionMs': target});
    setState(() => _positionMs = target);
  }

  Future<void> _switchVideo(int newIdx) async {
    if (newIdx < 0 || newIdx >= widget.videoPaths.length) return;
    setState(() {
      _currentIndex = newIdx;
      _positionMs = 0;
      _durationMs = 0;
      _isPlaying = true;
    });
    await _viewChannel?.invokeMethod('setPath', {'path': _currentPath});
  }

  void _toggleOrientation() {
    _isLandscape = !_isLandscape;
    if (_isLandscape) {
      SystemChrome.setPreferredOrientations([
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
    } else {
      SystemChrome.setPreferredOrientations([
        DeviceOrientation.portraitUp,
      ]);
    }
    setState(() {});
  }

  String _fmt(int ms) {
    final totalSec = (ms / 1000).floor().clamp(0, 99999);
    final h = totalSec ~/ 3600;
    final m = (totalSec % 3600) ~/ 60;
    final s = totalSec % 60;
    if (h > 0) {
      return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
    }
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final maxMs = _durationMs > 0 ? _durationMs.toDouble() : 1.0;
    final valMs = _positionMs.toDouble().clamp(0.0, maxMs);

    return Scaffold(
      backgroundColor: Colors.black,
      body: GestureDetector(
        onTap: () => setState(() => _showControls = !_showControls),
        child: Stack(
          fit: StackFit.expand,
          children: [
            // Native hardware-accelerated Android VideoView
            AndroidView(
              viewType: 'com.zaid.filemanager/video_view',
              creationParams: {'path': _currentPath},
              creationParamsCodec: const StandardMessageCodec(),
              onPlatformViewCreated: _onPlatformViewCreated,
            ),

            // Top & Bottom Overlay Controls
            if (_showControls) ...[
              // Top bar
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: Container(
                  padding: const EdgeInsets.fromLTRB(8, 32, 8, 12),
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      colors: [Colors.black87, Colors.transparent],
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                    ),
                  ),
                  child: Row(
                    children: [
                      IconButton(
                        icon: const Icon(Icons.arrow_back_rounded,
                            color: Colors.white),
                        onPressed: () => Navigator.pop(context),
                      ),
                      Expanded(
                        child: Text(
                          p.basename(_currentPath),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.screen_rotation_rounded,
                            color: Colors.white),
                        tooltip: 'تدوير الشاشة',
                        onPressed: _toggleOrientation,
                      ),
                      IconButton(
                        icon: const Icon(Icons.open_in_new_rounded,
                            color: Colors.white),
                        tooltip: 'فتح بتطبيق خارجي',
                        onPressed: () {
                          _viewChannel?.invokeMethod('pause');
                          NativeChannel.openFile(_currentPath);
                        },
                      ),
                    ],
                  ),
                ),
              ),

              // Center play/skip controls
              Center(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      icon: const Icon(Icons.replay_10_rounded,
                          color: Colors.white, size: 38),
                      onPressed: () => _seekBy(-10000),
                    ),
                    const SizedBox(width: 24),
                    InkWell(
                      borderRadius: BorderRadius.circular(40),
                      onTap: _togglePlay,
                      child: Container(
                        width: 68,
                        height: 68,
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.6),
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white54, width: 2),
                        ),
                        child: Icon(
                          _isPlaying
                              ? Icons.pause_rounded
                              : Icons.play_arrow_rounded,
                          color: Colors.white,
                          size: 40,
                        ),
                      ),
                    ),
                    const SizedBox(width: 24),
                    IconButton(
                      icon: const Icon(Icons.forward_10_rounded,
                          color: Colors.white, size: 38),
                      onPressed: () => _seekBy(10000),
                    ),
                  ],
                ),
              ),

              // Bottom seek bar + next/prev
              Positioned(
                bottom: 0,
                left: 0,
                right: 0,
                child: Container(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 22),
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      colors: [Colors.transparent, Colors.black87],
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                    ),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Slider(
                        value: valMs,
                        min: 0,
                        max: maxMs,
                        activeColor: Theme.of(context).colorScheme.primary,
                        inactiveColor: Colors.white30,
                        onChanged: (v) => setState(() => _positionMs = v.toInt()),
                        onChangeEnd: (v) {
                          _viewChannel
                              ?.invokeMethod('seekTo', {'positionMs': v.toInt()});
                        },
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              '${_fmt(_positionMs)} / ${_fmt(_durationMs)}',
                              style: const TextStyle(
                                  color: Colors.white, fontSize: 12.5),
                            ),
                            Row(
                              children: [
                                if (_currentIndex > 0)
                                  IconButton(
                                    icon: const Icon(Icons.skip_previous_rounded,
                                        color: Colors.white),
                                    onPressed: () =>
                                        _switchVideo(_currentIndex - 1),
                                  ),
                                if (_currentIndex + 1 < widget.videoPaths.length)
                                  IconButton(
                                    icon: const Icon(Icons.skip_next_rounded,
                                        color: Colors.white),
                                    onPressed: () =>
                                        _switchVideo(_currentIndex + 1),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
