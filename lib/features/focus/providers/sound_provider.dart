import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:audioplayers/audioplayers.dart';
import '../models/sound_option.dart';

class SoundState {
  final SoundOption selected;
  final double volume;
  final bool isPlaying;
  final bool isLoading;
  final String customStreamUrl;
  final String? error;

  const SoundState({
    required this.selected,
    required this.volume,
    required this.isPlaying,
    required this.isLoading,
    required this.customStreamUrl,
    this.error,
  });

  SoundState copyWith({
    SoundOption? selected,
    double? volume,
    bool? isPlaying,
    bool? isLoading,
    String? customStreamUrl,
    String? error,
    bool clearError = false,
  }) {
    return SoundState(
      selected: selected ?? this.selected,
      volume: volume ?? this.volume,
      isPlaying: isPlaying ?? this.isPlaying,
      isLoading: isLoading ?? this.isLoading,
      customStreamUrl: customStreamUrl ?? this.customStreamUrl,
      error: clearError ? null : (error ?? this.error),
    );
  }
}

class SoundNotifier extends StateNotifier<SoundState> {
  final AudioPlayer _player = AudioPlayer();
  double _playerVolume = 0;
  Timer? _fadeTimer;
  Timer? _reconnectTimer;
  Timer? _stableTimer;
  int _reconnectAttempts = 0;
  static const _fadeDuration = Duration(milliseconds: 1200);
  static const _fadeSteps = 24;
  static const _maxReconnectAttempts = 8;

  SoundNotifier()
      : super(SoundState(
          selected: kBundledSounds[0],
          volume: 0.65,
          isPlaying: false,
          isLoading: false,
          customStreamUrl: kDefaultStreamUrl,
        )) {
    // Keep the CPU awake and hold audio focus so playback survives
    // screen lock / timeout on Android.
    _player.setAudioContext(AudioContext(
      android: const AudioContextAndroid(
        isSpeakerphoneOn: false,
        stayAwake: true,
        contentType: AndroidContentType.music,
        usageType: AndroidUsageType.media,
        audioFocus: AndroidAudioFocus.gain,
      ),
      iOS: AudioContextIOS(
        category: AVAudioSessionCategory.playback,
        options: const {},
      ),
    ));

    _player.onPlayerComplete.listen((_) => _onPlaybackEnded());
    _player.onLog.listen((_) {}, onError: (Object _) => _onPlaybackEnded());
  }

  /// Looping assets and streams shouldn't complete; if one does, quietly
  /// restart instead of leaving the user in silence.
  void _onPlaybackEnded() {
    if (!mounted) return;
    if (state.selected.source == SoundSource.asset && state.isPlaying) {
      // ReleaseMode.loop normally handles looping, but some devices still
      // fire a completion event at the end of long assets — restart.
      _startPlayback(fadeIn: false);
      return;
    }
    if (state.selected.source == SoundSource.stream && state.isPlaying) {
      if (_reconnectAttempts >= _maxReconnectAttempts) {
        state = state.copyWith(
          isPlaying: false,
          error: 'Stream dropped. Tap play to reconnect.',
        );
        return;
      }
      _reconnectAttempts++;
      // Exponential backoff: 2s, 4s, 8s ... capped at 30s, so a longer
      // network blip doesn't burn every attempt in seconds.
      final delay =
          Duration(seconds: (2 << (_reconnectAttempts - 1)).clamp(2, 30));
      _reconnectTimer?.cancel();
      _reconnectTimer = Timer(delay, () {
        if (mounted && state.isPlaying) _startPlayback(fadeIn: false);
      });
    } else {
      state = state.copyWith(isPlaying: false);
    }
  }

  Future<void> select(SoundOption sound) async {
    if (sound.id == state.selected.id) return;
    final wasPlaying = state.isPlaying;
    await _fadeOutAndStop();
    state = state.copyWith(selected: sound, isPlaying: false, clearError: true);
    if (wasPlaying && sound.source != SoundSource.none) {
      await play();
    }
  }

