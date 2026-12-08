import 'package:flutter/foundation.dart';

import '../core/app_text.dart';
import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;

class VoiceLanguage {
  final String id;
  final String name;
  final String nativeName;
  final String short;

  const VoiceLanguage({
    required this.id,
    required this.name,
    required this.nativeName,
    required this.short,
  });
}

class VoiceInputProvider extends ChangeNotifier {
  static const List<VoiceLanguage> languages = [
    VoiceLanguage(
      id: 'en_IN',
      name: 'English',
      nativeName: 'English (India)',
      short: 'EN',
    ),
    VoiceLanguage(
      id: 'kn_IN',
      name: 'Kannada',
      nativeName: 'ಕನ್ನಡ',
      short: 'KN',
    ),
    VoiceLanguage(
      id: 'hi_IN',
      name: 'Hindi',
      nativeName: 'हिन्दी',
      short: 'HI',
    ),
  ];

  static String _lastLocale = 'en_IN';

  final stt.SpeechToText _speech = stt.SpeechToText();
  bool _ready = false;
  bool _listening = false;
  bool _heardWords = false;
  bool _disposed = false;
  String _localeId = _lastLocale;
  String _textBeforeMic = '';

  void Function(String text)? onText;
  void Function(String message)? onMessage;

  bool get listening => _listening;
  String get localeId => _localeId;

  VoiceLanguage get language => languages.firstWhere(
        (l) => l.id == _localeId,
    orElse: () => languages.first,
  );

  Future<void> changeLanguage(String id, String currentText) async {
    if (id == _localeId) return;

    final wasListening = _listening;
    if (wasListening) {
      await _speech.stop();
      if (_disposed) return;
      _listening = false;
    }

    _localeId = id;
    _lastLocale = id;
    notifyListeners();

    if (wasListening) {
      await start(currentText);
    }
  }

  Future<bool> _init() async {
    if (_ready) return true;
    _ready = await _speech.initialize(
      onStatus: _onStatus,
      onError: _onError,
    );
    return _ready;
  }

  void _onStatus(String status) {
    if (_disposed) return;
    if ((status == 'notListening' || status == 'done') && _listening) {
      _listening = false;
      notifyListeners();
    }
  }

  void _onError(SpeechRecognitionError e) {
    if (_disposed) return;
    debugPrint('Speech error: ${e.errorMsg}');
    _listening = false;
    notifyListeners();

    final l = AppText.l;

    if (e.errorMsg == 'error_speech_timeout' ||
        e.errorMsg == 'error_no_match') {
      if (!_heardWords) {
        onMessage?.call(l.voiceNoSpeech(language.name));
      }
    } else if (e.errorMsg == 'error_permission') {
      onMessage?.call(l.micPermission);
    } else if (e.errorMsg == 'error_language_unavailable' ||
        e.errorMsg == 'error_language_not_supported') {
      onMessage?.call(l.voiceLangNotReady(language.name));
    } else if (e.errorMsg == 'error_network' ||
        e.errorMsg == 'error_network_timeout') {
      onMessage?.call(l.voiceNetworkError(e.errorMsg, language.name));
    } else {
      onMessage?.call(l.speechError(e.errorMsg));
    }
  }

  void _onResult(SpeechRecognitionResult result) {
    if (_disposed) return;

    final words = result.recognizedWords.trim();
    if (words.isEmpty) return;

    _heardWords = true;
    final full = _textBeforeMic.isEmpty ? words : '$_textBeforeMic $words';
    onText?.call(full);
  }

  Future<void> start(String currentText) async {
    final ok = await _init();
    if (!ok) {
      onMessage?.call(AppText.l.micPermissionNeeded);
      return;
    }
    if (_disposed) return;

    _textBeforeMic = currentText.trim();
    _heardWords = false;
    _listening = true;
    notifyListeners();

    await _speech.listen(
      onResult: _onResult,
      listenOptions: stt.SpeechListenOptions(
        localeId: _localeId,
        listenFor: const Duration(seconds: 30),
        pauseFor: const Duration(seconds: 3),
        partialResults: true,
        cancelOnError: true,
        listenMode: stt.ListenMode.dictation,
      ),
    );
  }

  Future<void> stop() async {
    if (!_listening) return;
    await _speech.stop();
    if (_disposed) return;
    _listening = false;
    notifyListeners();
  }

  Future<void> cancel() async {
    await _speech.cancel();
    if (_disposed) return;
    onText?.call(_textBeforeMic);
    _listening = false;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    onText = null;
    onMessage = null;
    _speech.cancel();
    super.dispose();
  }
}