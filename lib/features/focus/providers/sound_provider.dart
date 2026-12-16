import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart';
import '../models/sound_option.dart';
import '../services/sound_prefs_store.dart';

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
  final AudioPlayer _player;
  final SoundPrefsStore? _prefs;

  /// Set once the user picks a sound, so a slow restore can't override it.
  bool _userPicked = false;
  double _playerVolume = 0;
  Timer? _fadeTimer;
  Timer? _reconnectTimer;
  int _reconnectAttempts = 0;
  static const _fadeDuration = Duration(milliseconds: 1200);
  static const _fadeSteps = 24;
  static const _maxReconnectAttempts = 8;

  SoundNotifier({SoundPrefsStore? prefs, AudioPlayer? player})
      : _prefs = prefs,
        _player = player ?? AudioPlayer(),
        super(SoundState(
          selected: kBundledSounds[0],
          volume: 0.65,
          isPlaying: false,
          isLoading: false,
          customStreamUrl: kDefaultStreamUrl,
        )) {
    // Watch for stream drops. just_audio surfaces network failures here;
    // for a live stream we reconnect instead of leaving the user in silence.
    _player.playbackEventStream.listen(
      (_) {},
      onError: (Object e, StackTrace st) => _onStreamError(),
    );
    _player.processingStateStream.listen((s) {
      if (s == ProcessingState.completed &&
          state.selected.source == SoundSource.stream &&
          state.isPlaying) {
        _onStreamError();
      }
    });
    _restore();
  }

  /// Restores the last picked sound (and custom stream URL).
  Future<void> _restore() async {
    final saved = await _prefs?.load();
    if (saved == null || !mounted || _userPicked || state.isPlaying) return;
    final url = saved.customStreamUrl ?? state.customStreamUrl;
    final SoundOption option;
    if (saved.selectedId == 'stream') {
      option = streamSoundOption(url);
    } else {
      final match = kBundledSounds.where((s) => s.id == saved.selectedId);
      if (match.isEmpty) return;
      option = match.first;
    }
    state = state.copyWith(selected: option, customStreamUrl: url);
  }

  void _persist() {
    _prefs?.save(SoundPrefs(
      selectedId: state.selected.id,
      customStreamUrl: state.customStreamUrl,
    ));
  }

  void _onStreamError() {
    if (!mounted) return;
    if (state.selected.source != SoundSource.stream || !state.isPlaying) return;
    if (_reconnectAttempts >= _maxReconnectAttempts) {
      state = state.copyWith(
        isPlaying: false,
        error: 'Stream dropped. Tap play to reconnect.',
      );
      return;
    }
    _reconnectAttempts++;
    final delay =
        Duration(seconds: (2 << (_reconnectAttempts - 1)).clamp(2, 30));
    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(delay, () {
      if (mounted && state.isPlaying) _startPlayback(fadeIn: false);
    });
  }

  Future<void> select(SoundOption sound) async {
    _userPicked = true;
    if (sound.id == state.selected.id) return;
    final wasPlaying = state.isPlaying;
    await _fadeOutAndStop();
    state = state.copyWith(selected: sound, isPlaying: false, clearError: true);
    _persist();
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
      if (fadeIn) await _setPlayerVolume(0);

      if (sound.source == SoundSource.asset) {
        await _player.setLoopMode(LoopMode.one);
        // Native gapless looping — no manual restart, no seam.
        await _player.setAsset(sound.assetPath!);
      } else {
        final url = sound.streamUrl ?? state.customStreamUrl;
        await _player.setLoopMode(LoopMode.off);
        await _player.setUrl(url);
      }

      // NOTE: just_audio's play() Future only completes when playback
      // *finishes*, so it must NOT be awaited — awaiting it would block the
      // fade-in below and leave volume pinned at 0 (silent).
      _player.play();

      if (fadeIn) {
        _fadeTo(state.volume);
      } else {
        await _setPlayerVolume(state.volume);
      }

      if (mounted) {
        state = state.copyWith(isPlaying: true, isLoading: false);
        // Stable for 20s → forget past drops so routine radio hiccups
        // don't eventually exhaust the retry budget.
        Timer(const Duration(seconds: 20), () {
          if (mounted && state.isPlaying) _reconnectAttempts = 0;
        });
      }
    } catch (e) {
      if (state.selected.source == SoundSource.stream && state.isPlaying) {
        _onStreamError();
        return;
      }
      if (mounted) {
        state = state.copyWith(
          isPlaying: false,
          isLoading: false,
          error: 'Could not load audio. Check the URL or your connection.',
        );
      }
    }
  }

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
    await completer.future.timeout(
        _fadeDuration + const Duration(milliseconds: 300), onTimeout: () async {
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
    _userPicked = true;
    final updated = streamSoundOption(url);
    await _fadeOutAndStop();
    state = state.copyWith(
      customStreamUrl: url,
      selected: updated,
      isPlaying: false,
      clearError: true,
    );
    _persist();
  }

  @override
  void dispose() {
    _fadeTimer?.cancel();
    _reconnectTimer?.cancel();
    _player.dispose();
    super.dispose();
  }
}

final soundProvider = StateNotifierProvider<SoundNotifier, SoundState>(
    (ref) => SoundNotifier(prefs: ref.read(soundPrefsStoreProvider)));