  Future<void> play() async {
    final sound = state.selected;
    if (sound.source == SoundSource.none) return;
    _reconnectAttempts = 0;
    state = state.copyWith(isLoading: true, isPlaying: true, clearError: true);
    await _startPlayback(fadeIn: true);
  }

  Future<void> _startPlayback({required bool fadeIn}) async {
    final sound = state.selected;
    try {
      if (sound.source == SoundSource.asset) {
        await _player.setReleaseMode(ReleaseMode.loop);
        if (fadeIn) await _setPlayerVolume(0);
        await _player
            .play(AssetSource(sound.assetPath!.replaceFirst('assets/', '')));
      } else {
        final url = sound.streamUrl ?? state.customStreamUrl;
        await _player.setReleaseMode(ReleaseMode.release);
        if (fadeIn) await _setPlayerVolume(0);
        await _player.play(UrlSource(url));
      }

      if (fadeIn) {
        _fadeTo(state.volume);
      } else {
        await _setPlayerVolume(state.volume);
      }

      if (mounted) {
        state = state.copyWith(isPlaying: true, isLoading: false);
        // If the stream stays up for 20s, treat it as stable and forget
        // past drops — otherwise routine radio hiccups eventually exhaust
        // the retry budget mid-session.
        _stableTimer?.cancel();
        _stableTimer = Timer(const Duration(seconds: 20), () {
          if (mounted && state.isPlaying) _reconnectAttempts = 0;
        });
      }
    } catch (e) {
      if (mounted) {
        state = state.copyWith(
          isPlaying: false,
          isLoading: false,
          error: 'Could not load audio. Check the URL or your connection.',
        );
      }
    }
  }

  /// Ramp player volume to [target] over [_fadeDuration].
  void _fadeTo(double target, {void Function()? onDone}) {
    _fadeTimer?.cancel();
    final stepMs = _fadeDuration.inMilliseconds ~/ _fadeSteps;
    final start = _playerVolume;
    var step = 0;
    _fadeTimer = Timer.periodic(Duration(milliseconds: stepMs), (t) {
      step++;
      final progress = step / _fadeSteps;
      final vol = (start + (target - start) * progress).clamp(0.0, 1.0);
      _playerVolume = vol;
      _player.setVolume(vol);
      if (step >= _fadeSteps) {
        t.cancel();
        onDone?.call();
      }
    });
  }

  Future<void> _fadeOutAndStop() async {
    _reconnectTimer?.cancel();
    if (!state.isPlaying) {
      await _player.stop();
      return;
    }
    final completer = Completer<void>();
    _fadeTo(0, onDone: () async {
      await _player.stop();
      await _setPlayerVolume(state.volume);
      if (!completer.isCompleted) completer.complete();
    });
    // Safety: never hang longer than the fade itself.
    await completer.future
        .timeout(_fadeDuration + const Duration(milliseconds: 300), onTimeout: () async {
      await _player.stop();
    });
  }

  Future<void> stop() async {
    state = state.copyWith(isPlaying: false);
    await _fadeOutAndStop();
  }

  Future<void> _setPlayerVolume(double v) async {
    _playerVolume = v;
    await _player.setVolume(v);
  }

  Future<void> setVolume(double v) async {
    _fadeTimer?.cancel();
    await _setPlayerVolume(v);
    state = state.copyWith(volume: v);
  }

  Future<void> setCustomStreamUrl(String url) async {
    final updated = streamSoundOption(url);
    await _fadeOutAndStop();
    state = state.copyWith(
      customStreamUrl: url,
      selected: updated,
      isPlaying: false,
      clearError: true,
    );
  }

  @override
  void dispose() {
    _fadeTimer?.cancel();
    _reconnectTimer?.cancel();
    _stableTimer?.cancel();
    _player.dispose();
    super.dispose();
  }
}

final soundProvider =
    StateNotifierProvider<SoundNotifier, SoundState>((ref) => SoundNotifier());
