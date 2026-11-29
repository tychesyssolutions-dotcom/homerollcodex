// Voice: the app speaks (text-to-speech, the phone's own voice, works
// offline) and listens (speech-to-text via the phone's speech service,
// usually Google's; may need internet unless an offline language pack is
// installed). Both are optional and controlled by switches in Settings.

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:speech_to_text/speech_to_text.dart';

/// Result of trying to listen.
enum ListenError { none, unavailable, noSpeech, failed }

class Voice {
  Voice._();

  static final _tts = FlutterTts();
  static final _stt = SpeechToText();
  static bool _sttReady = false;
  static String? _ttsLang;
  static bool _handlers = false;
  static Completer<String>? _active;
  static String _lastHeard = '';

  /// True while the phone is reading something aloud (speaker buttons show
  /// a stop icon then).
  static final speaking = ValueNotifier<bool>(false);

  /// Speaks [text] and waits until it has been said (at most [max]), so
  /// the app can listen for the answer straight after a question.
  static Future<void> sayAndWait(String text, String lang, {Duration? max}) async {
    await say(text, lang);
    // About 110 ms a letter at the slow rate, plus a little; never forever.
    final cap = max ?? Duration(milliseconds: 1500 + text.length * 110);
    final end = DateTime.now().add(cap);
    while (speaking.value && DateTime.now().isBefore(end)) {
      await Future<void>.delayed(const Duration(milliseconds: 120));
    }
  }

  /// Speaker button: reads [text], or stops if already reading.
  static Future<void> toggle(String text, String lang) async {
    if (speaking.value) return stopSpeaking();
    await say(text, lang);
  }

  /// Phone locale codes for each app language.
  static const _locales = {'te': 'te-IN', 'hi': 'hi-IN', 'en': 'en-IN'};

  /// Speaks [text] in the app language. If the phone has no voice for it
  /// (some phones lack Telugu), falls back to Hindi, then English.
  /// Returns the language actually used, or null if speaking failed.
  static Future<String?> say(String text, String lang) async {
    try {
      if (!_handlers) {
        _handlers = true;
        void done() => speaking.value = false;
        _tts.setCompletionHandler(done);
        _tts.setCancelHandler(done);
        _tts.setErrorHandler((_) => done());
      }
      final used = await _pickTtsLang(lang);
      await _tts.stop();
      speaking.value = true;
      await _tts.setSpeechRate(0.42); // a little slower: easier for elders
      await _tts.speak(text);
      return used;
    } catch (e) {
      debugPrint('Voice.say failed: $e');
      speaking.value = false;
      return null;
    }
  }

  static Future<void> stopSpeaking() async {
    speaking.value = false;
    try {
      await _tts.stop();
    } catch (_) {}
  }

  static Future<String> _pickTtsLang(String lang) async {
    for (final l in [lang, 'hi', 'en']) {
      final code = _locales[l]!;
      if (_ttsLang == code) return l;
      final ok = await _tts.isLanguageAvailable(code);
      if (ok == true || ok == 1) {
        await _tts.setLanguage(code);
        _ttsLang = code;
        return l;
      }
    }
    return 'en';
  }

  /// Listens once and returns what was said (or an error). The phone asks
  /// for microphone permission the first time.
  static Future<({String text, ListenError error})> listen(
    String lang, {
    void Function(String partial)? onPartial,
    Duration maxListen = const Duration(seconds: 12),
  }) async {
    try {
      if (!_sttReady) {
        // The speech service can stop or fail without a final result; these
        // end the wait at once instead of after the full timeout.
        _sttReady = await _stt.initialize(
          onStatus: (st) {
            if ((st == 'done' || st == 'notListening') && _active != null) {
              final c = _active!;
              Future<void>.delayed(const Duration(milliseconds: 400), () {
                if (!c.isCompleted) c.complete(_lastHeard);
              });
            }
          },
          onError: (_) {
            final c = _active;
            if (c != null && !c.isCompleted) c.complete(_lastHeard);
          },
        );
      }
      if (!_sttReady) return (text: '', error: ListenError.unavailable);
      await stopSpeaking(); // don't listen to ourselves
      final done = Completer<String>();
      _active = done;
      _lastHeard = '';
      await _stt.listen(
        onResult: (r) {
          _lastHeard = r.recognizedWords;
          onPartial?.call(_lastHeard);
          if (r.finalResult && !done.isCompleted) done.complete(_lastHeard);
        },
        listenOptions: SpeechListenOptions(
          localeId: _locales[lang]!.replaceAll('-', '_'),
          listenFor: maxListen,
          pauseFor: const Duration(seconds: 3),
          partialResults: true,
          cancelOnError: true,
        ),
      );
      final text = await done.future
          .timeout(maxListen + const Duration(seconds: 1), onTimeout: () => _lastHeard);
      _active = null;
      await _stt.stop();
      if (text.trim().isEmpty) return (text: '', error: ListenError.noSpeech);
      return (text: text.trim(), error: ListenError.none);
    } catch (e) {
      debugPrint('Voice.listen failed: $e');
      return (text: '', error: ListenError.failed);
    }
  }

  static Future<void> stopListening() async {
    try {
      await _stt.stop();
    } catch (_) {}
  }
}
