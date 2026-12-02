import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tts/flutter_tts.dart';

import '../../../core/utils/text_utils.dart';

/// Where playback stands for one message.
enum SpeechState { idle, preparing, speaking, paused }

/// One reading session: which message is being read and how far along it is.
@immutable
class SpeechSession {
  const SpeechSession({
    this.messageId,
    this.state = SpeechState.idle,
    this.progress = 0,
    this.chunkIndex = 0,
    this.chunkCount = 0,
  });

  /// The message currently being read, or null when nothing is playing.
  final String? messageId;
  final SpeechState state;

  /// 0..1 across the message, used by the progress ring and the bar.
  final double progress;
  final int chunkIndex;
  final int chunkCount;

  bool get isActive => state != SpeechState.idle;
  bool get isPlaying => state == SpeechState.speaking;
  bool get isPaused => state == SpeechState.paused;

  /// True when this message is the one being read (playing or paused).
  bool belongsTo(String id) => messageId == id && isActive;

  SpeechSession copyWith({
    String? messageId,
    SpeechState? state,
    double? progress,
    int? chunkIndex,
    int? chunkCount,
  }) {
    return SpeechSession(
      messageId: messageId ?? this.messageId,
      state: state ?? this.state,
      progress: progress ?? this.progress,
      chunkIndex: chunkIndex ?? this.chunkIndex,
      chunkCount: chunkCount ?? this.chunkCount,
    );
  }

  static const idle = SpeechSession();
}

/// Text-to-speech, chunked so progress is real rather than guessed.
///
/// Engines expose no position within an utterance, so the answer is split into
/// sentence-sized pieces and spoken one at a time. That gives the UI a genuine
/// fraction done, makes pause/resume reliable across engines, and lets a long
/// answer survive Android's utterance size limits.
abstract class SpeechService {
  Future<bool> initialise();
  Future<void> speak(String chunk);
  Future<void> stop();
  Future<void> pause();
  Future<void> resume();

  /// Called when an utterance finishes on its own.
  set onChunkDone(void Function()? callback);
  set onError(void Function(Object error)? callback);

  Future<void> setLanguage(String code);
  Future<void> setRate(double rate);
  Future<void> dispose();
}

/// Thin wrapper over `flutter_tts`, kept behind an interface so tests can drive
/// the controller without a platform channel.
class PlatformSpeechService implements SpeechService {
  PlatformSpeechService([FlutterTts? tts]) : _tts = tts ?? FlutterTts();

  final FlutterTts _tts;
  bool _ready = false;

  @override
  void Function()? onChunkDone;

  @override
  void Function(Object error)? onError;

  @override
  Future<bool> initialise() async {
    if (_ready) return true;
    try {
      await _tts.awaitSpeakCompletion(true);
      _tts.setCompletionHandler(() => onChunkDone?.call());
      _tts.setErrorHandler((message) => onError?.call(message));
      // Android calls this when the app loses audio focus mid-utterance.
      _tts.setCancelHandler(() => onChunkDone?.call());
      _ready = true;
      return true;
    } on Object catch (error) {
      onError?.call(error);
      return false;
    }
  }

  @override
  Future<void> speak(String chunk) async {
    await _tts.speak(chunk);
  }

  @override
  Future<void> stop() => _tts.stop();

  @override
  Future<void> pause() => _tts.pause();

  @override
  Future<void> resume() => _tts.speak('');

  @override
  Future<void> setLanguage(String code) async {
    // Uzbek has no engine voice on most devices; fall back to the closest
    // voice that exists rather than failing outright.
    final wanted = switch (code) {
      'ru' => 'ru-RU',
      'en' => 'en-US',
      _ => 'uz-UZ',
    };
    try {
      final available = await _tts.getLanguages;
      final list = (available is List)
          ? available.map((e) => e.toString().toLowerCase()).toList()
          : const <String>[];
      final resolved = list.contains(wanted.toLowerCase())
          ? wanted
          : (list.any((l) => l.startsWith(code))
                ? list.firstWhere((l) => l.startsWith(code))
                : 'en-US');
      await _tts.setLanguage(resolved);
    } on Object {
      await _tts.setLanguage('en-US');
    }
  }

  @override
  Future<void> setRate(double rate) async {
    // Engines expect 0.0..1.0 where 0.5 is normal speech.
    await _tts.setSpeechRate(rate.clamp(0.2, 1.0));
  }

  @override
  Future<void> dispose() async {
    try {
      await _tts.stop();
    } on Object {
      // Nothing to stop.
    }
  }
}

