import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

class BackendHealth {
  final bool reachable;
  final bool geminiConfigured;
  final String geminiStatus;
  final String model;

  const BackendHealth({
    required this.reachable,
    required this.geminiConfigured,
    required this.geminiStatus,
    required this.model,
  });
}

class DemoFeatureItem {
  final String id;
  final String title;
  final String badge;
  final String summary;
  final String voiceQuery;

  const DemoFeatureItem({
    required this.id,
    required this.title,
    required this.badge,
    required this.summary,
    required this.voiceQuery,
  });

  factory DemoFeatureItem.fromJson(Map<String, dynamic> json) {
    return DemoFeatureItem(
      id: json['id'] as String? ?? '',
      title: json['title'] as String? ?? '',
      badge: json['badge'] as String? ?? 'Demo',
      summary: json['summary'] as String? ?? '',
      voiceQuery: json['voice_query'] as String? ?? '',
    );
  }
}

class AssistantTurnResult {
  final String status;
  final String intent;
  final String answer;
  final String speechText;
  final bool needsPhoto;
  final String dataSource;
  final bool isVerifiedLive;

  const AssistantTurnResult({
    required this.status,
    required this.intent,
    required this.answer,
    required this.speechText,
    required this.needsPhoto,
    required this.dataSource,
    required this.isVerifiedLive,
  });

  factory AssistantTurnResult.fromJson(Map<String, dynamic> json) {
    final answer = (json['answer'] as String? ?? '').trim();
    final speech = (json['speech_text'] as String? ?? answer).trim();
    return AssistantTurnResult(
      status: json['status'] as String? ?? 'ok',
      intent: json['intent'] as String? ?? 'GENERAL_FARMING',
      answer: answer,
      speechText: speech,
      needsPhoto: json['needs_photo'] == true,
      dataSource: json['data_source'] as String? ?? 'unknown',
      isVerifiedLive: json['is_verified_live'] == true,
    );
  }
}

/// HTTP client talking to the local Dart backend (`/api/*`).
class AssistantApi {
  static const String _envApiBase = String.fromEnvironment('API_BASE_URL');

  String get _baseUrl {
    if (_envApiBase.isNotEmpty) return _envApiBase;
    if (kIsWeb) return ''; // Same-origin relative path in Docker / Flutter Web
    if (defaultTargetPlatform == TargetPlatform.android) {
      return 'http://10.0.2.2:8080';
    }
    return 'http://localhost:8080';
  }

  Uri _endpoint(String path) => Uri.parse('$_baseUrl$path');

  Future<BackendHealth> checkHealth() async {
    try {
      final res = await http
          .get(_endpoint('/api/health'))
          .timeout(const Duration(seconds: 4));
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        return BackendHealth(
          reachable: true,
          geminiConfigured: data['gemini_configured'] == true,
          geminiStatus: data['gemini_status'] as String? ?? 'key not set',
          model: data['model'] as String? ?? 'gemini-3.1-flash-lite',
        );
      }
    } catch (_) {}
    return const BackendHealth(
      reachable: false,
      geminiConfigured: false,
      geminiStatus: 'key not set',
      model: 'gemini-3.1-flash-lite',
    );
  }

  Future<List<DemoFeatureItem>> fetchDemoFeatures({
    required String district,
    required String language,
  }) async {
    try {
      final uri = _endpoint(
        '/api/demo-features?district=${Uri.encodeComponent(district)}&language=${Uri.encodeComponent(language)}',
      );
      final res = await http.get(uri).timeout(const Duration(seconds: 6));
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        final raw = data['features'] as List<dynamic>? ?? const [];
        return raw
            .whereType<Map>()
            .map((e) => DemoFeatureItem.fromJson(e.cast<String, dynamic>()))
            .toList();
      }
    } catch (_) {}
    return [
      DemoFeatureItem(
        id: 'farm_brain',
        title: 'AI Farm Brain (आज की प्राथमिकता)',
        badge: 'Demo Priority',
        summary: '$district क्षेत्र: टमाटर की फसल में सुबह हल्की सिंचाई और पत्तों की जांच करें।',
        voiceQuery: 'मेरे खेत में आज क्या काम करना चाहिए?',
      ),
      DemoFeatureItem(
        id: 'mandi',
        title: 'Mandi Prices ($district APMC)',
        badge: 'Demo Rates',
        summary: 'टमाटर ₹1,300–₹1,550/क्विंटल • आलू ₹1,100–₹1,250/क्विंटल • गेहूं ₹2,425/क्विंटल।',
        voiceQuery: '$district मंडी में टमाटर का भाव क्या है?',
      ),
      const DemoFeatureItem(
        id: 'schemes',
        title: 'Govt Schemes (PM-KISAN & BRFSY)',
        badge: 'Demo Eligibility',
        summary: 'पीएम-किसान (₹6,000/वर्ष), बिहार राज्य फसल सहायता योजना और डीजल अनुदान।',
        voiceQuery: 'पीएम-किसान और सरकारी योजना की जानकारी दें',
      ),
    ];
  }

  Future<AssistantTurnResult> sendVoiceTurn({
    required String message,
    required String language,
    required String district,
    required String mode,
    required List<Map<String, String>> history,
  }) async {
    final res = await http
        .post(
          _endpoint('/api/voice-turn'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'message': message,
            'language': language,
            'district': district,
            'mode': mode,
            'history': history,
          }),
        )
        .timeout(const Duration(seconds: 25));

    final data = jsonDecode(res.body) as Map<String, dynamic>;
    return AssistantTurnResult.fromJson(data);
  }

  Future<AssistantTurnResult> uploadCropPhoto({
    required Uint8List bytes,
    required String mimeType,
    required String language,
    required String cropHint,
    required String mode,
  }) async {
    final res = await http
        .post(
          _endpoint('/api/crop-photo'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'image_base64': base64Encode(bytes),
            'mime_type': mimeType,
            'language': language,
            'crop_hint': cropHint,
            'mode': mode,
          }),
        )
        .timeout(const Duration(seconds: 30));

    final data = jsonDecode(res.body) as Map<String, dynamic>;
    return AssistantTurnResult.fromJson(data);
  }
}
