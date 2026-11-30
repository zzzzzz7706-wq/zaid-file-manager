import 'dart:async';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import '../services/native_channel.dart';

class MusicPlayerScreen extends StatefulWidget {
  final List<String> audioPaths;
  final int initialIndex;

  const MusicPlayerScreen({
    super.key,
    required this.audioPaths,
    required this.initialIndex,
  });

  @override
  State<MusicPlayerScreen> createState() => _MusicPlayerScreenState();
}

class _MusicPlayerScreenState extends State<MusicPlayerScreen>
    with SingleTickerProviderStateMixin {
  late int _currentIndex;
  late AnimationController _discController;
  Timer? _pollTimer;

  bool _isPlaying = false;
  bool _repeatOne = false;
  int _positionMs = 0;
  int _durationMs = 0;

  String get _currentPath => widget.audioPaths[_currentIndex];

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex.clamp(0, widget.audioPaths.length - 1);
    _discController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 12),
    );
    _playIndex(_currentIndex);
    _pollTimer = Timer.periodic(const Duration(milliseconds: 400), (_) {
      _syncState();
    });
  }

  Future<void> _playIndex(int idx) async {
    _currentIndex = idx.clamp(0, widget.audioPaths.length - 1);
    final ok = await NativeChannel.audioPlay(_currentPath);
    if (mounted) {
      setState(() {
        _isPlaying = ok;
        _positionMs = 0;
      });
      if (ok) {
        _discController.repeat();
      } else {
        _discController.stop();
      }
    }
  }

  Future<void> _syncState() async {
    final st = await NativeChannel.audioState();
    if (!mounted) return;
    final playing = st['isPlaying'] as bool? ?? false;
    final pos = (st['positionMs'] as num?)?.toInt() ?? 0;
    final dur = (st['durationMs'] as num?)?.toInt() ?? 0;
    final completed = st['completed'] as bool? ?? false;

    if (completed) {
      if (_repeatOne) {
        await _playIndex(_currentIndex);
        return;
      } else if (_currentIndex + 1 < widget.audioPaths.length) {
        await _playIndex(_currentIndex + 1);
        return;
      }
    }

    setState(() {
      _isPlaying = playing;
      _positionMs = pos;
      _durationMs = dur > 0 ? dur : _durationMs;
    });

    if (playing && !_discController.isAnimating) {
      _discController.repeat();
    } else if (!playing && _discController.isAnimating) {
      _discController.stop();
    }
  }

  Future<void> _togglePlayPause() async {
    if (_isPlaying) {
      await NativeChannel.audioPause();
      _discController.stop();
      setState(() => _isPlaying = false);
    } else {
      await NativeChannel.audioResume();
      _discController.repeat();
      setState(() => _isPlaying = true);
    }
  }

  String _fmt(int ms) {
    final totalSec = (ms / 1000).floor().clamp(0, 99999);
    final m = totalSec ~/ 60;
    final s = totalSec % 60;
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _discController.dispose();
    NativeChannel.audioStop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    final maxMs = _durationMs > 0 ? _durationMs.toDouble() : 1.0;
    final valMs = _positionMs.toDouble().clamp(0.0, maxMs);

    return Scaffold(
      backgroundColor: const Color(0xFF0E1320),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        foregroundColor: Colors.white,
        title: const Text('مشغل الموسيقى'),
        actions: [
          IconButton(
            icon: const Icon(Icons.share_rounded),
            tooltip: 'مشاركة',
            onPressed: () => NativeChannel.shareFiles([_currentPath]),
          ),
          IconButton(
            icon: const Icon(Icons.open_in_new_rounded),
            tooltip: 'فتح بتطبيق خارجي',
            onPressed: () {
              NativeChannel.audioPause();
              NativeChannel.openFile(_currentPath);
            },
          ),
        ],
      ),
      body: Column(
        children: [
          const SizedBox(height: 18),
          // Rotating vinyl/music disc
          RotationTransition(
            turns: _discController,
            child: Container(
              width: 190,
              height: 190,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    primary,
                    primary.withValues(alpha: 0.35),
                    const Color(0xFF1A2236),
                  ],
                ),
                boxShadow: [
                  BoxShadow(
                    color: primary.withValues(alpha: 0.4),
                    blurRadius: 28,
                    spreadRadius: 2,
                  ),
                ],
                border: Border.all(color: Colors.white24, width: 3),
              ),
              child: const Center(
                child: CircleAvatar(
                  radius: 36,
                  backgroundColor: Color(0xFF0E1320),
                  child: Icon(Icons.music_note_rounded,
                      color: Colors.white, size: 36),
                ),
              ),
            ),
          ),
          const SizedBox(height: 22),

          // Track Name
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Text(
              p.basenameWithoutExtension(_currentPath),
              maxLines: 2,
              textAlign: TextAlign.center,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '${_currentIndex + 1} / ${widget.audioPaths.length}',
            style: const TextStyle(color: Colors.white60, fontSize: 12.5),
          ),
          const SizedBox(height: 16),

          // Seek Slider
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Column(
              children: [
                Slider(
                  value: valMs,
                  min: 0,
                  max: maxMs,
                  activeColor: primary,
                  inactiveColor: Colors.white24,
                  onChanged: (v) {
                    setState(() => _positionMs = v.toInt());
                  },
                  onChangeEnd: (v) {
                    NativeChannel.audioSeek(v.toInt());
                  },
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(_fmt(_positionMs),
                          style: const TextStyle(
                              color: Colors.white70, fontSize: 12)),
                      Text(_fmt(_durationMs),
                          style: const TextStyle(
                              color: Colors.white70, fontSize: 12)),
                    ],
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 10),

          // Playback Controls
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton(
                icon: Icon(
                  _repeatOne ? Icons.repeat_one_rounded : Icons.repeat_rounded,
                  color: _repeatOne ? primary : Colors.white60,
                  size: 26,
                ),
                onPressed: () => setState(() => _repeatOne = !_repeatOne),
              ),
              const SizedBox(width: 12),
              IconButton(
                icon: const Icon(Icons.skip_previous_rounded,
                    color: Colors.white, size: 36),
                onPressed: _currentIndex > 0
                    ? () => _playIndex(_currentIndex - 1)
                    : null,
              ),
              const SizedBox(width: 12),
              InkWell(
                borderRadius: BorderRadius.circular(40),
                onTap: _togglePlayPause,
                child: Container(
                  width: 68,
                  height: 68,
                  decoration: BoxDecoration(
                    color: primary,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: primary.withValues(alpha: 0.45),
                        blurRadius: 16,
                      ),
                    ],
                  ),
                  child: Icon(
                    _isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                    color: Colors.white,
                    size: 38,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              IconButton(
                icon: const Icon(Icons.skip_next_rounded,
                    color: Colors.white, size: 36),
                onPressed: _currentIndex + 1 < widget.audioPaths.length
                    ? () => _playIndex(_currentIndex + 1)
                    : null,
              ),
              const SizedBox(width: 12),
              IconButton(
                icon: const Icon(Icons.stop_rounded,
                    color: Colors.white60, size: 26),
                onPressed: () {
                  NativeChannel.audioStop();
                  Navigator.pop(context);
                },
              ),
            ],
          ),

          const SizedBox(height: 14),
          const Divider(color: Colors.white12),

          // Playlist in current folder
          Expanded(
            child: ListView.builder(
              itemCount: widget.audioPaths.length,
              itemBuilder: (context, idx) {
                final path = widget.audioPaths[idx];
                final active = idx == _currentIndex;
                return ListTile(
                  dense: true,
                  leading: Icon(
                    active
                        ? Icons.graphic_eq_rounded
                        : Icons.music_note_rounded,
                    color: active ? primary : Colors.white54,
                  ),
                  title: Text(
                    p.basename(path),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: active ? primary : Colors.white,
                      fontWeight: active ? FontWeight.bold : FontWeight.normal,
                    ),
                  ),
                  onTap: () => _playIndex(idx),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