final speechServiceProvider = Provider<SpeechService>((ref) {
  final service = PlatformSpeechService();
  ref.onDispose(service.dispose);
  return service;
});

/// Drives one reading session at a time across the whole app.
///
/// Only one answer is ever spoken; starting another replaces it, which is what
/// a reader expects from a play button that lives on every message.
class SpeechController extends Notifier<SpeechSession> {
  @override
  SpeechSession build() {
    final service = ref.watch(speechServiceProvider);
    service.onChunkDone = _handleChunkDone;
    service.onError = _handleError;
    ref.onDispose(() {
      service.onChunkDone = null;
      service.onError = null;
    });
    return SpeechSession.idle;
  }

  SpeechService get _service => ref.read(speechServiceProvider);

  List<String> _chunks = const [];
  int _index = 0;
  String _language = 'uz';
  double _rate = 0.5;

  /// Reads [text] aloud. Calling it for the message already playing toggles
  /// pause/resume; calling it for a different one starts over there.
  Future<void> toggle({
    required String messageId,
    required String text,
    required String languageCode,
    double rate = 0.5,
  }) async {
    final plain = stripMarkdownForSpeech(text);
    if (plain.trim().isEmpty) return;

    if (state.belongsTo(messageId)) {
      if (state.isPaused) {
        await resume();
      } else {
        await pause();
      }
      return;
    }

    await stop();
    _language = languageCode;
    _rate = rate;

    if (!await _service.initialise()) return;
    await _service.setLanguage(languageCode);
    await _service.setRate(rate);

    _chunks = splitForSpeech(plain);
    if (_chunks.isEmpty) return;
    _index = 0;
    state = SpeechSession(
      messageId: messageId,
      state: SpeechState.preparing,
      chunkCount: _chunks.length,
    );
    await _speakCurrent();
  }

  Future<void> _speakCurrent() async {
    if (_index >= _chunks.length) {
      state = SpeechSession.idle;
      return;
    }
    state = state.copyWith(
      state: SpeechState.speaking,
      chunkIndex: _index,
      progress: _chunks.isEmpty ? 0 : _index / _chunks.length,
    );
    await _service.speak(_chunks[_index]);
  }

  void _handleChunkDone() {
    // The platform reports completion on its own thread; keep the state change
    // on the main isolate and ignore late callbacks from a stopped session.
    scheduleMicrotask(() async {
      if (state.state != SpeechState.speaking) return;
      _index++;
      await _speakCurrent();
    });
  }

  void _handleError(Object error) {
    if (kDebugMode) {
      // ignore: avoid_print
      print('TTS error: $error');
    }
    state = SpeechSession.idle;
  }

  Future<void> pause() async {
    if (state.state != SpeechState.speaking) return;
    await _service.pause();
    state = state.copyWith(state: SpeechState.paused);
  }

  Future<void> resume() async {
    if (state.state != SpeechState.paused) return;
    // Engines resume inconsistently; restarting the current chunk is exact
    // and is what the reader hears as "continue".
    await _service.stop();
    await _speakCurrent();
  }

  /// Jumps to a fraction of the message, rounded to a chunk boundary.
  Future<void> seek(double fraction) async {
    if (!state.isActive || _chunks.isEmpty) return;
    final target = (fraction.clamp(0.0, 1.0) * _chunks.length).floor();
    _index = target.clamp(0, _chunks.length - 1);
    await _service.stop();
    await _speakCurrent();
  }

  Future<void> skipChunk({required bool forward}) async {
    if (!state.isActive || _chunks.isEmpty) return;
    final next = _index + (forward ? 1 : -1);
    if (next < 0 || next >= _chunks.length) return;
    _index = next;
    await _service.stop();
    await _speakCurrent();
  }

  Future<void> stop() async {
    if (state.isActive) {
      await _service.stop();
    }
    _chunks = const [];
    _index = 0;
    state = SpeechSession.idle;
  }

  /// Re-reads the current chunk after a rate change.
  Future<void> setRate(double rate) async {
    _rate = rate;
    await _service.setRate(rate);
    if (state.isPlaying) {
      await _service.stop();
      await _speakCurrent();
    }
  }

  String get language => _language;
  double get rate => _rate;
}

final speechControllerProvider =
    NotifierProvider<SpeechController, SpeechSession>(SpeechController.new);

/// Whether this message is the one being spoken right now.
final isSpeakingProvider = Provider.family<bool, String>((ref, messageId) {
  return ref.watch(speechControllerProvider).belongsTo(messageId);
});
