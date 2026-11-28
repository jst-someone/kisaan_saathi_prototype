import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// Lightweight zero-config Dart backend + static Flutter Web host for Kisan Saathi.
///
/// Environment variables:
/// - PORT (default: 8080)
/// - GEMINI_API_KEY (optional; missing key degrades gracefully with "key not set")
/// - GEMINI_MODEL (default: gemini-2.5-flash)
Future<void> main() async {
  final port = int.tryParse(Platform.environment['PORT'] ?? '') ?? 8080;
  final webDir = Directory('build/web');

  final server = await HttpServer.bind(InternetAddress.anyIPv4, port);
  stdout.writeln(
    '[kisaan-saathi-server] Listening on http://0.0.0.0:$port '
    '(geminiConfigured=${_isGeminiConfigured()}, webDirExists=${webDir.existsSync()})',
  );

  await for (final request in server) {
    _handleRequest(request, webDir).catchError((Object err, StackTrace st) {
      stderr.writeln('[kisaan-saathi-server] Unhandled error: $err\n$st');
      try {
        _sendJson(request.response, HttpStatus.internalServerError, {
          'status': 'error',
          'message': 'Internal server error',
        });
      } catch (_) {}
    });
  }
}

bool _isGeminiConfigured() {
  final key = (Platform.environment['GEMINI_API_KEY'] ?? '').trim();
  if (key.isEmpty) return false;
  if (key == 'your_gemini_api_key_here' ||
      key == 'your_api_key_here' ||
      key.startsWith('your_')) {
    return false;
  }
  return true;
}

String _geminiKey() => (Platform.environment['GEMINI_API_KEY'] ?? '').trim();

String _geminiModel() {
  final raw = (Platform.environment['GEMINI_MODEL'] ?? '').trim();
  return raw.isEmpty ? 'gemini-3.1-flash-lite' : raw;
}

/// Forces IPv4 DNS resolution so Docker Desktop WSL2 environments without IPv6
/// routing do not stall on AAAA records before falling back.
HttpClient _createIpv4HttpClient({
  Duration timeout = const Duration(seconds: 12),
}) {
  final client = HttpClient()..connectionTimeout = timeout;
  client.connectionFactory =
      (Uri uri, String? proxyHost, int? proxyPort) async {
    final host = proxyHost ?? uri.host;
    final port = proxyPort ??
        (uri.hasPort ? uri.port : (uri.scheme == 'https' ? 443 : 80));
    dynamic target = host;
    try {
      final addrs =
          await InternetAddress.lookup(host, type: InternetAddressType.IPv4);
      if (addrs.isNotEmpty) {
        target = addrs.first;
      }
    } catch (_) {}

    final task = await Socket.startConnect(target, port);
    if (uri.scheme == 'https' && proxyHost == null) {
      final secureFuture = task.socket.then(
        (raw) => SecureSocket.secure(raw, host: uri.host),
      );
      return ConnectionTask.fromSocket(secureFuture, task.cancel);
    }
    return task;
  };
  return client;
}

Future<void> _handleRequest(HttpRequest request, Directory webDir) async {
  final response = request.response;
  _setCorsHeaders(response);

  if (request.method == 'OPTIONS') {
    response.statusCode = HttpStatus.noContent;
    await response.close();
    return;
  }

  final path = request.uri.path;

  if (path == '/api/health' &&
      (request.method == 'GET' || request.method == 'HEAD')) {
    if (request.method == 'HEAD') {
      response.statusCode = HttpStatus.ok;
      response.headers.contentType = ContentType.json;
      await response.close();
      return;
    }
    final configured = _isGeminiConfigured();
    await _sendJson(response, HttpStatus.ok, {
      'status': 'ok',
      'service': 'kisaan-saathi-prototype',
      'gemini_configured': configured,
      'gemini_status': configured ? 'configured' : 'key not set',
      'model': _geminiModel(),
    });
    return;
  }

  if (path == '/api/voice-turn' && request.method == 'POST') {
    final body = await _readJsonBody(request);
    await _handleVoiceTurn(response, body);
    return;
  }

  if (path == '/api/crop-photo' && request.method == 'POST') {
    final body = await _readJsonBody(request);
    await _handleCropPhoto(response, body);
    return;
  }

  if (path == '/api/demo-features' && request.method == 'GET') {
    final district = (request.uri.queryParameters['district'] ?? 'Patna').trim();
    final language = (request.uri.queryParameters['language'] ?? 'hi').trim();
    await _handleDemoFeatures(response, district: district, language: language);
    return;
  }

  if (path.startsWith('/api/')) {
    await _sendJson(response, HttpStatus.notFound, {
      'status': 'not_found',
      'message': 'Unknown API endpoint: $path',
    });
    return;
  }

  await _serveStaticWeb(request, webDir);
}

Future<Map<String, dynamic>> _readJsonBody(HttpRequest request) async {
  try {
    final raw = await utf8.decoder.bind(request).join();
    if (raw.trim().isEmpty) return <String, dynamic>{};
    final decoded = jsonDecode(raw);
    if (decoded is Map<String, dynamic>) return decoded;
    return <String, dynamic>{};
  } catch (_) {
    return <String, dynamic>{};
  }
}

void _setCorsHeaders(HttpResponse response) {
  response.headers.set('Access-Control-Allow-Origin', '*');
  response.headers.set('Access-Control-Allow-Methods', 'GET, POST, OPTIONS');
  response.headers.set(
    'Access-Control-Allow-Headers',
    'Origin, Content-Type, Accept, Authorization',
  );
}

Future<void> _sendJson(
  HttpResponse response,
  int statusCode,
  Map<String, dynamic> data,
) async {
  response.statusCode = statusCode;
  response.headers.contentType = ContentType.json;
  response.write(jsonEncode(data));
  await response.close();
}

