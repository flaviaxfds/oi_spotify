import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:permission_handler/permission_handler.dart';
import 'foreground_task_handler.dart';

enum VoiceState { idle, listening, processing, waitingForSong }

class VoiceService extends ChangeNotifier {
  final SpeechToText _speech = SpeechToText();
  final FlutterTts _tts = FlutterTts();

  VoiceState _state = VoiceState.idle;
  String _recognizedText = '';
  bool _isAvailable = false;
  bool _continuous = false;
  bool _isSpeaking = false;

  VoiceState get state => _state;
  String get recognizedText => _recognizedText;
  bool get isListening => _state == VoiceState.listening;
  bool get isWaitingForSong => _state == VoiceState.waitingForSong;
  bool get isContinuous => _continuous;

  Future<void> Function(String)? onSongRequested;
  VoidCallback? onPauseRequested;
  VoidCallback? onSkipRequested;
  VoidCallback? onResumeRequested;

  Future<void> initialize() async {
    if (Platform.isAndroid || Platform.isIOS) {
      await Permission.microphone.request();
    }
    _isAvailable = await _speech.initialize(
      onStatus: _onStatus,
      onError: (error) {
        if (_state == VoiceState.listening) {
          _state = VoiceState.idle;
          notifyListeners();
        }
        if (_continuous && !_isSpeaking) {
          Future.delayed(const Duration(milliseconds: 800), _listenLoop);
        }
      },
    );
    await _tts.setLanguage('pt-BR');
    await _tts.setSpeechRate(0.9);
    await _tts.setVolume(1.0);
    await _tts.setPitch(1.1);
  }

  void _onStatus(String status) {
    if (status == 'done' || status == 'notListening') {
      if (_state == VoiceState.listening) {
        _state = VoiceState.idle;
        notifyListeners();
      }
      if (_continuous &&
          !_isSpeaking &&
          _state != VoiceState.processing &&
          _state != VoiceState.waitingForSong) {
        Future.delayed(const Duration(milliseconds: 300), _listenLoop);
      }
    }
  }

  /// Aguarda o TTS terminar de falar antes de retornar,
  /// evitando que o microfone capture a voz do app.
  Future<void> speak(String text) async {
    _isSpeaking = true;
    await _speech.stop();

    final completer = Completer<void>();
    _tts.setCompletionHandler(() {
      _isSpeaking = false;
      if (!completer.isCompleted) completer.complete();
    });
    _tts.setErrorHandler((_) {
      _isSpeaking = false;
      if (!completer.isCompleted) completer.complete();
    });

    await _tts.stop();
    await _tts.speak(text);
    return completer.future;
  }

  Future<void> startContinuousListening() async {
    if (_continuous) return;
    _continuous = true;
    notifyListeners();

    // Inicia foreground service para manter o microfone vivo em background
    if (Platform.isAndroid) {
      await FlutterForegroundTask.startService(
        notificationTitle: 'Oi Spotify',
        notificationText: 'Aguardando "Oi, Spotify"...',
        callback: startCallback,
      );
    }

    await _listenLoop();
  }

  Future<void> stopContinuousListening() async {
    _continuous = false;
    await _speech.stop();
    _state = VoiceState.idle;
    notifyListeners();

    if (Platform.isAndroid) {
      await FlutterForegroundTask.stopService();
    }
  }

  Future<void> _listenLoop() async {
    if (!_continuous || !_isAvailable || _isSpeaking) return;
    if (_state == VoiceState.processing || _state == VoiceState.waitingForSong) return;
    if (_speech.isListening) return;

    _recognizedText = '';
    _state = VoiceState.listening;
    notifyListeners();

    await _speech.listen(
      onResult: _onResult,
      localeId: 'pt_BR',
      listenFor: const Duration(seconds: 8),
      pauseFor: const Duration(seconds: 2),
      listenOptions: SpeechListenOptions(partialResults: true),
    );
  }

  Future<void> startListening() async {
    if (!_isAvailable || _state == VoiceState.listening) return;
    _recognizedText = '';
    _state = VoiceState.listening;
    notifyListeners();
    await _speech.listen(
      onResult: _onResult,
      localeId: 'pt_BR',
      listenFor: const Duration(seconds: 10),
      pauseFor: const Duration(seconds: 2),
      listenOptions: SpeechListenOptions(partialResults: true),
    );
  }

  Future<void> stopListening() async {
    await _speech.stop();
    _state = VoiceState.idle;
    notifyListeners();
  }

  void _onResult(SpeechRecognitionResult result) {
    _recognizedText = result.recognizedWords.toLowerCase().trim();
    notifyListeners();
    if (!result.finalResult) return;
    _processCommand(_recognizedText);
  }

  void _processCommand(String text) {
    if (_state == VoiceState.waitingForSong) {
      if (text.isNotEmpty) {
        _state = VoiceState.processing;
        notifyListeners();
        onSongRequested?.call(text).then((_) {
          _state = VoiceState.idle;
          notifyListeners();
          if (_continuous) {
            Future.delayed(const Duration(milliseconds: 800), _listenLoop);
          }
        });
      } else {
        _state = VoiceState.idle;
        notifyListeners();
        if (_continuous) {
          Future.delayed(const Duration(milliseconds: 300), _listenLoop);
        }
      }
      return;
    }

    final hasWakeWord = text.contains('oi spotify') ||
        text.contains('oi, spotify') ||
        text.contains('ei spotify') ||
        text.contains('hey spotify');

    if (!hasWakeWord) {
      _state = VoiceState.idle;
      notifyListeners();
      if (_continuous) {
        Future.delayed(const Duration(milliseconds: 200), _listenLoop);
      }
      return;
    }

    if (text.contains('pausar') || text.contains('pausa')) {
      _state = VoiceState.idle;
      notifyListeners();
      onPauseRequested?.call();
      speak('Pausado.').then((_) {
        if (_continuous) Future.delayed(const Duration(milliseconds: 300), _listenLoop);
      });
    } else if (text.contains('pular') ||
        text.contains('proxima') ||
        text.contains('proximo')) {
      _state = VoiceState.idle;
      notifyListeners();
      onSkipRequested?.call();
      speak('Pulando.').then((_) {
        if (_continuous) Future.delayed(const Duration(milliseconds: 300), _listenLoop);
      });
    } else if (text.contains('continuar') || text.contains('retomar')) {
      _state = VoiceState.idle;
      notifyListeners();
      onResumeRequested?.call();
      speak('Continuando.').then((_) {
        if (_continuous) Future.delayed(const Duration(milliseconds: 300), _listenLoop);
      });
    } else {
      speak('Qual musica?').then((_) {
        _state = VoiceState.waitingForSong;
        notifyListeners();
        Future.delayed(const Duration(milliseconds: 300), startListening);
      });
    }
  }

  @override
  void dispose() {
    _continuous = false;
    _speech.cancel();
    _tts.stop();
    super.dispose();
  }
}
