import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kisaan_saathi_prototype/screens/voice_home_screen.dart';
import 'package:kisaan_saathi_prototype/services/assistant_api.dart';
import 'package:kisaan_saathi_prototype/services/voice_service.dart';
import 'package:kisaan_saathi_prototype/theme/app_colors.dart';

class _MockApiMissingKey extends AssistantApi {
  Completer<AssistantTurnResult>? pendingCompleter;

  @override
  Future<BackendHealth> checkHealth() async {
    return const BackendHealth(
      reachable: true,
      geminiConfigured: false,
      geminiStatus: 'key not set',
      model: 'gemini-3.1-flash-lite',
    );
  }

  @override
  Future<AssistantTurnResult> sendVoiceTurn({
    required String message,
    required String language,
    required String district,
    required String mode,
    required List<Map<String, String>> history,
  }) async {
    if (pendingCompleter != null && !pendingCompleter!.isCompleted) {
      return pendingCompleter!.future;
    }
    if (mode == 'demo') {
      if (language == 'en') {
        return const AssistantTurnResult(
          status: 'ok',
          intent: 'CROP_DISEASE',
          answer: 'How many days old are your tomato plants?',
          speechText: 'How many days old are your tomato plants?',
          needsPhoto: true,
          dataSource: 'demo',
          isVerifiedLive: false,
        );
      }
      return const AssistantTurnResult(
        status: 'ok',
        intent: 'CROP_DISEASE',
        answer: 'आपके टमाटर के पौधे कितने दिन पुराने हैं?',
        speechText: 'आपके टमाटर के पौधे कितने दिन पुराने हैं?',
        needsPhoto: true,
        dataSource: 'demo',
        isVerifiedLive: false,
      );
    }
    return const AssistantTurnResult(
      status: 'key_not_set',
      intent: 'CONFIG_MISSING',
      answer: 'key not set',
      speechText: 'key not set',
      needsPhoto: false,
      dataSource: 'key_not_set',
      isVerifiedLive: false,
    );
  }
}

class _StubVoiceService extends VoiceService {
  @override
  Future<void> speak({
    required String messageId,
    required String text,
    required String locale,
    required void Function(String? speakingId) onSpeakingChanged,
  }) async {}

  @override
  Future<void> stopSpeaking({
    void Function(String? speakingId)? onSpeakingChanged,
  }) async {}

  @override
  Future<void> stopListening() async {}
}

void main() {
  testWidgets(
      'Displays 5 languages including English, user transcript, Thinking state, key not set badge, and Demo features',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 1920);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final mockApi = _MockApiMissingKey();
    final pending = Completer<AssistantTurnResult>();
    mockApi.pendingCompleter = pending;

    await tester.pumpWidget(
      MaterialApp(
        theme: buildKisaanTheme(),
        home: VoiceHomeScreen(
          apiOverride: mockApi,
          voiceOverride: _StubVoiceService(),
          autoPlayWelcomeOnStart: false,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('KISAAN SAATHI'), findsOneWidget);
    expect(find.text('हिंदी'), findsOneWidget);
    expect(find.text('भोजपुरी'), findsOneWidget);
    expect(find.text('मगही'), findsOneWidget);
    expect(find.text('मैथिली'), findsOneWidget);
    expect(find.text('English'), findsOneWidget);
    expect(find.text('Gemini: key not set'), findsOneWidget);

    // Tap quick voice chip -> immediately shows "आपने पूछा: ..." + "सोच रहा हूँ... / Thinking..."
    await tester.tap(find.text('टमाटर के पत्ते पीले'));
    await tester.pump(const Duration(milliseconds: 50));

    expect(
      find.text('आपने पूछा: "मेरे टमाटर के पत्ते पीले हो रहे हैं, क्या करूं?"'),
      findsOneWidget,
    );
    expect(find.byKey(const Key('thinking_indicator_bubble')), findsOneWidget);
    expect(find.text('सोच रहा हूँ... / Thinking...'), findsWidgets);

    // Complete Live turn without key -> gracefully displays "key not set"
    pending.complete(const AssistantTurnResult(
      status: 'key_not_set',
      intent: 'CONFIG_MISSING',
      answer: 'key not set',
      speechText: 'key not set',
      needsPhoto: false,
      dataSource: 'key_not_set',
      isVerifiedLive: false,
    ));
    mockApi.pendingCompleter = null;
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 350));

    expect(find.text('key not set'), findsWidgets);

    // Switch to Demo Mode from inline button -> header badge updates to Demo (key not set), never Gemini Ready
    final demoBtn = find.text('Demo Mode चलाएं');
    await tester.ensureVisible(demoBtn);
    await tester.tap(demoBtn);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.drag(find.byType(ListView).last, const Offset(0, -600));
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('Demo (key not set)'), findsOneWidget);
    expect(find.text('Gemini Ready'), findsNothing);
    expect(find.text('आपके टमाटर के पौधे कितने दिन पुराने हैं?'), findsOneWidget);
    expect(find.text('पत्तों की फोटो भेजें'), findsOneWidget);

    // Switch language to English and verify English UI + query flow
    await tester.tap(find.text('English'));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('Tap to Speak'), findsOneWidget);
    expect(find.text('Yellow Tomato Leaves'), findsOneWidget);

    await tester.tap(find.text('Yellow Tomato Leaves'));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.drag(find.byType(ListView).last, const Offset(0, -600));
    await tester.pump(const Duration(milliseconds: 100));

    expect(
      find.text('You asked: "My tomato leaves are turning yellow, what should I do?"'),
      findsOneWidget,
    );
    expect(find.text('How many days old are your tomato plants?'), findsOneWidget);
    expect(find.text('Send Leaf Photo'), findsOneWidget);

    // Open App Services (Demo) sheet
    await tester.tap(find.text('App Services (Demo)'));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Kisaan Saathi Main App Features (Demo)'), findsOneWidget);
  });
}