Future<void> _serveStaticWeb(HttpRequest request, Directory webDir) async {
  final response = request.response;
  if (!webDir.existsSync()) {
    response.statusCode = HttpStatus.ok;
    response.headers.contentType = ContentType.html;
    response.write('''
<!DOCTYPE html>
<html>
<head><meta charset="utf-8"><title>Kisan Saathi Prototype API</title></head>
<body style="font-family:sans-serif;padding:24px;">
  <h2>Kisan Saathi Prototype Server Running</h2>
  <p>API health: <a href="/api/health">/api/health</a></p>
  <p>Run <code>flutter build web</code> to serve the Flutter Web UI from <code>build/web</code>.</p>
</body>
</html>
''');
    await response.close();
    return;
  }

  var relPath = request.uri.path;
  if (relPath == '/' || relPath.isEmpty) {
    relPath = '/index.html';
  }
  final cleanPath = relPath.replaceAll('..', '').replaceFirst(RegExp(r'^/+'), '');
  var file = File('${webDir.path}/$cleanPath');
  if (!file.existsSync()) {
    file = File('${webDir.path}/index.html');
  }

  response.statusCode = HttpStatus.ok;
  response.headers.contentType = _contentTypeForPath(file.path);
  if (request.method != 'HEAD') {
    await response.addStream(file.openRead());
  }
  await response.close();
}

ContentType _contentTypeForPath(String path) {
  final lower = path.toLowerCase();
  if (lower.endsWith('.html')) return ContentType.html;
  if (lower.endsWith('.js') || lower.endsWith('.mjs')) {
    return ContentType('application', 'javascript', charset: 'utf-8');
  }
  if (lower.endsWith('.css')) return ContentType('text', 'css', charset: 'utf-8');
  if (lower.endsWith('.json')) return ContentType.json;
  if (lower.endsWith('.wasm')) return ContentType('application', 'wasm');
  if (lower.endsWith('.png')) return ContentType('image', 'png');
  if (lower.endsWith('.jpg') || lower.endsWith('.jpeg')) {
    return ContentType('image', 'jpeg');
  }
  if (lower.endsWith('.svg')) return ContentType('image', 'svg+xml');
  if (lower.endsWith('.ico')) return ContentType('image', 'x-icon');
  if (lower.endsWith('.ttf')) return ContentType('font', 'ttf');
  if (lower.endsWith('.otf')) return ContentType('font', 'otf');
  return ContentType.binary;
}

// -----------------------------------------------------------------------------
// Voice Turn Handler (Live Gemini + Graceful "key not set" + Bihar Demo Engine)
// -----------------------------------------------------------------------------

Future<void> _handleVoiceTurn(
  HttpResponse response,
  Map<String, dynamic> body,
) async {
  final message = (body['message'] as String? ?? '').trim();
  final language = (body['language'] as String? ?? 'hi').trim();
  final district = (body['district'] as String? ?? 'Patna').trim();
  final mode = (body['mode'] as String? ?? 'live').trim().toLowerCase();
  final rawHistory = (body['history'] as List<dynamic>?) ?? const [];

  final history = rawHistory
      .whereType<Map>()
      .map((e) => {
            'role': (e['role'] ?? 'user').toString(),
            'text': (e['text'] ?? '').toString(),
          })
      .toList();

  if (message.isEmpty || message.length < 2) {
    final unclear = _unclearSpeechReply(language);
    await _sendJson(response, HttpStatus.ok, {
      'status': 'unclear_speech',
      'intent': 'UNCLEAR_SPEECH',
      'answer': unclear,
      'speech_text': unclear,
      'follow_up_question': null,
      'needs_photo': false,
      'data_source': mode == 'demo' ? 'demo' : 'voice_guard',
      'is_verified_live': false,
    });
    return;
  }

  if (mode == 'demo') {
    final demoResult = _buildBiharDemoReply(
      message: message,
      language: language,
      district: district,
      history: history,
    );
    await _sendJson(response, HttpStatus.ok, demoResult);
    return;
  }

  // Live mode: enforce zero hardcoded secrets & graceful "key not set"
  if (!_isGeminiConfigured()) {
    await _sendJson(response, HttpStatus.ok, {
      'status': 'key_not_set',
      'intent': 'CONFIG_MISSING',
      'answer': 'key not set',
      'speech_text':
          'GEMINI_API_KEY key not set. Live AI ke liye .env mein key jodein, ya Demo Mode chalu karein.',
      'follow_up_question': null,
      'needs_photo': false,
      'data_source': 'key_not_set',
      'is_verified_live': false,
    });
    return;
  }

  // Fetch live Open-Meteo weather context for the Bihar district if weather/irrigation related
  Map<String, dynamic>? liveWeather;
  final lower = message.toLowerCase();
  if (_looksLikeWeatherOrIrrigation(lower)) {
    liveWeather = await _fetchBiharOpenMeteo(district);
  }

  try {
    final aiResult = await _callGeminiVoiceTurn(
      message: message,
      language: language,
      district: district,
      history: history,
      liveWeather: liveWeather,
    );
    await _sendJson(response, HttpStatus.ok, aiResult);
  } catch (e) {
    stderr.writeln('[kisaan-saathi-server] Gemini turn error: $e');
    await _sendJson(response, HttpStatus.ok, {
      'status': 'upstream_error',
      'intent': 'CONNECTION_WARNING',
      'answer':
          'Internet ya AI seva se sampark kamzor hai. Kripya punah prayas karein.',
      'speech_text':
          'Internet ya AI seva se sampark kamzor hai. Kripya punah prayas karein.',
      'follow_up_question': null,
      'needs_photo': false,
      'data_source': 'error',
      'is_verified_live': false,
    });
  }
}

