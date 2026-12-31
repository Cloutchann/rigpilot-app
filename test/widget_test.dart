import 'dart:typed_data';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:rigpilot/data/models/chat_models.dart';
import 'package:rigpilot/data/repositories/chat_repository.dart';
import 'package:rigpilot/data/services/rigpilot_api.dart';
import 'package:rigpilot/data/services/settings_store.dart';
import 'package:rigpilot/main.dart';
import 'package:rigpilot/ui/features/chat/view_models/chat_view_model.dart';
import 'package:rigpilot/ui/features/chat/views/composer_bar.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  test('ServerConfig builds Bearer and Cloudflare Access headers cleanly', () {
    const bearerCfg = ServerConfig(
      baseUrl: 'https://chat.example.com/',
      authMode: AuthMode.bearerToken,
      bearerToken: 'tok-123',
    );
    expect(bearerCfg.normalizedBaseUrl, 'https://chat.example.com');
    expect(bearerCfg.authHeaders()['Authorization'], 'Bearer tok-123');

    const cfCfg = ServerConfig(
      baseUrl: 'https://chat.example.com',
      authMode: AuthMode.cloudflareServiceToken,
      cfClientId: 'id-1',
      cfClientSecret: 'sec-2',
    );
    expect(cfCfg.authHeaders()['CF-Access-Client-Id'], 'id-1');
    expect(cfCfg.authHeaders()['CF-Access-Client-Secret'], 'sec-2');
  });

  test('formatModelLabel formats LM Studio IDs cleanly', () {
    expect(formatModelLabel('google/gemma-4-e4b'), 'Gemma 4 E4b');
    expect(formatModelLabel('qwen/qwen3.5-9b'), 'Qwen3.5 9b');
  });

  testWidgets('Local Agent renders welcome state, native Gboard image paste field, and + menu', (tester) async {
    final repo = ChatRepository(api: RigPilotApi(), store: SettingsStore());
    final vm = ChatViewModel(repository: repo);
    await vm.init();

    await tester.pumpWidget(RigPilotApp(viewModel: vm));
    await tester.pumpAndSettle();

    expect(find.text('Welcome to Local Agent'), findsOneWidget);
    expect(find.text('Connect Local Agent'), findsOneWidget);

    // Verify native TextField has ContentInsertionConfiguration for Gboard clipboard images
    final tf = tester.widget<TextField>(find.byType(TextField));
    expect(tf.contentInsertionConfiguration, isNotNull);
    expect(tf.textInputAction, TextInputAction.newline);

    // Attaching image bytes displays thumbnail preview with close button
    vm.addImageBytes(
      Uint8List.fromList(<int>[
        0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D,
        0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
        0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00,
        0x0A, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
        0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49,
        0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
      ]),
      mimeType: 'image/png',
    );
    await tester.pump();
    expect(vm.attachedImages.length, 1);

    // Open the + menu and verify all 6 options
    await tester.tap(find.byIcon(Icons.add));
    await tester.pumpAndSettle();
    for (final label in const <String>['Photos', 'Camera', 'Files', 'Browser', 'Mentions', 'Actions']) {
      expect(find.text(label), findsOneWidget);
    }
  });
}
