import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;

/// Unified Speech-to-Text + Text-to-Speech controller for Kisan Saathi.
/// Supports confidence checking, partial transcript streaming, and variable-speed TTS.
class VoiceService {
  final stt.SpeechToText _speech = stt.SpeechToText();
  final FlutterTts _tts = FlutterTts();

  bool _sttInitialized = false;
  bool _sttAvailable = false;
  bool _ttsInitialized = false;
  String? _speakingId;
  bool _isSpeaking = false;
  double _speechRate = 0.5;

  bool get isListening => _speech.isListening;
  bool get isSttAvailable => _sttAvailable;
  bool get isSpeaking => _isSpeaking;
  String? get currentSpeakingId => _speakingId;
  double get speechRate => _speechRate;

  Future<bool> initStt({
    required void Function(bool listening) onListeningChanged,
    required void Function(String error) onError,
  }) async {
    if (_sttInitialized) return _sttAvailable;
    try {
      _sttAvailable = await _speech.initialize(
        onStatus: (status) {
          if (status == 'listening') {
            onListeningChanged(true);
          } else if (status == 'notListening' || status == 'done') {
            onListeningChanged(false);
          }
        },
        onError: (SpeechRecognitionError error) {
          onListeningChanged(false);
          onError(error.errorMsg);
        },
      );
      _sttInitialized = true;
      return _sttAvailable;
    } catch (e) {
      _sttInitialized = true;
      _sttAvailable = false;
      onError(e.toString());
      return false;
    }
  }

  Future<void> startListening({
    required String localeId,
    required void Function(String words, bool isFinal, double confidence) onResult,
    required void Function(bool listening) onListeningChanged,
    required void Function(String error) onError,
  }) async {
    final ok = await initStt(
      onListeningChanged: onListeningChanged,
      onError: onError,
    );
    if (!ok) {
      onError('mic_unavailable');
      return;
    }

    await stopSpeaking();
    onListeningChanged(true);

    try {
      await _speech.listen(
        onResult: (SpeechRecognitionResult result) {
          final conf = result.hasConfidenceRating ? result.confidence : 1.0;
          onResult(result.recognizedWords, result.finalResult, conf);
          if (result.finalResult) {
            onListeningChanged(false);
          }
        },
        listenOptions: stt.SpeechListenOptions(
          localeId: localeId,
          listenMode: stt.ListenMode.dictation,
          partialResults: true,
          cancelOnError: true,
          listenFor: const Duration(seconds: 25),
          pauseFor: const Duration(seconds: 3),
        ),
      );
    } catch (e) {
      onListeningChanged(false);
      onError(e.toString());
    }
  }

  Future<void> stopListening() async {
    try {
      await _speech.stop();
    } catch (_) {}
  }

  Future<void> initTts({
    required void Function(String? speakingId) onSpeakingChanged,
  }) async {
    if (_ttsInitialized) return;
    try {
      await _tts.setVolume(1.0);
      await _tts.setPitch(1.0);
      await _tts.setSpeechRate(_speechRate);

      _tts.setStartHandler(() {
        _isSpeaking = true;
        onSpeakingChanged(_speakingId);
      });
      _tts.setCompletionHandler(() {
        _isSpeaking = false;
        _speakingId = null;
        onSpeakingChanged(null);
      });
      _tts.setCancelHandler(() {
        _isSpeaking = false;
        _speakingId = null;
        onSpeakingChanged(null);
      });
      _tts.setErrorHandler((msg) {
        debugPrint('[VoiceService] TTS error: $msg');
        _isSpeaking = false;
        _speakingId = null;
        onSpeakingChanged(null);
      });
      _ttsInitialized = true;
    } catch (e) {
      debugPrint('[VoiceService] TTS init warning: $e');
    }
  }

  Future<void> setSpeechRate(double rate) async {
    _speechRate = rate;
    try {
      await _tts.setSpeechRate(rate);
    } catch (_) {}
  }

  Future<void> speak({
    required String messageId,
    required String text,
    required String locale,
    required void Function(String? speakingId) onSpeakingChanged,
  }) async {
    await initTts(onSpeakingChanged: onSpeakingChanged);

    if (_isSpeaking && _speakingId == messageId) {
      await stopSpeaking(onSpeakingChanged: onSpeakingChanged);
      return;
    }

    await stopSpeaking();
    _speakingId = messageId;
    _isSpeaking = true;
    onSpeakingChanged(_speakingId);

    try {
      await _tts.setLanguage(locale);
      await _tts.setSpeechRate(_speechRate);
      await _tts.speak(text);
    } catch (e) {
      debugPrint('[VoiceService] TTS speak warning: $e');
      _isSpeaking = false;
      _speakingId = null;
      onSpeakingChanged(null);
    }
  }

  Future<void> stopSpeaking({
    void Function(String? speakingId)? onSpeakingChanged,
  }) async {
    try {
      await _tts.stop();
    } catch (_) {}
    _isSpeaking = false;
    _speakingId = null;
    onSpeakingChanged?.call(null);
  }
}