Future<void> _handleCropPhoto(
  HttpResponse response,
  Map<String, dynamic> body,
) async {
  final imageBase64 = (body['image_base64'] as String? ?? '').trim();
  final mimeType = (body['mime_type'] as String? ?? 'image/jpeg').trim();
  final language = (body['language'] as String? ?? 'hi').trim();
  final cropHint = (body['crop_hint'] as String? ?? 'Tamatar / Crop').trim();
  final mode = (body['mode'] as String? ?? 'live').trim().toLowerCase();

  if (imageBase64.isEmpty) {
    await _sendJson(response, HttpStatus.badRequest, {
      'status': 'invalid_input',
      'answer': 'Kripya patton ki saaf photo chunein.',
      'speech_text': 'Kripya patton ki saaf photo chunein.',
      'data_source': mode,
      'is_verified_live': false,
    });
    return;
  }

  if (mode == 'demo') {
    final demoPhoto = _buildDemoPhotoDiagnosis(language, cropHint);
    await _sendJson(response, HttpStatus.ok, demoPhoto);
    return;
  }

  if (!_isGeminiConfigured()) {
    await _sendJson(response, HttpStatus.ok, {
      'status': 'key_not_set',
      'intent': 'CONFIG_MISSING',
      'answer': 'key not set',
      'speech_text':
          'GEMINI_API_KEY key not set. Leaf photo AI screening ke liye .env mein GEMINI_API_KEY set karein, ya Demo Mode chalu karein.',
      'data_source': 'key_not_set',
      'is_verified_live': false,
    });
    return;
  }

  try {
    final diagnosis = await _callGeminiVision(
      imageBase64: imageBase64,
      mimeType: mimeType,
      language: language,
      cropHint: cropHint,
    );
    await _sendJson(response, HttpStatus.ok, diagnosis);
  } catch (e) {
    stderr.writeln('[kisaan-saathi-server] Gemini vision error: $e');
    await _sendJson(response, HttpStatus.ok, {
      'status': 'upstream_error',
      'intent': 'CONNECTION_WARNING',
      'answer':
          'Photo jaanch mein samasya aayi. Kripya internet check karke dobara photo bhejein.',
      'speech_text':
          'Photo jaanch mein samasya aayi. Kripya internet check karke dobara photo bhejein.',
      'data_source': 'error',
      'is_verified_live': false,
    });
  }
}

// -----------------------------------------------------------------------------
// Google Gemini API Calls (Server-Side Only)
// -----------------------------------------------------------------------------

String _dialectDisplayName(String code) {
  switch (code) {
    case 'en':
      return 'simple, warm, spoken-friendly English tailored for Indian farmers';
    case 'bho':
      return 'Bhojpuri (भोजपुरी) in simple Devanagari or easy Hinglish';
    case 'mag':
      return 'Magahi (मगही) in simple Devanagari or easy Hinglish';
    case 'mai':
      return 'Maithili (मैथिली) in simple Devanagari or easy Hinglish';
    default:
      return 'simple rural-friendly Hindi (हिंदी)';
  }
}

Future<Map<String, dynamic>> _callGeminiVoiceTurn({
  required String message,
  required String language,
  required String district,
  required List<Map<String, String>> history,
  Map<String, dynamic>? liveWeather,
}) async {
  final dialectName = _dialectDisplayName(language);
  final systemPrompt = '''
You are "Kisan Saathi", a warm, trustworthy voice-first AI farming assistant built for small and marginal farmers in rural Bihar, India.
Target District: $district, Bihar.
Selected Language/Dialect: $dialectName.

CRITICAL RULES:
1. Understand Hindi, Bhojpuri, Magahi, Maithili, and mixed Hindi-English sentences (e.g. "Mere crop mein disease lag gaya hai", "Mere tamatar ke patte peele ho rahe hain").
2. Respond in $dialectName using short, clear, spoken-friendly sentences. Never use markdown bold (**), bullets, or technical jargon.
3. Classify intent into one of: CROP_DISEASE, WEATHER, IRRIGATION, MANDI_PRICES, GOVT_SCHEMES, GENERAL_FARMING, UNCLEAR_SPEECH.
4. If the farmer describes a crop problem without telling plant age, crop name, or key symptoms (e.g. "Mere tamatar ke patte peele ho rahe hain, kya karun?"), ask ONE short follow-up question in "follow_up_question" (for example: "Aapke tamatar ke paudhe kitne din purane hain?") and set "needs_photo": true if a leaf photo would help.
5. For weather questions, use ONLY the supplied LIVE WEATHER DATA if available; if null, state clearly that live weather could not be verified right now.
6. Never fabricate live mandi prices. If live mandi prices are not provided, state clearly that verified today's mandi rate is unavailable and suggest checking the local e-NAM / Bihar APMC counter.
7. Return STRICT JSON ONLY (no markdown fences):
{
  "intent": "CROP_DISEASE",
  "answer": "practical spoken-friendly response in selected dialect",
  "follow_up_question": "short question or null",
  "needs_photo": true
}
''';

  final contents = <Map<String, dynamic>>[];
  for (final turn in history.take(8)) {
    contents.add({
      'role': turn['role'] == 'assistant' ? 'model' : 'user',
      'parts': [
        {'text': turn['text'] ?? ''},
      ],
    });
  }

  final weatherInfo = liveWeather != null
      ? 'LIVE WEATHER ($district, Open-Meteo): ${jsonEncode(liveWeather)}'
      : 'LIVE WEATHER: Unavailable';

  contents.add({
    'role': 'user',
    'parts': [
      {
        'text': 'FARMER SPOKEN QUERY: "$message"\n$weatherInfo',
      },
    ],
  });

  final payload = {
    'system_instruction': {
      'parts': [
        {'text': systemPrompt},
      ],
    },
    'contents': contents,
    'generationConfig': {
      'temperature': 0.25,
      'maxOutputTokens': 512,
      'responseMimeType': 'application/json',
    },
  };

  final rawText = await _postGemini(payload);
  final parsed = _extractJsonObject(rawText);
  final answer = (parsed['answer'] as String? ?? rawText).trim();
  final followUp = parsed['follow_up_question'] as String?;
  final combinedSpeech =
      (followUp != null && followUp.trim().isNotEmpty && !answer.contains(followUp))
          ? '$answer $followUp'
          : answer;

  return {
    'status': 'ok',
    'intent': parsed['intent'] ?? 'GENERAL_FARMING',
    'answer': answer,
    'speech_text': combinedSpeech,
    'follow_up_question': followUp,
    'needs_photo': parsed['needs_photo'] == true,
    'data_source': liveWeather != null ? 'live_gemini_and_openmeteo' : 'live_gemini',
    'is_verified_live': true,
    'weather': ?liveWeather,
  };
}

