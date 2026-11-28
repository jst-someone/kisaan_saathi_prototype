import 'dart:async';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../models/voice_models.dart';
import '../services/assistant_api.dart';
import '../services/voice_service.dart';
import '../theme/app_colors.dart';
import '../widgets/message_audio_card.dart';
import '../widgets/pulsing_mic_button.dart';

/// Voice-First Kisan Saathi Prototype Home Screen tailored for rural Bihar
/// supporting Hindi, Bhojpuri, Magahi, Maithili, and English.
class VoiceHomeScreen extends StatefulWidget {
  final AssistantApi? apiOverride;
  final VoiceService? voiceOverride;
  final bool autoPlayWelcomeOnStart;

  const VoiceHomeScreen({
    super.key,
    this.apiOverride,
    this.voiceOverride,
    this.autoPlayWelcomeOnStart = true,
  });

  @override
  State<VoiceHomeScreen> createState() => _VoiceHomeScreenState();
}

class _VoiceHomeScreenState extends State<VoiceHomeScreen> {
  static const List<String> _biharDistricts = [
    'Patna',
    'Gaya',
    'Muzaffarpur',
    'Bhagalpur',
    'Darbhanga',
  ];

  late final AssistantApi _api;
  late final VoiceService _voice;
  final ImagePicker _imagePicker = ImagePicker();
  final ScrollController _scrollController = ScrollController();
  final TextEditingController _textController = TextEditingController();

  FarmerDialect _dialect = FarmerDialect.hindi;
  String _district = 'Patna';
  DataMode _mode = DataMode.live;

  BackendHealth? _health;
  bool _isListening = false;
  bool _isLoading = false;
  bool _connectionWarning = false;
  bool _showTextFallback = false;
  bool _submittedCurrentVoiceTurn = false;
  String _liveTranscript = '';
  String? _speakingId;
  double _speechRate = 0.5;
  String? _lastFailedQuery;

  final List<VoiceChatMessage> _messages = [];

  bool get _isEn => _dialect.isEnglish;

  @override
  void initState() {
    super.initState();
    _api = widget.apiOverride ?? AssistantApi();
    _voice = widget.voiceOverride ?? VoiceService();
    _bootstrap();
  }

  Future<void> _bootstrap() async {
    _addWelcomeMessage();
    final health = await _api.checkHealth();
    if (!mounted) return;
    setState(() {
      _health = health;
      _connectionWarning = !health.reachable;
    });

    if (widget.autoPlayWelcomeOnStart) {
      unawaited(_speakMessage(_messages.first));
    }
  }

