import 'dart:typed_data';

enum FarmerDialect {
  hindi(
    code: 'hi',
    nativeLabel: 'हिंदी',
    englishLabel: 'Hindi',
    sttLocale: 'hi_IN',
    ttsLocale: 'hi-IN',
    welcomeMessage:
        'नमस्ते! किसान साथी में आपका स्वागत है। आप अपनी खेती से जुड़ा कोई भी सवाल मुझसे बोलकर पूछ सकते हैं।',
    unclearMessage:
        'माफ कीजिए, आपकी बात समझ नहीं आई। कृपया दोबारा बोलिए।',
  ),
  bhojpuri(
    code: 'bho',
    nativeLabel: 'भोजपुरी',
    englishLabel: 'Bhojpuri',
    sttLocale: 'hi_IN',
    ttsLocale: 'hi-IN',
    welcomeMessage:
        'नमस्ते! किसान साथी में राउर स्वागत बा। रउआ अपना खेती से जुड़ल कवनो सवाल हमसे बोलके पूछ सकेनी।',
    unclearMessage:
        'माफ करीं, राउर बात ठीक से समझ ना आइल। कृपया फेर से बोलीं।',
  ),
  magahi(
    code: 'mag',
    nativeLabel: 'मगही',
    englishLabel: 'Magahi',
    sttLocale: 'hi_IN',
    ttsLocale: 'hi-IN',
    welcomeMessage:
        'नमस्ते! किसान साथी में तोहर स्वागत हे। तूँ अपन खेती से जुड़ल कोई भी सवाल बोलके पूछ सके ही।',
    unclearMessage:
        'माफ करहू, तोहर बात समझ न आइल। कृपया दोबारा बोलहू।',
  ),
  maithili(
    code: 'mai',
    nativeLabel: 'मैथिली',
    englishLabel: 'Maithili',
    sttLocale: 'hi_IN',
    ttsLocale: 'hi-IN',
    welcomeMessage:
        'नमस्ते! किसान साथी मे अहाँक स्वागत अछि। अहाँ अपन खेती सँ जुड़ल कोनो प्रश्न हमरा सँ बाजिकय पूछि सकैत छी।',
    unclearMessage:
        'क्षमा करू, अहाँक बात बुझबा मे नहि आयल। कृपया फेर सँ बाजू।',
  ),
  english(
    code: 'en',
    nativeLabel: 'English',
    englishLabel: 'EN',
    sttLocale: 'en_IN',
    ttsLocale: 'en-IN',
    welcomeMessage:
        'Namaste! Welcome to Kisan Saathi. You can ask me any farming question by speaking.',
    unclearMessage:
        'Sorry, I could not understand you clearly. Please speak again.',
  );

  final String code;
  final String nativeLabel;
  final String englishLabel;
  final String sttLocale;
  final String ttsLocale;
  final String welcomeMessage;
  final String unclearMessage;

  bool get isEnglish => this == FarmerDialect.english;

  const FarmerDialect({
    required this.code,
    required this.nativeLabel,
    required this.englishLabel,
    required this.sttLocale,
    required this.ttsLocale,
    required this.welcomeMessage,
    required this.unclearMessage,
  });
}

enum DataMode { live, demo }

class VoiceChatMessage {
  final String id;
  final String role; // 'user' | 'assistant'
  final String text;
  final String speechText;
  final String? intent;
  final String dataSource; // 'live_gemini' | 'demo' | 'key_not_set' | 'system'
  final bool needsPhoto;
  final bool fromVoice;
  final bool isPartialConfirmation;
  final String? pendingConfirmQuery;
  final Uint8List? imageBytes;
  final DateTime createdAt;

  const VoiceChatMessage({
    required this.id,
    required this.role,
    required this.text,
    required this.speechText,
    this.intent,
    this.dataSource = 'system',
    this.needsPhoto = false,
    this.fromVoice = false,
    this.isPartialConfirmation = false,
    this.pendingConfirmQuery,
    this.imageBytes,
    required this.createdAt,
  });
}