Future<Map<String, dynamic>> _callGeminiVision({
  required String imageBase64,
  required String mimeType,
  required String language,
  required String cropHint,
}) async {
  final dialectName = _dialectDisplayName(language);
  final prompt = '''
You are Kisan Saathi's assistive crop doctor helping a smallholder farmer in rural Bihar.
Language: $dialectName.
Crop context: $cropHint.

Inspect the leaf/crop photo carefully:
1. Never claim 100% laboratory certainty; present this as preliminary assistive guidance.
2. If the photo is blurry or not a plant leaf, clearly ask for a clearer daylight photo.
3. Explain the likely cause in simple words, 2 safe practical next steps (cultural/organic first, then consulting local KVK/agri officer before chemical spray).
4. Return STRICT JSON ONLY:
{
  "intent": "CROP_PHOTO_DIAGNOSIS",
  "answer": "clear spoken-friendly explanation and practical next steps in $dialectName",
  "follow_up_question": null,
  "needs_photo": false
}
''';

  final payload = {
    'contents': [
      {
        'role': 'user',
        'parts': [
          {'text': prompt},
          {
            'inline_data': {
              'mime_type': mimeType,
              'data': imageBase64,
            },
          },
        ],
      },
    ],
    'generationConfig': {
      'temperature': 0.2,
      'maxOutputTokens': 512,
      'responseMimeType': 'application/json',
    },
  };

  final rawText = await _postGemini(payload);
  final parsed = _extractJsonObject(rawText);
  final answer = (parsed['answer'] as String? ?? rawText).trim();

  return {
    'status': 'ok',
    'intent': parsed['intent'] ?? 'CROP_PHOTO_DIAGNOSIS',
    'answer': answer,
    'speech_text': answer,
    'follow_up_question': null,
    'needs_photo': false,
    'data_source': 'live_gemini_vision',
    'is_verified_live': true,
  };
}

Future<String> _postGemini(Map<String, dynamic> payload) async {
  final key = _geminiKey();
  final preferred = _geminiModel();
  final candidatesToTry = <String>[
    preferred,
    for (final fallback in const [
      'gemini-3.1-flash-lite',
      'gemini-3-flash-preview',
      'gemini-flash-latest',
      'gemini-2.5-flash',
    ])
      if (fallback != preferred) fallback,
  ];

  HttpException? lastNotFound;
  for (final model in candidatesToTry) {
    final uri = Uri.parse(
      'https://generativelanguage.googleapis.com/v1beta/models/$model:generateContent',
    );
    final client = _createIpv4HttpClient(timeout: const Duration(seconds: 15));
    try {
      final req = await client.postUrl(uri);
      req.headers.contentType = ContentType.json;
      req.headers.set('x-goog-api-key', key);
      req.write(jsonEncode(payload));
      final res = await req.close().timeout(const Duration(seconds: 25));
      final resBody = await utf8.decoder.bind(res).join();
      if (res.statusCode == 404) {
        lastNotFound = HttpException('Gemini HTTP 404 ($model): $resBody');
        continue;
      }
      if (res.statusCode < 200 || res.statusCode >= 300) {
        throw HttpException('Gemini HTTP ${res.statusCode}: $resBody');
      }
      final json = jsonDecode(resBody) as Map<String, dynamic>;
      final candidates = json['candidates'] as List<dynamic>? ?? const [];
      if (candidates.isEmpty) {
        throw const FormatException('Gemini returned no candidates');
      }
      final content = candidates.first['content'] as Map<String, dynamic>?;
      final parts = content?['parts'] as List<dynamic>? ?? const [];
      return parts.map((p) => p['text'] ?? '').join('\n').trim();
    } finally {
      client.close(force: true);
    }
  }
  throw lastNotFound ?? const HttpException('No supported Gemini model found');
}

Map<String, dynamic> _extractJsonObject(String raw) {
  final trimmed = raw.trim();
  try {
    final decoded = jsonDecode(trimmed);
    if (decoded is Map<String, dynamic>) return decoded;
  } catch (_) {}
  final start = trimmed.indexOf('{');
  final end = trimmed.lastIndexOf('}');
  if (start != -1 && end > start) {
    try {
      final decoded = jsonDecode(trimmed.substring(start, end + 1));
      if (decoded is Map<String, dynamic>) return decoded;
    } catch (_) {}
  }
  return <String, dynamic>{'answer': trimmed};
}

// -----------------------------------------------------------------------------
// Free Live Weather Telemetry (Open-Meteo — Zero API Key Needed)
// -----------------------------------------------------------------------------

const Map<String, List<double>> _biharCoords = {
  'Patna': [25.5941, 85.1376],
  'Gaya': [24.7914, 85.0002],
  'Muzaffarpur': [26.1209, 85.3647],
  'Bhagalpur': [25.2425, 86.9842],
  'Darbhanga': [26.1542, 85.8918],
};

bool _looksLikeWeatherOrIrrigation(String lower) {
  return lower.contains('weather') ||
      lower.contains('mausam') ||
      lower.contains('मौसम') ||
      lower.contains('rain') ||
      lower.contains('barish') ||
      lower.contains('बारिश') ||
      lower.contains('irrigat') ||
      lower.contains('sinchai') ||
      lower.contains('सिंचाई') ||
      lower.contains('paani') ||
      lower.contains('पानी');
}

Future<Map<String, dynamic>?> _fetchBiharOpenMeteo(String district) async {
  final coords = _biharCoords[district] ?? _biharCoords['Patna']!;
  final uri = Uri.parse(
    'https://api.open-meteo.com/v1/forecast'
    '?latitude=${coords[0]}&longitude=${coords[1]}'
    '&current=temperature_2m,relative_humidity_2m,precipitation,wind_speed_10m'
    '&daily=temperature_2m_max,temperature_2m_min,precipitation_probability_max,precipitation_sum'
    '&forecast_days=3&timezone=Asia/Kolkata',
  );
  final client = _createIpv4HttpClient(timeout: const Duration(seconds: 6));
  try {
    final req = await client.getUrl(uri);
    final res = await req.close().timeout(const Duration(seconds: 6));
    if (res.statusCode != 200) return null;
    final body = await utf8.decoder.bind(res).join();
    final json = jsonDecode(body) as Map<String, dynamic>;
    return {
      'district': district,
      'source': 'Open-Meteo Live',
      'current': json['current'],
      'daily': json['daily'],
    };
  } catch (_) {
    return null;
  } finally {
    client.close(force: true);
  }
}