  void _addWelcomeMessage() {
    final msg = VoiceChatMessage(
      id: 'welcome-${DateTime.now().millisecondsSinceEpoch}',
      role: 'assistant',
      text: _dialect.welcomeMessage,
      speechText: _dialect.welcomeMessage,
      intent: 'WELCOME',
      dataSource: _mode == DataMode.demo ? 'demo' : 'system',
      createdAt: DateTime.now(),
    );
    setState(() {
      if (_messages.isEmpty) {
        _messages.add(msg);
      } else {
        _messages[0] = msg;
      }
    });
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _textController.dispose();
    _voice.stopListening();
    _voice.stopSpeaking();
    super.dispose();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _speakMessage(VoiceChatMessage msg) async {
    await _voice.speak(
      messageId: msg.id,
      text: msg.speechText,
      locale: _dialect.ttsLocale,
      onSpeakingChanged: (speakingId) {
        if (!mounted) return;
        setState(() {
          _speakingId = speakingId;
        });
      },
    );
  }

  Future<void> _toggleSpeechRate() async {
    final nextRate = _speechRate < 0.48 ? 0.52 : 0.42;
    await _voice.setSpeechRate(nextRate);
    if (!mounted) return;
    setState(() {
      _speechRate = nextRate;
    });
  }

  Future<void> _selectDialect(FarmerDialect dialect) async {
    await _voice.stopSpeaking();
    setState(() {
      _dialect = dialect;
    });
    final welcome = VoiceChatMessage(
      id: 'welcome-${DateTime.now().millisecondsSinceEpoch}',
      role: 'assistant',
      text: dialect.welcomeMessage,
      speechText: dialect.welcomeMessage,
      intent: 'LANGUAGE_SELECTED',
      dataSource: _mode == DataMode.demo ? 'demo' : 'system',
      createdAt: DateTime.now(),
    );
    setState(() {
      _messages.add(welcome);
    });
    _scrollToBottom();
    unawaited(_speakMessage(welcome));
  }

  void _switchMode(DataMode nextMode) {
    if (_mode == nextMode) return;
    setState(() {
      _mode = nextMode;
    });
    final keyMissing = _health == null || !_health!.geminiConfigured;
    if (nextMode == DataMode.live && keyMissing) {
      final text = _isEn
          ? 'key not set — GEMINI_API_KEY is not configured in .env. Switch to Demo Mode to test the full flow.'
          : 'key not set — Live AI के लिए .env में GEMINI_API_KEY सेट नहीं है। आप Demo Mode से पूरा प्रवाह चला सकते हैं।';
      final keyWarning = VoiceChatMessage(
        id: 'key-warn-${DateTime.now().millisecondsSinceEpoch}',
        role: 'assistant',
        text: text,
        speechText:
            'GEMINI API key not set. Set the key in dot env for Live AI, or run Demo Mode.',
        intent: 'CONFIG_MISSING',
        dataSource: 'key_not_set',
        createdAt: DateTime.now(),
      );
      setState(() {
        _messages.add(keyWarning);
      });
      _scrollToBottom();
    }
  }

  Future<void> _toggleMic() async {
    if (_isListening) {
      await _voice.stopListening();
      if (!mounted) return;
      final captured = _liveTranscript.trim();
      setState(() {
        _isListening = false;
      });
      if (!_submittedCurrentVoiceTurn) {
        if (captured.isNotEmpty) {
          _submittedCurrentVoiceTurn = true;
          await _processSpokenInput(captured, confidence: 0.9, fromVoice: true);
        } else {
          await _handleUnclearSpeech();
        }
      }
      return;
    }

    setState(() {
      _liveTranscript = '';
      _connectionWarning = false;
      _submittedCurrentVoiceTurn = false;
    });

    await _voice.startListening(
      localeId: _dialect.sttLocale,
      onListeningChanged: (listening) {
        if (!mounted) return;
        final wasListening = _isListening;
        setState(() => _isListening = listening);
        if (wasListening &&
            !listening &&
            !_submittedCurrentVoiceTurn &&
            _liveTranscript.trim().isNotEmpty) {
          _submittedCurrentVoiceTurn = true;
          final captured = _liveTranscript.trim();
          unawaited(
            _processSpokenInput(captured, confidence: 0.85, fromVoice: true),
          );
        }
      },
      onResult: (words, isFinal, confidence) {
        if (!mounted) return;
        setState(() {
          _liveTranscript = words;
        });
        if (isFinal && !_submittedCurrentVoiceTurn) {
          _submittedCurrentVoiceTurn = true;
          _processSpokenInput(words, confidence: confidence, fromVoice: true);
        }
      },
      onError: (err) {
        if (!mounted) return;
        setState(() {
          _isListening = false;
        });
        if (err == 'mic_unavailable') {
          setState(() => _showTextFallback = true);
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Browser microphone unavailable — use the quick voice chips or type box below.',
              ),
              backgroundColor: AppColors.warning,
            ),
          );
        } else {
          _handleUnclearSpeech();
        }
      },
    );
  }

  Future<void> _handleUnclearSpeech() async {
    final msg = VoiceChatMessage(
      id: 'unclear-${DateTime.now().millisecondsSinceEpoch}',
      role: 'assistant',
      text: _dialect.unclearMessage,
      speechText: _dialect.unclearMessage,
      intent: 'UNCLEAR_SPEECH',
      dataSource: 'voice_guard',
      createdAt: DateTime.now(),
    );
    setState(() {
      _messages.add(msg);
      _liveTranscript = '';
    });
    _scrollToBottom();
    await _speakMessage(msg);
  }

  Future<void> _processSpokenInput(
    String rawWords, {
    double confidence = 1.0,
    bool fromVoice = true,
  }) async {
    final text = rawWords.trim();
    if (text.length < 2 || (confidence > 0 && confidence < 0.35)) {
      await _handleUnclearSpeech();
      return;
    }

    if (fromVoice && confidence >= 0.35 && confidence < 0.55) {
      final confirmText = _isEn
          ? 'I heard: "$text" — Did you mean this?'
          : 'मुझे इतना सुनाई दिया: "$text" — क्या आप यही पूछना चाहते हैं?';
      final prompt = VoiceChatMessage(
        id: 'confirm-${DateTime.now().millisecondsSinceEpoch}',
        role: 'assistant',
        text: confirmText,
        speechText: confirmText,
        intent: 'CONFIRM_PARTIAL',
        dataSource: 'voice_guard',
        isPartialConfirmation: true,
        pendingConfirmQuery: text,
        createdAt: DateTime.now(),
      );
      setState(() {
        _messages.add(prompt);
        _liveTranscript = '';
      });
      _scrollToBottom();
      await _speakMessage(prompt);
      return;
    }

    await _sendQuery(text, fromVoice: fromVoice);
  }

  Future<void> _sendQuery(String query, {bool fromVoice = false}) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty || _isLoading) return;

    final userMsg = VoiceChatMessage(
      id: 'u-${DateTime.now().millisecondsSinceEpoch}',
      role: 'user',
      text: trimmed,
      speechText: trimmed,
      fromVoice: fromVoice,
      createdAt: DateTime.now(),
    );

    final historyPayload = _messages
        .where((m) =>
            m.intent != 'WELCOME' &&
            m.intent != 'LANGUAGE_SELECTED' &&
            m.intent != 'CONFIRM_PARTIAL' &&
            m.intent != 'CONFIG_MISSING')
        .toList()
        .reversed
        .take(6)
        .toList()
        .reversed
        .map((m) => {'role': m.role, 'text': m.text})
        .toList();

    setState(() {
      _messages.add(userMsg);
      _isLoading = true;
      _liveTranscript = '';
      _connectionWarning = false;
      _lastFailedQuery = null;
    });
    _scrollToBottom();

    if (_mode == DataMode.live &&
        _health != null &&
        !_health!.reachable &&
        !_health!.geminiConfigured) {
      final keyMsg = VoiceChatMessage(
        id: 'key-${DateTime.now().millisecondsSinceEpoch}',
        role: 'assistant',
        text: 'key not set',
        speechText: 'GEMINI API key not set. Run Demo Mode to test.',
        intent: 'CONFIG_MISSING',
        dataSource: 'key_not_set',
        createdAt: DateTime.now(),
      );
      setState(() {
        _messages.add(keyMsg);
        _isLoading = false;
      });
      _scrollToBottom();
      return;
    }

    try {
      final res = await _api.sendVoiceTurn(
        message: trimmed,
        language: _dialect.code,
        district: _district,
        mode: _mode.name,
        history: historyPayload,
      );

      if (!mounted) return;
      final replyMsg = VoiceChatMessage(
        id: 'a-${DateTime.now().millisecondsSinceEpoch}',
        role: 'assistant',
        text: res.answer,
        speechText: res.speechText,
        intent: res.intent,
        dataSource: res.dataSource,
        needsPhoto: res.needsPhoto,
        createdAt: DateTime.now(),
      );

      setState(() {
        _messages.add(replyMsg);
        _isLoading = false;
      });
      _scrollToBottom();
      await _speakMessage(replyMsg);
    } catch (_) {
      if (!mounted) return;
      final keyMissing = _mode == DataMode.live &&
          (_health == null || !_health!.geminiConfigured);
      final errText = keyMissing
          ? 'key not set'
          : (_isEn
              ? 'Weak internet connection. Please check your network and try again.'
              : 'इंटरनेट कनेक्शन कमजोर है। कृपया नेटवर्क जांचकर दोबारा कोशिश करें।');
      final errMsg = VoiceChatMessage(
        id: 'err-${DateTime.now().millisecondsSinceEpoch}',
        role: 'assistant',
        text: errText,
        speechText: errText,
        intent: keyMissing ? 'CONFIG_MISSING' : 'CONNECTION_WARNING',
        dataSource: keyMissing ? 'key_not_set' : 'error',
        createdAt: DateTime.now(),
      );
      setState(() {
        _isLoading = false;
        _connectionWarning = !keyMissing;
        _lastFailedQuery = trimmed;
        _messages.add(errMsg);
      });
      _scrollToBottom();
      await _speakMessage(errMsg);
    }
  }

  Future<void> _pickAndSendLeafPhoto() async {
    if (_isLoading) return;
    try {
      final XFile? file = await _imagePicker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 1024,
        imageQuality: 80,
      );
      if (file == null) return;

      final bytes = await file.readAsBytes();
      final mime = file.name.toLowerCase().endsWith('.png')
          ? 'image/png'
          : 'image/jpeg';

      final userPhotoMsg = VoiceChatMessage(
        id: 'u-img-${DateTime.now().millisecondsSinceEpoch}',
        role: 'user',
        text: _isEn
            ? 'Affected crop / leaf photo uploaded.'
            : 'प्रभावित फसल / पत्तों की फोटो भेजी गई है।',
        speechText: _isEn ? 'Photo uploaded.' : 'फोटो भेजी गई है।',
        imageBytes: bytes,
        createdAt: DateTime.now(),
      );

      setState(() {
        _messages.add(userPhotoMsg);
        _isLoading = true;
        _connectionWarning = false;
      });
      _scrollToBottom();

      final res = await _api.uploadCropPhoto(
        bytes: bytes,
        mimeType: mime,
        language: _dialect.code,
        cropHint: 'Tomato / Bihar Crop',
        mode: _mode.name,
      );

      if (!mounted) return;
      final diagMsg = VoiceChatMessage(
        id: 'a-img-${DateTime.now().millisecondsSinceEpoch}',
        role: 'assistant',
        text: res.answer,
        speechText: res.speechText,
        intent: res.intent,
        dataSource: res.dataSource,
        createdAt: DateTime.now(),
      );
      setState(() {
        _messages.add(diagMsg);
        _isLoading = false;
      });
      _scrollToBottom();
      await _speakMessage(diagMsg);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _connectionWarning = true;
      });
    }
  }

  void _switchToDemoAndRetry() {
    setState(() {
      _mode = DataMode.demo;
    });
    final lastUser = _messages.lastWhere(
      (m) => m.role == 'user',
      orElse: () => VoiceChatMessage(
        id: 'seed',
        role: 'user',
        text: _isEn
            ? 'My tomato leaves are turning yellow, what should I do?'
            : 'मेरे टमाटर के पत्ते पीले हो रहे हैं, क्या करूं?',
        speechText: '',
        createdAt: DateTime.now(),
      ),
    );
    _sendQuery(lastUser.text, fromVoice: lastUser.fromVoice);
  }

  Future<void> _openMainAppDemoFeatures() async {
    final features = await _api.fetchDemoFeatures(
      district: _district,
      language: _dialect.code,
    );
    if (!mounted) return;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.background,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return DraggableScrollableSheet(
          initialChildSize: 0.72,
          maxChildSize: 0.9,
          minChildSize: 0.45,
          expand: false,
          builder: (_, scrollCtrl) {
            return Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 44,
                      height: 4,
                      decoration: BoxDecoration(
                        color: AppColors.border,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      const Icon(
                        Icons.grid_view_rounded,
                        color: AppColors.primary,
                      ),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Text(
                          'Kisaan Saathi Main App Features (Demo)',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.of(ctx).pop(),
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ],
                  ),
                  Text(
                    _isEn
                        ? 'Core services from the main app — listen or ask by voice:'
                        : 'मुख्य ऐप की प्रमुख सेवाएं — सुनने या बोलकर पूछने के लिए किसी भी कार्ड को चुनें:',
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Expanded(
                    child: ListView.separated(
                      controller: scrollCtrl,
                      itemCount: features.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 10),
                      itemBuilder: (_, index) {
                        final f = features[index];
                        return Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: AppColors.surface,
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(color: AppColors.border),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      f.title,
                                      style: const TextStyle(
                                        fontSize: 14.5,
                                        fontWeight: FontWeight.w800,
                                        color: AppColors.textPrimary,
                                      ),
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppColors.infoBg,
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Text(
                                      f.badge,
                                      style: const TextStyle(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.info,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Text(
                                f.summary,
                                style: const TextStyle(
                                  fontSize: 13.5,
                                  height: 1.4,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  OutlinedButton.icon(
                                    onPressed: () {
                                      _voice.speak(
                                        messageId: 'demo-card-${f.id}',
                                        text: f.summary,
                                        locale: _dialect.ttsLocale,
                                        onSpeakingChanged: (_) {},
                                      );
                                    },
                                    icon: const Icon(
                                      Icons.volume_up_rounded,
                                      size: 16,
                                    ),
                                    label: Text(_isEn ? 'Listen' : 'सुनें'),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: ElevatedButton.icon(
                                      onPressed: () {
                                        Navigator.of(ctx).pop();
                                        if (f.id == 'crop_doctor') {
                                          _pickAndSendLeafPhoto();
                                        } else {
                                          setState(() => _mode = DataMode.demo);
                                          _sendQuery(
                                            f.voiceQuery,
                                            fromVoice: true,
                                          );
                                        }
                                      },
                                      icon: Icon(
                                        f.id == 'crop_doctor'
                                            ? Icons.camera_alt_rounded
                                            : Icons.mic_rounded,
                                        size: 16,
                                      ),
                                      label: Text(
                                        f.id == 'crop_doctor'
                                            ? (_isEn
                                                ? 'Check Photo'
                                                : 'फोटो जांचें')
                                            : (_isEn
                                                ? 'Ask by Voice'
                                                : 'वॉइस से पूछें'),
                                      ),
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: AppColors.primary,
                                        foregroundColor: Colors.white,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final geminiReady = _health?.geminiConfigured == true;
    final keyNotSet = _health != null && !geminiReady;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: Column(
              children: [
                _buildHeader(geminiReady: geminiReady, keyNotSet: keyNotSet),
                _buildDialectBar(),
                if (_connectionWarning) _buildConnectionBanner(),
                _buildQuickServicesBar(),
                Expanded(
                  child: ListView.builder(
                    controller: _scrollController,
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                    itemCount: _messages.length + (_isLoading ? 1 : 0),
                    itemBuilder: (context, index) {
                      if (_isLoading && index == _messages.length) {
                        return _buildThinkingBubble();
                      }
                      final msg = _messages[index];
                      return MessageAudioCard(
                        message: msg,
                        isSpeaking: _speakingId == msg.id,
                        speechRate: _speechRate,
                        isEnglish: _isEn,
                        onToggleSpeak: () => _speakMessage(msg),
                        onToggleSpeed: _toggleSpeechRate,
                        onUploadPhoto: _pickAndSendLeafPhoto,
                        onSwitchToDemo: _switchToDemoAndRetry,
                        onConfirmPartial: msg.pendingConfirmQuery != null
                            ? () => _sendQuery(
                                  msg.pendingConfirmQuery!,
                                  fromVoice: true,
                                )
                            : null,
                        onRetryVoice: _toggleMic,
                      );
                    },
                  ),
                ),
                if (_isListening || _liveTranscript.isNotEmpty)
                  _buildListeningBanner(),
                if (_isLoading)
                  const LinearProgressIndicator(
                    minHeight: 3,
                    color: AppColors.primary,
                    backgroundColor: AppColors.primaryTint,
                  ),
                _buildVoiceDock(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader({required bool geminiReady, required bool keyNotSet}) {
    final String badgeText;
    final Color badgeColor;
    final Color badgeBg;

    if (_mode == DataMode.demo) {
      badgeText = keyNotSet ? 'Demo (key not set)' : 'Demo Mode';
      badgeColor = AppColors.info;
      badgeBg = AppColors.infoBg;
    } else if (_health == null) {
      badgeText = 'Checking...';
      badgeColor = AppColors.textSecondary;
      badgeBg = AppColors.surface;
    } else if (!geminiReady) {
      badgeText = 'Gemini: key not set';
      badgeColor = AppColors.warning;
      badgeBg = AppColors.warningBg;
    } else {
      badgeText = 'Gemini Ready';
      badgeColor = AppColors.success;
      badgeBg = AppColors.successBg;
    }

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      decoration: const BoxDecoration(
        color: AppColors.primaryDark,
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(22)),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(
                  Icons.agriculture_rounded,
                  color: AppColors.primary,
                  size: 26,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'KISAAN SAATHI',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.6,
                      ),
                    ),
                    Text(
                      _isEn
                          ? 'Speak to Ask • Voice Farming Assistant'
                          : 'बोलकर पूछें • Bihar Voice Assistant',
                      style: const TextStyle(
                        color: AppColors.primaryAccent,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Main App Features (Demo)',
                onPressed: _openMainAppDemoFeatures,
                style: IconButton.styleFrom(
                  backgroundColor: Colors.white.withValues(alpha: 0.14),
                ),
                icon: const Icon(
                  Icons.grid_view_rounded,
                  color: Colors.white,
                  size: 20,
                ),
              ),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    value: _district,
                    dropdownColor: AppColors.primaryDark,
                    iconEnabledColor: Colors.white,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                    items: _biharDistricts
                        .map((d) => DropdownMenuItem(value: d, child: Text(d)))
                        .toList(),
                    onChanged: (val) {
                      if (val != null) setState(() => _district = val);
                    },
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    children: [
                      _ModeTab(
                        label: 'Live AI',
                        selected: _mode == DataMode.live,
                        onTap: () => _switchMode(DataMode.live),
                      ),
                      _ModeTab(
                        label: 'Demo Mode',
                        selected: _mode == DataMode.demo,
                        onTap: () => _switchMode(DataMode.demo),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                key: const Key('header_status_badge'),
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: badgeBg,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Text(
                  badgeText,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: badgeColor,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildDialectBar() {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
      child: Row(
        children: FarmerDialect.values.map((d) {
          final selected = _dialect == d;
          return Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2.5),
              child: InkWell(
                onTap: () => _selectDialect(d),
                borderRadius: BorderRadius.circular(14),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  padding:
                      const EdgeInsets.symmetric(vertical: 7, horizontal: 3),
                  decoration: BoxDecoration(
                    color: selected ? AppColors.primary : AppColors.surface,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: selected ? AppColors.primary : AppColors.border,
                    ),
                  ),
                  child: Column(
                    children: [
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          d.nativeLabel,
                          maxLines: 1,
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800,
                            color: selected
                                ? Colors.white
                                : AppColors.textPrimary,
                          ),
                        ),
                      ),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          d.englishLabel,
                          maxLines: 1,
                          style: TextStyle(
                            fontSize: 10,
                            color: selected
                                ? Colors.white70
                                : AppColors.textSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildConnectionBanner() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.warningBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.warning.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          const Icon(Icons.wifi_off_rounded, color: AppColors.warning),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              _isEn
                  ? 'Weak internet connection / server unreachable.'
                  : 'इंटरनेट कनेक्शन कमजोर है / सर्वर उपलब्ध नहीं है।',
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimary,
              ),
            ),
          ),
          TextButton(
            onPressed: () {
              if (_lastFailedQuery != null) {
                _sendQuery(_lastFailedQuery!);
              } else {
                _bootstrap();
              }
            },
            child: Text(_isEn ? 'Retry' : 'पुनः प्रयास'),
          ),
        ],
      ),
    );
  }

  Widget _buildQuickServicesBar() {
    final samples = _isEn
        ? [
            (
              Icons.coronavirus_outlined,
              'Yellow Tomato Leaves',
              'My tomato leaves are turning yellow, what should I do?'
            ),
            (
              Icons.wb_sunny_outlined,
              'Weather',
              'Will it rain in $_district today?'
            ),
            (
              Icons.storefront_outlined,
              'Mandi Price',
              'What is the tomato price in $_district mandi?'
            ),
            (
              Icons.water_drop_outlined,
              'Irrigation',
              'When and how should I irrigate my crop?'
            ),
            (
              Icons.account_balance_outlined,
              'Govt Schemes',
              'Tell me about PM-KISAN and farming schemes'
            ),
            (
              Icons.translate_rounded,
              'Hinglish',
              'Mere crop mein disease lag gaya hai'
            ),
          ]
        : [
            (
              Icons.coronavirus_outlined,
              'टमाटर के पत्ते पीले',
              'मेरे टमाटर के पत्ते पीले हो रहे हैं, क्या करूं?'
            ),
            (
              Icons.wb_sunny_outlined,
              'मौसम',
              '$_district में आज बारिश होगी क्या?'
            ),
            (
              Icons.storefront_outlined,
              'मंडी भाव',
              '$_district मंडी में टमाटर का भाव क्या है?'
            ),
            (
              Icons.water_drop_outlined,
              'सिंचाई',
              'फसल में सिंचाई कब और कैसे करें?'
            ),
            (
              Icons.account_balance_outlined,
              'योजनाएं',
              'पीएम-किसान और सरकारी योजना की जानकारी दें'
            ),
            (
              Icons.translate_rounded,
              'Hinglish',
              'Mere crop mein disease lag gaya hai'
            ),
          ];

    return SizedBox(
      height: 44,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        itemCount: samples.length + 1,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          if (index == 0) {
            return ActionChip(
              avatar: const Icon(
                Icons.grid_view_rounded,
                size: 17,
                color: Colors.white,
              ),
              label: Text(
                _isEn ? 'App Services (Demo)' : 'ऐप सेवाएं (Demo)',
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
              backgroundColor: AppColors.primaryDark,
              side: BorderSide.none,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
              ),
              onPressed: _openMainAppDemoFeatures,
            );
          }
          final item = samples[index - 1];
          return ActionChip(
            avatar: Icon(item.$1, size: 17, color: AppColors.primary),
            label: Text(
              item.$2,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
            backgroundColor: AppColors.surface,
            side: const BorderSide(color: AppColors.border),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
            ),
            onPressed: _isLoading
                ? null
                : () => _sendQuery(item.$3, fromVoice: true),
          );
        },
      ),
    );
  }

  Widget _buildThinkingBubble() {
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        key: const Key('thinking_indicator_bubble'),
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: AppColors.primary.withValues(alpha: 0.35),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2.5,
                color: AppColors.primary,
              ),
            ),
            const SizedBox(width: 10),
            Text(
              _isEn ? 'Thinking...' : 'सोच रहा हूँ... / Thinking...',
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: AppColors.primaryDark,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildListeningBanner() {
    return Container(
      key: const Key('listening_banner'),
      margin: const EdgeInsets.fromLTRB(16, 4, 16, 6),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.errorBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.error.withValues(alpha: 0.45)),
      ),
      child: Row(
        children: [
          const Icon(Icons.graphic_eq_rounded, color: AppColors.error),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              _liveTranscript.isNotEmpty
                  ? (_isEn
                      ? 'Listening: "$_liveTranscript"'
                      : 'सुन रहा हूँ: "$_liveTranscript"')
                  : (_isEn
                      ? 'Listening... please speak clearly'
                      : 'सुन रहा हूँ... / Listening... कृपया अपनी बात बोलें'),
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: AppColors.error,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildVoiceDock() {
    final micStatusLabel = _isListening
        ? (_isEn ? 'Listening...' : 'सुन रहा हूँ... / Listening...')
        : (_isLoading
            ? (_isEn ? 'Thinking...' : 'सोच रहा हूँ... / Thinking...')
            : (_isEn ? 'Tap to Speak' : 'बोलने के लिए दबाएं'));
    final micStatusColor = _isListening
        ? AppColors.error
        : (_isLoading ? AppColors.warning : AppColors.primaryDark);

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_showTextFallback) ...[
            Row(
              children: [
                Expanded(
                  child: TextField(
                    key: const Key('fallback_text_input'),
                    controller: _textController,
                    textInputAction: TextInputAction.send,
                    onSubmitted: (val) {
                      _textController.clear();
                      _sendQuery(val);
                    },
                    decoration: InputDecoration(
                      hintText: _isEn
                          ? 'Unable to speak? Type your question here...'
                          : 'बोल नहीं पा रहे हैं? यहाँ लिखें...',
                      isDense: true,
                      filled: true,
                      fillColor: AppColors.background,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(22),
                        borderSide: const BorderSide(color: AppColors.border),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  onPressed: _isLoading
                      ? null
                      : () {
                          final val = _textController.text;
                          _textController.clear();
                          _sendQuery(val);
                        },
                  style: IconButton.styleFrom(
                    backgroundColor: AppColors.primary,
                  ),
                  icon: const Icon(Icons.send_rounded, color: Colors.white),
                ),
              ],
            ),
            const SizedBox(height: 8),
          ],
          Row(
            children: [
              Expanded(
                flex: 1,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton.filledTonal(
                      onPressed: _isLoading ? null : _pickAndSendLeafPhoto,
                      style: IconButton.styleFrom(
                        backgroundColor: AppColors.primaryTint,
                        fixedSize: const Size(54, 54),
                      ),
                      icon: const Icon(
                        Icons.camera_alt_rounded,
                        color: AppColors.primaryDark,
                        size: 26,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _isEn ? 'Photo Check' : 'फोटो जांच',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                flex: 2,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    PulsingMicButton(
                      isListening: _isListening,
                      isBusy: _isLoading,
                      onTap: _toggleMic,
                    ),
                    Text(
                      micStatusLabel,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                        color: micStatusColor,
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                flex: 1,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton.filledTonal(
                      onPressed: () {
                        setState(() => _showTextFallback = !_showTextFallback);
                      },
                      style: IconButton.styleFrom(
                        backgroundColor: _showTextFallback
                            ? AppColors.primary
                            : AppColors.background,
                        fixedSize: const Size(54, 54),
                        side: const BorderSide(color: AppColors.border),
                      ),
                      icon: Icon(
                        Icons.keyboard_rounded,
                        color: _showTextFallback
                            ? Colors.white
                            : AppColors.textSecondary,
                        size: 24,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _isEn ? 'Type' : 'लिखें',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ModeTab extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _ModeTab({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 6),
          decoration: BoxDecoration(
            color: selected ? Colors.white : Colors.transparent,
            borderRadius: BorderRadius.circular(17),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: selected ? AppColors.primaryDark : Colors.white70,
            ),
          ),
        ),
      ),
    );
  }
}