// -----------------------------------------------------------------------------
// Offline-Safe Bihar Demo Engine (Strictly Separated & Labeled Demo Data)
// -----------------------------------------------------------------------------

String _unclearSpeechReply(String lang) {
  switch (lang) {
    case 'en':
      return 'Sorry, I could not understand you clearly. Please speak again.';
    case 'bho':
      return 'माफ करीं, राउर बात ठीक से समझ ना आइल। कृपया फेर से बोलीं।';
    case 'mag':
      return 'माफ करहू, तोहर बात समझ न आइल। कृपया दोबारा बोलहू।';
    case 'mai':
      return 'क्षमा करू, अहाँक बात बुझबा मे नहि आयल। कृपया फेर सँ बाजू।';
    default:
      return 'माफ कीजिए, आपकी बात समझ नहीं आई। कृपया दोबारा बोलिए।';
  }
}

Map<String, dynamic> _buildBiharDemoReply({
  required String message,
  required String language,
  required String district,
  required List<Map<String, String>> history,
}) {
  final lower = message.toLowerCase();
  final historyText = history.map((m) => (m['text'] ?? '').toLowerCase()).join(' ');
  final isFollowUpOnTomato = historyText.contains('tamatar') ||
      historyText.contains('टमाटर') ||
      historyText.contains('tomato');

  // 1. Follow-up turn (e.g., "Iska ilaaj kya hai?" or age given like "25 din" / "25 days")
  final asksTreatmentOrAge = lower.contains('ilaaj') ||
      lower.contains('ilaj') ||
      lower.contains('इलाज') ||
      lower.contains('upay') ||
      lower.contains('dawa') ||
      lower.contains('din') ||
      lower.contains('दिन') ||
      lower.contains('week') ||
      lower.contains('hafte') ||
      lower.contains('day') ||
      lower.contains('old') ||
      lower.contains('treat') ||
      lower.contains('remedy') ||
      lower.contains('cure');

  if (isFollowUpOnTomato && asksTreatmentOrAge) {
    final answer = _localizedText(
      language,
      en: 'Yellow tomato leaves can happen due to nutrient deficiency or over-watering. Keep irrigation light and avoid water logging near the roots. Please send a photo of the affected leaves so I can help you better.',
      hi: 'टमाटर के पत्ते पीले होने के कई कारण हो सकते हैं, जैसे पोषक तत्वों की कमी या पानी की समस्या। अभी सिंचाई नियंत्रित रखें और जड़ के पास पानी न भरने दें। कृपया प्रभावित पत्तों की एक फोटो भेजिए, जिससे मैं बेहतर मदद कर सकूं।',
      bho: 'टमाटर के पतवा पियर होखे के कई कारण हो सकेला, जइसे खाद-पोषण के कमी भा जादा पानी। खेत में पानी मत जमे दीं। कृपया खराब पतवा के एगो फोटो भेजीं, जेसे हम सही उपाय बता सकीं।',
      mag: 'टमाटर के पतिया पीयर होवे के कई कारण हो सके हे, जइसे पोषक तत्व के कमी या बेसी पानी। खेत में पानी न जमे दहू। कृपया खराब पतिया के एगो फोटो भेजहू, ताकि हम सही मदद कर सकी।',
      mai: 'टमाटरक पात पीयर होयबाक कतेको कारण भ सकैत अछि, जेना पोषक तत्वक कमी वा बेसी पानि। खेत मे पानि नहि जमय दिअ। कृपया प्रभावित पातक एकटा फोटो पठाउ, जाहि सँ हम नीक सँ मदद क सकी।',
    );
    return {
      'status': 'ok',
      'intent': 'CROP_DISEASE',
      'answer': answer,
      'speech_text': answer,
      'follow_up_question': null,
      'needs_photo': true,
      'data_source': 'demo',
      'is_verified_live': false,
    };
  }

  // 2. Initial Tomato yellowing query -> Ask short follow-up question first!
  if ((lower.contains('tamatar') || lower.contains('टमाटर') || lower.contains('tomato')) &&
      (lower.contains('peel') ||
          lower.contains('पील') ||
          lower.contains('yellow') ||
          lower.contains('पियर') ||
          lower.contains('पीयर') ||
          lower.contains('patte') ||
          lower.contains('पत्त') ||
          lower.contains('पतवा') ||
          lower.contains('पतिया') ||
          lower.contains('पात') ||
          lower.contains('leaf') ||
          lower.contains('leaves'))) {
    final followUp = _localizedText(
      language,
      en: 'How many days old are your tomato plants, and do you also see any brown or black spots on the leaves?',
      hi: 'आपके टमाटर के पौधे कितने दिन पुराने हैं, और क्या पत्तों पर काले या भूरे धब्बे भी दिख रहे हैं?',
      bho: 'राउर टमाटर के पौधा कतना दिन के भइल बा, आ का पतवा पर करिया भा भूरा दाग भी लउकत बा?',
      mag: 'तोहर टमाटर के पौधा केतना दिन पुरान हे, आ की पतिया पर करिया या भूरा दाग भी दिख रहल हे?',
      mai: 'अहाँक टमाटरक गाछ कतेक दिन पुरान अछि, आ की पात पर कारी वा भूरा दाग सेहो देखाय पड़ैत अछि?',
    );
    return {
      'status': 'ok',
      'intent': 'CROP_DISEASE',
      'answer': followUp,
      'speech_text': followUp,
      'follow_up_question': followUp,
      'needs_photo': true,
      'data_source': 'demo',
      'is_verified_live': false,
    };
  }

  // 3. Mixed Hindi-English disease query ("Mere crop mein disease lag gaya hai")
  if (lower.contains('disease') ||
      lower.contains('bimari') ||
      lower.contains('बीमारी') ||
      lower.contains('rog') ||
      lower.contains('रोग') ||
      lower.contains('keeda') ||
      lower.contains('कीड़') ||
      lower.contains('pest')) {
    final answer = _localizedText(
      language,
      en: 'I understand your crop has a disease or pest issue. Please tell me which crop it is and send a clear photo of the affected leaf so I can help.',
      hi: 'मैं समझ गया कि आपकी फसल में रोग लगा है। कृपया बताइए यह कौन-सी फसल है और प्रभावित पत्ते की एक साफ फोटो भेजिए, ताकि मैं सही जांच कर सकूं।',
      bho: 'हम समझ गइनी कि राउर फसल में बीमारी लागल बा। बताईं ई कौन फसल ह आ खराब पतवा के एगो फोटो भेजीं, ताकि सही सलाह दे सकीं।',
      mag: 'हम समझ गेलियई कि तोहर फसल में बीमारी लागल हे। बताहू ई कौन फसल हे आ खराब पतिया के एगो फोटो भेजहू।',
      mai: 'हम बुझि गेलहुँ जे अहाँक फसल मे रोग लागल अछि। कृपया बताउ ई कोन फसल अछि आ प्रभावित पातक एकटा फोटो पठाउ।',
    );
    return {
      'status': 'ok',
      'intent': 'CROP_DISEASE',
      'answer': answer,
      'speech_text': answer,
      'follow_up_question': answer,
      'needs_photo': true,
      'data_source': 'demo',
      'is_verified_live': false,
    };
  }

  // 4. Weather & Rain
  if (_looksLikeWeatherOrIrrigation(lower) &&
      (lower.contains('weather') ||
          lower.contains('mausam') ||
          lower.contains('मौसम') ||
          lower.contains('barish') ||
          lower.contains('बारिश') ||
          lower.contains('rain'))) {
    final answer = _localizedText(
      language,
      en: 'Demo Weather ($district): Partly cloudy sky today with a high near 29°C. There is a 25% chance of light rain in the next 24 hours, so plan any spraying for early morning.',
      hi: 'डेमो मौसम जानकारी ($district): आज आसमान हल्का बादल वाला रहेगा और अधिकतम तापमान लगभग 29 डिग्री रहेगा। अगले 24 घंटे में हल्की बारिश की 25% संभावना है, इसलिए छिड़काव सुबह के समय करें।',
      bho: 'डेमो मौसम जानकारी ($district): आज हल्का बादल रही आ तापमान लगभग 29 डिग्री रही। अगिला 24 घंटा में हल्का बारिश के 25% संभावना बा, एहसे दवाई छिड़काव सबेरे करीं।',
      mag: 'डेमो मौसम जानकारी ($district): आज हल्का बादल रहतई आ तापमान लगभग 29 डिग्री रहतई। अगिला 24 घंटा में हल्का बारिश के उम्मीद हे।',
      mai: 'डेमो मौसम जानकारी ($district): आइ हल्का बादल रहत आ तापमान लगभग 29 डिग्री रहत। अगिला 24 घंटा मे हल्का वर्षाक संभावना अछि।',
    );
    return {
      'status': 'ok',
      'intent': 'WEATHER',
      'answer': answer,
      'speech_text': answer,
      'follow_up_question': null,
      'needs_photo': false,
      'data_source': 'demo',
      'is_verified_live': false,
    };
  }

  // 5. Irrigation
  if (lower.contains('sinchai') ||
      lower.contains('सिंचाई') ||
      lower.contains('irrigat') ||
      lower.contains('paani') ||
      lower.contains('पानी') ||
      lower.contains('water')) {
    final answer = _localizedText(
      language,
      en: 'Irrigation Advice: Give light irrigation only when the topsoil feels dry. Watering early in the morning or in the evening is best to avoid afternoon evaporation.',
      hi: 'सिंचाई सलाह: मिट्टी की ऊपरी सतह सूखी लगे तभी हल्की सिंचाई करें। दोपहर की तेज धूप की जगह सुबह या शाम को पानी देना सबसे अच्छा रहता है।',
      bho: 'सिंचाई सलाह: जब माटी के ऊपर के परत सूखल लागे तबे हल्का पानी दीं। दुपहरिया के बदले सबेरे भा सांझ के सिंचाई कईल सबसे बढ़िया होला।',
      mag: 'सिंचाई सलाह: जब माटी सूखल लगे तबे हल्का पानी दहू। दुपहरिया के बजाय सबेरे या सांझ के पानी देवे से फसल बढ़िया रहे हे।',
      mai: 'सिंचाई सलाह: जखन माटि ऊपर सँ सूखल लागय तखनहि हल्का पानि दिअ। दोपहरक बदला भोर वा साँझ मे पानि देब नीक होइत अछि।',
    );
    return {
      'status': 'ok',
      'intent': 'IRRIGATION',
      'answer': answer,
      'speech_text': answer,
      'follow_up_question': null,
      'needs_photo': false,
      'data_source': 'demo',
      'is_verified_live': false,
    };
  }

  // 6. Mandi Prices
  if (lower.contains('mandi') ||
      lower.contains('मंडी') ||
      lower.contains('bhav') ||
      lower.contains('भाव') ||
      lower.contains('price') ||
      lower.contains('rate') ||
      lower.contains('daam') ||
      lower.contains('दाम')) {
    final answer = _localizedText(
      language,
      en: 'Demo Mandi Rates ($district): Tomato ₹1,300 to ₹1,550 per quintal, Potato ₹1,100 to ₹1,250 per quintal, and Wheat ₹2,425 per quintal. Always verify today’s exact rate at your local mandi.',
      hi: 'डेमो मंडी भाव ($district): टमाटर ₹1,300 से ₹1,550 प्रति क्विंटल, आलू ₹1,100 से ₹1,250 प्रति क्विंटल और गेहूं ₹2,425 प्रति क्विंटल चल रहा है। बेचने से पहले स्थानीय मंडी समिति से पक्का भाव जरूर जांच लें।',
      bho: 'डेमो मंडी भाव ($district): टमाटर ₹1,300 से ₹1,550 क्विंटल, आलू ₹1,100 से ₹1,250 क्विंटल आ गेहूं ₹2,425 क्विंटल बा। बेचे से पहिले मंडी में पक्का भाव जरूर पूछ लीं।',
      mag: 'डेमो मंडी भाव ($district): टमाटर ₹1,300 से ₹1,550 क्विंटल, आलू ₹1,100 से ₹1,250 क्विंटल आ गेहूं ₹2,425 क्विंटल चल रहल हे।',
      mai: 'डेमो मंडी भाव ($district): टमाटर ₹1,300 सँ ₹1,550 प्रति क्विंटल, आलू ₹1,100 सँ ₹1,250 आ गहूम ₹2,425 प्रति क्विंटल अछि।',
    );
    return {
      'status': 'ok',
      'intent': 'MANDI_PRICES',
      'answer': answer,
      'speech_text': answer,
      'follow_up_question': null,
      'needs_photo': false,
      'data_source': 'demo',
      'is_verified_live': false,
    };
  }

  // 7. Government Schemes
  if (lower.contains('scheme') ||
      lower.contains('yojana') ||
      lower.contains('योजना') ||
      lower.contains('kisan') ||
      lower.contains('किसान') ||
      lower.contains('subsidy') ||
      lower.contains('anudan') ||
      lower.contains('अनुदान')) {
    final answer = _localizedText(
      language,
      en: 'Government Schemes: Small and marginal farmers receive ₹6,000 per year under PM-KISAN. Farmers in Bihar can also apply for Bihar Rajya Fasal Sahayata Yojana and Diesel Subsidy using Aadhaar, bank account, and land records.',
      hi: 'सरकारी योजना जानकारी: छोटे और सीमांत किसानों के लिए पीएम-किसान में ₹6,000 सालाना मिलते हैं। बिहार के किसानों के लिए बिहार राज्य फसल सहायता योजना और डीजल अनुदान भी उपलब्ध है। इसके लिए आधार, बैंक खाता और जमीन के कागज जरूरी हैं।',
      bho: 'सरकारी योजना जानकारी: छोट किसान खातिर पीएम-किसान में सालाना ₹6,000 मिलेला। बिहार में फसल सहायता योजना आ डीजल अनुदान के लाभ भी मिलेला। आधार आ जमीन के कागज तैयार राखीं।',
      mag: 'सरकारी योजना जानकारी: छोट किसान खातिर पीएम-किसान में सालाना ₹6,000 मिलई हे। बिहार राज्य फसल सहायता योजना आ डीजल अनुदान के लाभ भी ले सके ही।',
      mai: 'सरकारी योजना जानकारी: छोट किसान लेल पीएम-किसान मे सालाना ₹6,000 भेटैत अछि। बिहार राज्य फसल सहायता योजना आ डीजल अनुदान सेहो उपलब्ध अछि।',
    );
    return {
      'status': 'ok',
      'intent': 'GOVT_SCHEMES',
      'answer': answer,
      'speech_text': answer,
      'follow_up_question': null,
      'needs_photo': false,
      'data_source': 'demo',
      'is_verified_live': false,
    };
  }

  // 8. Default helpful prompt
  final fallback = _localizedText(
    language,
    en: 'I am Kisan Saathi. You can speak to ask me about crop diseases, weather alerts, irrigation, mandi prices, or government farming schemes.',
    hi: 'मैं किसान साथी हूँ। आप मुझसे फसल की बीमारी, आज का मौसम, सिंचाई, मंडी भाव या सरकारी योजनाओं के बारे में बोलकर पूछ सकते हैं।',
    bho: 'हम किसान साथी बानी। रउआ फसल के बीमारी, मौसम, सिंचाई, मंडी भाव भा सरकारी योजना के बारे में बोलके पूछ सकेनी।',
    mag: 'हम किसान साथी हियई। तूँ फसल के बीमारी, मौसम, सिंचाई, मंडी भाव या योजना के बारे में बोलके पूछ सके ही।',
    mai: 'हम किसान साथी छी। अहाँ फसलक रोग, मौसम, सिंचाई, मंडी भाव वा सरकारी योजनाक बारे मे बाजिकय पूछि सकैत छी।',
  );
  return {
    'status': 'ok',
    'intent': 'GENERAL_FARMING',
    'answer': fallback,
    'speech_text': fallback,
    'follow_up_question': null,
    'needs_photo': false,
    'data_source': 'demo',
    'is_verified_live': false,
  };
}

Map<String, dynamic> _buildDemoPhotoDiagnosis(String language, String cropHint) {
  final answer = _localizedText(
    language,
    en: 'Demo Photo Screening ($cropHint): The leaves show yellowing and signs of early blight or nitrogen deficiency. Remove heavily damaged leaves, avoid standing water in the field, and consult your nearest Krishi Vigyan Kendra (KVK) before spraying neem oil or nutrients.',
    hi: 'डेमो फोटो जांच ($cropHint): पत्तों में पीलापन और शुरुआती झुलसा / नाइट्रोजन की कमी के लक्षण दिख रहे हैं। सबसे पहले ज्यादा खराब पत्तों को हटा दें, खेत में जलभराव न होने दें, और नजदीकी कृषि विज्ञान केंद्र (KVK) से सलाह लेकर नीम तेल या उपयुक्त पोषक तत्व का छिड़काव करें।',
    bho: 'डेमो फोटो जांच ($cropHint): पतवा में पियरपन आ शुरुआती झुलसा भा खाद के कमी के लक्षण लउकत बा। पहिले खराब पतवा हटा दीं, पानी मत जमे दीं, आ नजदीकी कृषि केंद्र से पूछके सही दवाई छिड़कीं।',
    mag: 'डेमो फोटो जांच ($cropHint): पतिया में पीयरपन आ शुरुआती झुलसा या पोषक तत्व के कमी के लक्षण दिख रहल हे। खराब पतिया हटा के पानी निकासी ठीक करहू।',
    mai: 'डेमो फोटो जांच ($cropHint): पात मे पीयरपन आ शुरुआती झुलसा वा पोषक तत्वक कमीक लक्षण देखाय पड़ैत अछि। पहिने खराब पात हटा दिअ आ खेत मे पानि नहि जमय दिअ।',
  );
  return {
    'status': 'ok',
    'intent': 'CROP_PHOTO_DIAGNOSIS',
    'answer': answer,
    'speech_text': answer,
    'follow_up_question': null,
    'needs_photo': false,
    'data_source': 'demo',
    'is_verified_live': false,
  };
}

String _localizedText(
  String lang, {
  required String en,
  required String hi,
  required String bho,
  required String mag,
  required String mai,
}) {
  switch (lang) {
    case 'en':
      return en;
    case 'bho':
      return bho;
    case 'mag':
      return mag;
    case 'mai':
      return mai;
    default:
      return hi;
  }
}

Future<void> _handleDemoFeatures(
  HttpResponse response, {
  required String district,
  required String language,
}) async {
  final weather = await _fetchBiharOpenMeteo(district);
  final temp = weather?['current']?['temperature_2m'];
  final humidity = weather?['current']?['relative_humidity_2m'];
  final weatherIsLive = weather != null && temp != null;
  final isEn = language == 'en';

  await _sendJson(response, HttpStatus.ok, {
    'status': 'ok',
    'district': district,
    'data_source': 'demo',
    'features': [
      {
        'id': 'farm_brain',
        'title': isEn
            ? 'AI Farm Brain (Today’s Priority)'
            : 'AI Farm Brain (आज की प्राथमिकता)',
        'badge': 'Demo Priority',
        'summary': _localizedText(
          language,
          en: '$district region: Give light irrigation to tomato crops between 6–9 AM and inspect lower leaves.',
          hi: '$district क्षेत्र: टमाटर की फसल में सुबह 6–9 बजे हल्की सिंचाई और पत्तों की जांच करें।',
          bho: '$district क्षेत्र: टमाटर के फसल में सबेरे 6–9 बजे हल्का सिंचाई आ पतवा के जांच करीं।',
          mag: '$district क्षेत्र: टमाटर के फसल में सबेरे हल्का सिंचाई आ पतिया के जांच करहू।',
          mai: '$district क्षेत्र: टमाटरक फसल मे भोर मे हल्का सिंचाई आ पातक जांच करू।',
        ),
        'voice_query': isEn
            ? 'What irrigation should I do today?'
            : 'मेरे खेत में आज क्या काम करना चाहिए?',
      },
      {
        'id': 'weather',
        'title': 'Weather & Spray Alert ($district)',
        'badge': weatherIsLive ? 'Open-Meteo Live' : 'Demo Weather',
        'summary': weatherIsLive
            ? (isEn
                ? 'Current temperature $temp°C, humidity $humidity%. Morning hours with calm wind are suitable for spraying.'
                : 'वर्तमान तापमान $temp°C, नमी $humidity%। हवा धीमी रहने पर सुबह छिड़काव के लिए उपयुक्त समय है।')
            : (isEn
                ? 'Partly cloudy today around 29°C with a 25% chance of light rain in the next 24h (Demo).'
                : 'आज हल्का बादल और ~29°C तापमान। अगले 24 घंटे में हल्की बारिश की 25% संभावना (Demo)।'),
        'voice_query': isEn
            ? 'Will it rain in $district today?'
            : '$district में आज बारिश होगी क्या?',
      },
      {
        'id': 'mandi',
        'title': 'Mandi Prices & Selling ($district APMC)',
        'badge': 'Demo Rates',
        'summary': isEn
            ? 'Tomato ₹1,300–₹1,550/qtl • Potato ₹1,100–₹1,250/qtl • Wheat ₹2,425/qtl (MSP).'
            : 'टमाटर ₹1,300–₹1,550/क्विंटल • आलू ₹1,100–₹1,250/क्विंटल • गेहूं ₹2,425/क्विंटल (MSP)।',
        'voice_query': isEn
            ? 'What is the tomato price in $district mandi?'
            : '$district मंडी में टमाटर का भाव क्या है?',
      },
      {
        'id': 'crop_doctor',
        'title': 'Crop Doctor (Leaf Photo Screening)',
        'badge': 'Interactive Tool',
        'summary': isEn
            ? 'Upload a photo of yellowing leaves, spots, or pests to get quick preliminary guidance.'
            : 'पीले पत्तों, धब्बों या कीट की फोटो भेजकर तुरंत शुरुआती सलाह और सुरक्षित उपाय पाएं।',
        'voice_query': isEn
            ? 'My tomato leaves are turning yellow, what should I do?'
            : 'मेरे टमाटर के पत्ते पीले हो रहे हैं, क्या करूं?',
      },
      {
        'id': 'schemes',
        'title': 'Govt Schemes (PM-KISAN & Bihar BRFSY)',
        'badge': 'Demo Eligibility',
        'summary': isEn
            ? 'PM-KISAN (₹6,000/yr), Bihar Rajya Fasal Sahayata Yojana (BRFSY), and Diesel Subsidy details.'
            : 'पीएम-किसान (₹6,000/वर्ष), बिहार राज्य फसल सहायता योजना (BRFSY) और डीजल अनुदान जानकारी।',
        'voice_query': isEn
            ? 'Tell me about PM-KISAN and farming schemes'
            : 'पीएम-किसान और सरकारी योजना की जानकारी दें',
      },
      {
        'id': 'traceability',
        'title': 'Crop Passport & Traceability',
        'badge': 'Demo Lot #KS-PAT-04',
        'summary': isEn
            ? 'Share a verified QR Crop Passport post-harvest so buyers can verify farm origin and quality.'
            : 'कटाई के बाद QR फसल पासपोर्ट से खरीदारों को गुणवत्ता और खेत की सत्यापित जानकारी दिखाएं।',
        'voice_query': isEn
            ? 'How do I sell my crop and create a QR passport?'
            : 'मेरी फसल की बिक्री और क्यूआर पासपोर्ट कैसे बनाएं?',
      },
    ],
  });
}
