import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'package:rigpilot/data/models/chat_models.dart';
import 'package:rigpilot/data/repositories/chat_repository.dart';
import 'package:rigpilot/data/services/app_update_service.dart';
import 'package:rigpilot/data/services/rigpilot_api.dart';
import 'package:rigpilot/data/services/settings_store.dart';
import 'package:rigpilot/data/services/tts_service.dart';
import 'package:rigpilot/main.dart';
import 'package:rigpilot/ui/features/chat/view_models/chat_view_model.dart';
import 'package:rigpilot/ui/features/chat/views/chat_screen.dart';
import 'package:rigpilot/ui/features/chat/views/composer_bar.dart';

final List<int> _kTransparentPng = <int>[
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D,
  0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00,
  0x0A, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49,
  0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
];

class _MockImageHttpHeaders implements HttpHeaders {
  final Map<String, List<String>> _values = <String, List<String>>{};

  @override
  void add(String name, Object value, {bool preserveHeaderCase = false}) {
    _values.putIfAbsent(name.toLowerCase(), () => <String>[]).add(value.toString());
  }

  @override
  void set(String name, Object value, {bool preserveHeaderCase = false}) {
    _values[name.toLowerCase()] = <String>[value.toString()];
  }

  @override
  String? value(String name) {
    final list = _values[name.toLowerCase()];
    return list == null || list.isEmpty ? null : list.first;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _MockImageHttpResponse implements HttpClientResponse {
  _MockImageHttpResponse(this._bytes);

  final List<int> _bytes;

  @override
  int get statusCode => HttpStatus.ok;

  @override
  int get contentLength => _bytes.length;

  @override
  HttpClientResponseCompressionState get compressionState =>
      HttpClientResponseCompressionState.notCompressed;

  @override
  StreamSubscription<List<int>> listen(
    void Function(List<int> event)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) {
    return Stream<List<int>>.value(_bytes).listen(
      onData,
      onError: onError,
      onDone: onDone,
      cancelOnError: cancelOnError,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _MockImageHttpRequest implements HttpClientRequest {
  _MockImageHttpRequest(this.uri, this.headers, this._bytes);

  @override
  final Uri uri;

  @override
  final HttpHeaders headers;

  final List<int> _bytes;

  @override
  Future<HttpClientResponse> close() async => _MockImageHttpRequest._response(_bytes);

  static HttpClientResponse _response(List<int> bytes) => _MockImageHttpResponse(bytes);

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _MockImageHttpClient implements HttpClient {
  _MockImageHttpClient(this.requests);

  final List<_MockImageHttpRequest> requests;

  @override
  bool autoUncompress = true;

  @override
  Future<HttpClientRequest> getUrl(Uri url) async {
    final req = _MockImageHttpRequest(
      url,
      _MockImageHttpHeaders(),
      _kTransparentPng,
    );
    requests.add(req);
    return req;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _MockImageHttpOverrides extends HttpOverrides {
  final List<_MockImageHttpRequest> requests = <_MockImageHttpRequest>[];

  @override
  HttpClient createHttpClient(SecurityContext? context) =>
      _MockImageHttpClient(requests);
}

class _RecordedRequest {
  _RecordedRequest({
    required this.method,
    required this.uri,
    required this.headers,
    required this.body,
  });

  final String method;
  final Uri uri;
  final Map<String, String> headers;
  final String body;
}

class _FakeHttpClient extends http.BaseClient {
  _FakeHttpClient(this._handler);

  final Future<http.StreamedResponse> Function(_RecordedRequest req) _handler;
  final List<_RecordedRequest> requests = <_RecordedRequest>[];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final bodyBytes = await request.finalize().toBytes();
    final recorded = _RecordedRequest(
      method: request.method,
      uri: request.url,
      headers: Map<String, String>.from(request.headers),
      body: utf8.decode(bodyBytes),
    );
    requests.add(recorded);
    return _handler(recorded);
  }
}

http.StreamedResponse _jsonResp(Object data, {int status = 200}) {
  final bytes = utf8.encode(jsonEncode(data));
  return http.StreamedResponse(
    Stream<List<int>>.value(bytes),
    status,
    headers: const <String, String>{'content-type': 'application/json'},
  );
}

http.StreamedResponse _sseResp(List<String> frames, {int status = 200}) {
  final controller = StreamController<List<int>>();
  scheduleMicrotask(() {
    for (final frame in frames) {
      controller.add(utf8.encode(frame));
    }
    controller.close();
  });
  return http.StreamedResponse(
    controller.stream,
    status,
    headers: const <String, String>{
      'content-type': 'text/event-stream; charset=utf-8',
    },
  );
}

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

  test('Model parsing covers plan, telemetry, ask_user, inbox, and schedules', () {
    final plan = ExecutionPlan.fromJson(<String, dynamic>{
      'title': 'Deploy Checklist',
      'steps': <Map<String, dynamic>>[
        <String, dynamic>{'title': 'Analyze code', 'status': 'done'},
        <String, dynamic>{'title': 'Run tests', 'status': 'in_progress'},
        <String, dynamic>{'title': 'Ship APK', 'status': 'pending'},
      ],
    });
    expect(plan.title, 'Deploy Checklist');
    expect(plan.doneCount, 1);
    expect(plan.steps.length, 3);

    final telemetry = MessageTelemetry.fromJson(<String, dynamic>{
      'tokens_per_sec': 42.5,
      'context_fill_pct': 24,
      'duration_ms': 1800,
      'prompt_tokens': 512,
      'completion_tokens': 96,
      'rounds_used': 2,
    });
    expect(telemetry.hasDisplayData, isTrue);
    expect(telemetry.formatBadge(), '42.5 tok/s · 24% ctx · 1.8s');
    expect(
      telemetry.tooltipText(),
      'Prompt: 512 tok · Completion: 96 tok · Rounds: 2',
    );

    final askTc = ToolCallItem.fromJson(<String, dynamic>{
      'id': 'tc-ask-1',
      'name': 'ask_user',
      'status': 'awaiting_user_input',
      'needs_user_input': true,
      'result': <String, dynamic>{
        'question': 'Which environment?',
        'options': <String>['Staging', 'Production'],
      },
    });
    expect(askTc.needsUserInput, isTrue);
    expect(askTc.question, 'Which environment?');
    expect(askTc.options, const <String>['Staging', 'Production']);

    final inbox = InboxResponse.fromJson(<String, dynamic>{
      'unread_count': 1,
      'items': <Map<String, dynamic>>[
        <String, dynamic>{
          'id': 7,
          'source': 'pc_health',
          'title': 'PC Healthy',
          'body': 'CPU 12%',
          'severity': 'success',
          'read': 0,
          'created_at': '2026-12-31 16:00:00',
        },
      ],
    });
    expect(inbox.unreadCount, 1);
    expect(inbox.items.single.read, isFalse);
    expect(inbox.items.single.severity, 'success');

    final task = ScheduledTask.fromJson(<String, dynamic>{
      'id': 3,
      'name': 'Morning Briefing',
      'kind': 'morning_briefing',
      'interval_minutes': 1440,
      'enabled': 1,
      'one_shot': 0,
      'next_run_at': 1800000000.0,
    });
    expect(task.enabled, isTrue);
    expect(task.oneShot, isFalse);
    expect(task.intervalMinutes, 1440);
  });

  test('RigPilotApi sends CF Access headers on proactive endpoints and parses SSE stream', () async {
    final client = _FakeHttpClient((req) async {
      if (req.uri.path == '/api/inbox') {
        return _jsonResp(<String, dynamic>{
          'unread_count': 1,
          'items': <Map<String, dynamic>>[
            <String, dynamic>{
              'id': 1,
              'title': 'Backup OK',
              'body': 'Snapshot completed',
              'source': 'scheduler',
              'severity': 'success',
              'read': false,
              'created_at': '2026-12-31 16:00:00',
            },
          ],
        });
      }
      if (req.uri.path == '/api/schedules') {
        return _jsonResp(<Map<String, dynamic>>[
          <String, dynamic>{
            'id': 10,
            'name': 'PC Health',
            'kind': 'pc_health',
            'interval_minutes': 30,
            'enabled': true,
          },
        ]);
      }
      if (req.uri.path == '/api/schedules/10/run') {
        return _jsonResp(<String, dynamic>{
          'ok': true,
          'task_id': 10,
          'name': 'PC Health',
          'suppressed': false,
        });
      }
      if (req.uri.path == '/api/chat') {
        return _sseResp(<String>[
          'data: ${jsonEncode(<String, dynamic>{
                'type': 'plan_updated',
                'plan': <String, dynamic>{
                  'title': 'Fix Bug',
                  'steps': <Map<String, dynamic>>[
                    <String, dynamic>{'title': 'Inspect', 'status': 'done'},
                    <String, dynamic>{'title': 'Patch', 'status': 'in_progress'},
                  ],
                },
              })}\n\n',
          'data: ${jsonEncode(<String, dynamic>{
                'type': 'content',
                'delta': 'Hello ',
              })}\n\n',
          'data: ${jsonEncode(<String, dynamic>{
                'type': 'user_input_required',
                'tool_call': <String, dynamic>{
                  'id': 'ask-1',
                  'name': 'ask_user',
                  'status': 'awaiting_user_input',
                  'needs_user_input': true,
                  'result': <String, dynamic>{
                    'question': 'Proceed?',
                    'options': <String>['Yes', 'No'],
                  },
                },
              })}\n\n',
          'data: ${jsonEncode(<String, dynamic>{
                'type': 'done',
                'reply': 'Hello world',
                'telemetry': <String, dynamic>{
                  'tokens_per_sec': 50,
                  'context_fill_pct': 18,
                  'duration_ms': 900,
                },
              })}\n\n',
        ]);
      }
      return _jsonResp(<String, dynamic>{'error': 'unexpected ${req.uri.path}'}, status: 404);
    });

    final api = RigPilotApi(client: client);
    const cfConfig = ServerConfig(
      baseUrl: 'https://chat.example.com',
      authMode: AuthMode.cloudflareServiceToken,
      cfClientId: 'cf-id',
      cfClientSecret: 'cf-secret',
    );

    final inbox = await api.fetchInbox(cfConfig);
    expect(inbox.unreadCount, 1);
    final schedules = await api.fetchSchedules(cfConfig);
    expect(schedules.single.id, 10);
    final runRes = await api.runScheduleNow(cfConfig, 10);
    expect(runRes.ok, isTrue);

    final seenTypes = <String>[];
    final reply = await api.streamMessage(
      cfConfig,
      threadId: '1',
      message: 'hi',
      onEvent: (evt) => seenTypes.add(evt.type),
    );

    expect(seenTypes, const <String>['plan_updated', 'content', 'user_input_required', 'done']);
    expect(reply.reply, 'Hello world');
    expect(reply.plan?.doneCount, 1);
    expect(reply.awaitingUserInput, isTrue);
    expect(reply.toolCalls.single.options, const <String>['Yes', 'No']);
    expect(reply.telemetry?.formatBadge(), '50 tok/s · 18% ctx · 900ms');

    expect(client.requests.length, 4);
    for (final req in client.requests) {
      expect(req.headers['CF-Access-Client-Id'], 'cf-id');
      expect(req.headers['CF-Access-Client-Secret'], 'cf-secret');
    }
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

  testWidgets('ChatScreen renders ProactiveDrawer with Run Now, PlanChecklist, ask_user pills, and telemetry badge', (tester) async {
    var runNowCalls = 0;
    final sentMessages = <String>[];
    var unread = 1;

    final client = _FakeHttpClient((req) async {
      if (req.uri.path == '/api/threads' && req.method == 'GET') {
        return _jsonResp(<Map<String, dynamic>>[
          <String, dynamic>{'id': 1, 'title': 'Server Parity'},
        ]);
      }
      if (req.uri.path == '/api/models') {
        return _jsonResp(<String>['google/gemma-4-e4b']);
      }
      if (req.uri.path == '/api/mentions') {
        return _jsonResp(<String, dynamic>{'is_owner': true});
      }
      if (req.uri.path == '/api/inbox') {
        return _jsonResp(<String, dynamic>{
          'unread_count': unread,
          'items': <Map<String, dynamic>>[
            <String, dynamic>{
              'id': 42,
              'source': 'morning_briefing',
              'title': 'Daily Summary',
              'body': 'All systems nominal.',
              'severity': 'info',
              'read': unread == 0,
              'created_at': '2026-12-31 16:00:00',
            },
          ],
        });
      }
      if (req.uri.path == '/api/schedules') {
        return _jsonResp(<Map<String, dynamic>>[
          <String, dynamic>{
            'id': 9,
            'name': 'Health Watch',
            'kind': 'pc_health',
            'interval_minutes': 60,
            'enabled': true,
            'prompt': 'alert_only',
            'next_run_at': DateTime.now().millisecondsSinceEpoch / 1000 + 1800,
          },
        ]);
      }
      if (req.uri.path == '/api/schedules/9/run' && req.method == 'POST') {
        runNowCalls += 1;
        unread = 2;
        return _jsonResp(<String, dynamic>{
          'ok': true,
          'task_id': 9,
          'name': 'Health Watch',
          'suppressed': false,
        });
      }
      if (req.uri.path == '/api/threads/1/messages') {
        return _jsonResp(<Map<String, dynamic>>[
          <String, dynamic>{
            'id': 100,
            'role': 'user',
            'content': 'Check deployment',
          },
          <String, dynamic>{
            'id': 101,
            'role': 'assistant',
            'content': 'Here is the current plan.',
            'plan': <String, dynamic>{
              'title': 'Release Steps',
              'steps': <Map<String, dynamic>>[
                <String, dynamic>{'title': 'Lint code', 'status': 'done'},
                <String, dynamic>{'title': 'Run widget tests', 'status': 'in_progress'},
                <String, dynamic>{'title': 'Publish release', 'status': 'pending'},
              ],
            },
            'tool_calls': <Map<String, dynamic>>[
              <String, dynamic>{
                'id': 'ask-99',
                'name': 'ask_user',
                'status': 'awaiting_user_input',
                'needs_user_input': true,
                'result': <String, dynamic>{
                  'question': 'Should I build a release APK now?',
                  'options': <String>['Build APK', 'Skip for now'],
                },
              },
            ],
            'telemetry': <String, dynamic>{
              'tokens_per_sec': 38.4,
              'context_fill_pct': 27,
              'duration_ms': 1400,
              'prompt_tokens': 400,
              'completion_tokens': 54,
              'rounds_used': 1,
            },
          },
        ]);
      }
      if (req.uri.path == '/api/chat' && req.method == 'POST') {
        final decoded = jsonDecode(req.body) as Map<String, dynamic>;
        sentMessages.add((decoded['message'] ?? '').toString());
        return _sseResp(<String>[
          'data: ${jsonEncode(<String, dynamic>{
                'type': 'done',
                'reply': 'Confirmed: ${decoded['message']}',
              })}\n\n',
        ]);
      }
      return _jsonResp(<String, dynamic>{'ok': true});
    });

    final repo = ChatRepository(
      api: RigPilotApi(client: client),
      store: SettingsStore(),
    );
    final vm = ChatViewModel(repository: repo);
    await vm.init();
    await vm.updateServerConfig(
      const ServerConfig(
        baseUrl: 'https://chat.example.com',
        authMode: AuthMode.bearerToken,
        bearerToken: 'secret-token',
      ),
    );

    await tester.pumpWidget(RigPilotApp(viewModel: vm));
    await tester.pumpAndSettle();

    // Verify PlanChecklist
    expect(find.text('Release Steps'), findsOneWidget);
    expect(find.text('1/3 done'), findsOneWidget);
    expect(find.text('Lint code'), findsOneWidget);
    expect(find.text('Run widget tests'), findsOneWidget);

    // Verify telemetry badge
    expect(find.text('38.4 tok/s · 27% ctx · 1.4s'), findsOneWidget);

    // Verify ask_user card & quick-reply pills
    expect(find.text('CLARIFICATION NEEDED'), findsOneWidget);
    expect(find.text('Should I build a release APK now?'), findsOneWidget);
    expect(find.text('Build APK'), findsOneWidget);
    expect(find.text('Skip for now'), findsOneWidget);

    // Tap quick-reply pill and verify it sends option text
    await tester.tap(find.text('Build APK'));
    await tester.pumpAndSettle();
    expect(sentMessages, contains('Build APK'));

    // Verify unread badge on bell icon and open ProactiveDrawer
    expect(find.text('1'), findsOneWidget);
    await tester.tap(find.byTooltip('Proactive Feed & Schedules'));
    await tester.pumpAndSettle();

    expect(find.text('Proactive Feed'), findsOneWidget);
    expect(find.text('Daily Summary'), findsOneWidget);
    expect(find.text('All systems nominal.'), findsOneWidget);

    // Switch to Schedules tab and trigger Run Now
    await tester.tap(find.text('Schedules (1)'));
    await tester.pumpAndSettle();
    expect(find.text('Health Watch'), findsOneWidget);
    await tester.tap(find.text('Run Now'));
    await tester.pumpAndSettle();

    expect(runNowCalls, 1);
    expect(vm.unreadInboxCount, 2);

    // Ensure auth header was sent on proactive routes too
    final inboxReq = client.requests.firstWhere((r) => r.uri.path == '/api/inbox');
    final runReq = client.requests.firstWhere((r) => r.uri.path == '/api/schedules/9/run');
    expect(inboxReq.headers['Authorization'], 'Bearer secret-token');
    expect(runReq.headers['Authorization'], 'Bearer secret-token');
  });

  test('Artifact image URL resolution, auth header scoping, and deduplication', () {
    const cfConfig = ServerConfig(
      baseUrl: 'https://chat.example.com/',
      authMode: AuthMode.cloudflareServiceToken,
      cfClientId: 'cf-id-1',
      cfClientSecret: 'cf-sec-2',
    );
    const bearerConfig = ServerConfig(
      baseUrl: 'https://chat.example.com',
      authMode: AuthMode.bearerToken,
      bearerToken: 'tok-xyz',
    );

    expect(
      resolveServerImageUrl('/api/artifacts/desktop.png', cfConfig),
      'https://chat.example.com/api/artifacts/desktop.png',
    );
    expect(
      resolveServerImageUrl('api/artifacts/shot.png', cfConfig),
      'https://chat.example.com/api/artifacts/shot.png',
    );
    expect(
      resolveServerImageUrl('https://cdn.other.com/pic.png', cfConfig),
      'https://cdn.other.com/pic.png',
    );
    expect(
      resolveServerImageUrl('data:image/png;base64,abc', cfConfig),
      'data:image/png;base64,abc',
    );

    final cfHeaders = resolveImageHeaders(
      'https://chat.example.com/api/artifacts/desktop.png',
      cfConfig,
    );
    expect(cfHeaders?['CF-Access-Client-Id'], 'cf-id-1');
    expect(cfHeaders?['CF-Access-Client-Secret'], 'cf-sec-2');

    final bearerHeaders = resolveImageHeaders(
      'https://chat.example.com/api/artifacts/desktop.png',
      bearerConfig,
    );
    expect(bearerHeaders?['Authorization'], 'Bearer tok-xyz');

    expect(
      resolveImageHeaders('https://cdn.other.com/pic.png', cfConfig),
      isNull,
    );

    const msg = ChatMessage(
      role: 'assistant',
      content:
          '![Desktop](/api/artifacts/desktop_1.png)\nAlso see /api/artifacts/desktop_1.png and /api/artifacts/desktop_2.png.',
      toolCalls: <ToolCallItem>[
        ToolCallItem(
          name: 'capture_desktop',
          result: 'Saved screenshot to /api/artifacts/desktop_3.png!',
        ),
        ToolCallItem(
          name: 'capture_desktop',
          result: 'Duplicate /api/artifacts/desktop_2.png',
        ),
      ],
    );
    expect(
      extractStandaloneArtifactUrls(msg),
      const <String>[
        '/api/artifacts/desktop_2.png',
        '/api/artifacts/desktop_3.png',
      ],
    );

    // Reject templates, trailing slash, whitespace, non-image extensions, and braces
    expect(isValidArtifactImagePath('/api/artifacts/{fname}'), isFalse);
    expect(isValidArtifactImagePath('/api/artifacts/{fname}.png'), isFalse);
    expect(isValidArtifactImagePath('/api/artifacts/'), isFalse);
    expect(isValidArtifactImagePath('/api/artifacts/desktop.png/'), isFalse);
    expect(isValidArtifactImagePath('/api/artifacts/my file.png'), isFalse);
    expect(isValidArtifactImagePath('/api/artifacts/report.txt'), isFalse);
    expect(isValidArtifactImagePath('/api/artifacts/shot.png}'), isFalse);

    // Accept real image extensions (case-insensitive)
    expect(isValidArtifactImagePath('/api/artifacts/desktop.png'), isTrue);
    expect(isValidArtifactImagePath('/api/artifacts/photo.jpg'), isTrue);
    expect(isValidArtifactImagePath('/api/artifacts/photo.JPEG'), isTrue);
    expect(isValidArtifactImagePath('/api/artifacts/banner.webp'), isTrue);
    expect(isValidArtifactImagePath('/api/artifacts/anim.gif'), isTrue);
    expect(isValidArtifactImagePath('/api/artifacts/UPPER.PNG'), isTrue);

    const templateMsg = ChatMessage(
      role: 'assistant',
      content:
          'Example template: /api/artifacts/{fname} and /api/artifacts/ and /api/artifacts/shot.png/ and /api/artifacts/my file.png and /api/artifacts/report.txt and /api/artifacts/valid.WEBP.',
    );
    expect(
      extractStandaloneArtifactUrls(templateMsg),
      const <String>['/api/artifacts/valid.WEBP'],
    );
  });

  testWidgets('ChatScreen renders inline Markdown and artifact images with CF Access headers and fullscreen viewer', (tester) async {
    final prevOverrides = HttpOverrides.current;
    final mockOverrides = _MockImageHttpOverrides();
    HttpOverrides.global = mockOverrides;
    addTearDown(() {
      HttpOverrides.global = prevOverrides;
    });

    final client = _FakeHttpClient((req) async {
      if (req.uri.path == '/api/threads') {
        return _jsonResp(<Map<String, dynamic>>[
          <String, dynamic>{'id': 1, 'title': 'Screenshots'},
        ]);
      }
      if (req.uri.path == '/api/models') {
        return _jsonResp(<String>['google/gemma-4-e4b']);
      }
      if (req.uri.path == '/api/mentions') {
        return _jsonResp(<String, dynamic>{'is_owner': true});
      }
      if (req.uri.path == '/api/inbox') {
        return _jsonResp(<String, dynamic>{'unread_count': 0, 'items': <Object>[]});
      }
      if (req.uri.path == '/api/schedules') {
        return _jsonResp(<Object>[]);
      }
      if (req.uri.path == '/api/threads/1/messages') {
        return _jsonResp(<Map<String, dynamic>>[
          <String, dynamic>{
            'id': 1,
            'role': 'user',
            'content': 'capture desktop',
          },
          <String, dynamic>{
            'id': 2,
            'role': 'assistant',
            'content':
                'Here is your screen:\n![Desktop](/api/artifacts/desktop_1.png)\nDuplicate ref: /api/artifacts/desktop_1.png\nSecond capture: /api/artifacts/desktop_2.png.',
          },
        ]);
      }
      return _jsonResp(<String, dynamic>{'ok': true});
    });

    final repo = ChatRepository(
      api: RigPilotApi(client: client),
      store: SettingsStore(),
    );
    final vm = ChatViewModel(repository: repo);
    await vm.init();
    await vm.updateServerConfig(
      const ServerConfig(
        baseUrl: 'https://chat.example.com',
        authMode: AuthMode.cloudflareServiceToken,
        cfClientId: 'cf-client-id',
        cfClientSecret: 'cf-client-secret',
      ),
    );

    await tester.pumpWidget(RigPilotApp(viewModel: vm));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    final images = tester.widgetList<Image>(find.byType(Image)).toList();
    final netProviders = images
        .map((img) => img.image)
        .whereType<NetworkImage>()
        .toList();

    expect(
      netProviders.map((p) => p.url).toList(),
      const <String>[
        'https://chat.example.com/api/artifacts/desktop_1.png',
        'https://chat.example.com/api/artifacts/desktop_2.png',
      ],
    );
    for (final provider in netProviders) {
      expect(provider.headers?['CF-Access-Client-Id'], 'cf-client-id');
      expect(provider.headers?['CF-Access-Client-Secret'], 'cf-client-secret');
    }
    expect(mockOverrides.requests.length, greaterThanOrEqualTo(2));
    for (final req in mockOverrides.requests) {
      expect(req.headers.value('CF-Access-Client-Id'), 'cf-client-id');
      expect(req.headers.value('CF-Access-Client-Secret'), 'cf-client-secret');
    }

    // Tap first inline image to open fullscreen viewer
    await tester.tap(find.byType(Image).first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byType(InteractiveViewer), findsOneWidget);
    expect(find.byTooltip('Close image viewer'), findsOneWidget);

    await tester.tap(find.byTooltip('Close image viewer'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(InteractiveViewer), findsNothing);
  });

  test('AppUpdateService parses version.json and streams APK download with progress', () async {
    final tmpDir = Directory.systemTemp.createTempSync('rigpilot_update_test_');
    addTearDown(() {
      if (tmpDir.existsSync()) tmpDir.deleteSync(recursive: true);
    });

    final chunk1 = utf8.encode('APK-PART-1-');
    final chunk2 = utf8.encode('APK-PART-2');
    final totalBytes = chunk1.length + chunk2.length;

    final client = _FakeHttpClient((req) async {
      if (req.uri.path.endsWith('/version.json')) {
        return _jsonResp(<String, dynamic>{
          'version_name': '1.2.0',
          'build_number': 7,
          'commit': 'abc1234',
          'notes': 'feat: inline screenshots',
          'apk_url': 'https://example.com/LocalAgent-android.apk',
        });
      }
      if (req.uri.path.endsWith('/LocalAgent-android.apk')) {
        final ctrl = StreamController<List<int>>();
        scheduleMicrotask(() {
          ctrl.add(chunk1);
          ctrl.add(chunk2);
          ctrl.close();
        });
        return http.StreamedResponse(
          ctrl.stream,
          200,
          contentLength: totalBytes,
        );
      }
      return _jsonResp(<String, dynamic>{'error': 'not found'}, status: 404);
    });

    final service = AppUpdateService(
      client: client,
      manifestUrl: 'https://example.com/version.json',
      isAndroidOverride: true,
    );

    final release = await service.fetchLatestRelease();
    expect(release.versionName, '1.2.0');
    expect(release.buildNumber, 7);
    expect(release.displayLabel, 'v1.2.0 (#7)');
    expect(release.notes, 'feat: inline screenshots');

    final progressValues = <double?>[];
    final savedPath = await service.downloadApk(
      release.apkUrl,
      updatesDir: tmpDir.path,
      onProgress: progressValues.add,
    );
    expect(File(savedPath).existsSync(), isTrue);
    expect(File(savedPath).readAsStringSync(), 'APK-PART-1-APK-PART-2');
    expect(progressValues.whereType<double>().any((v) => v > 0 && v < 1), isTrue);
    expect(progressValues.last, 1.0);
  });

  testWidgets('ChatScreen shows update banner, handles permission flow, reuses downloaded APK, and displays App Updates drawer item', (tester) async {
    final tmpDir = Directory.systemTemp.createTempSync('rigpilot_update_ui_');
    addTearDown(() {
      if (tmpDir.existsSync()) tmpDir.deleteSync(recursive: true);
    });

    var downloadCount = 0;
    var installCalls = 0;
    String? installedPath;

    final httpClient = _FakeHttpClient((req) async {
      if (req.uri.path.endsWith('/version.json')) {
        return _jsonResp(<String, dynamic>{
          'version_name': '1.0.0',
          'build_number': 7,
          'commit': 'def5678',
          'notes': 'feat: in-app updater',
          'apk_url': 'https://example.com/LocalAgent-android.apk',
        });
      }
      if (req.uri.path.endsWith('/LocalAgent-android.apk')) {
        downloadCount += 1;
        final bytes = utf8.encode('FAKE-APK-BINARY');
        return http.StreamedResponse(
          Stream<List<int>>.value(bytes),
          200,
          contentLength: bytes.length,
        );
      }
      return _jsonResp(<String, dynamic>{'error': 'unexpected'}, status: 404);
    });

    final updateService = AppUpdateService(
      client: httpClient,
      manifestUrl: 'https://example.com/version.json',
      isAndroidOverride: true,
      getAppInfoOverride: () async => AppVersionInfo(
        versionName: '1.0.0',
        buildNumber: 1,
        updatesDir: tmpDir.path,
      ),
      downloadApkOverride: (apkUrl, updatesDir, onProgress) async {
        downloadCount += 1;
        onProgress?.call(0.5);
        final file =
            File('$updatesDir${Platform.pathSeparator}LocalAgent-android.apk');
        file.writeAsStringSync('FAKE-APK-BINARY');
        onProgress?.call(1.0);
        return file.path;
      },
      installApkOverride: (apkPath) async {
        installedPath = apkPath;
        installCalls += 1;
        return installCalls == 1
            ? InstallApkStatus.permissionRequired
            : InstallApkStatus.launched;
      },
    );

    final repo = ChatRepository(api: RigPilotApi(), store: SettingsStore());
    final vm = ChatViewModel(
      repository: repo,
      updateService: updateService,
      autoCheckUpdates: true,
    );
    await vm.init();

    await tester.pumpWidget(RigPilotApp(viewModel: vm));
    await tester.pumpAndSettle();

    expect(find.text('Update available: v1.0.0 (#7)'), findsOneWidget);
    expect(find.text('feat: in-app updater'), findsOneWidget);
    expect(find.text('Update'), findsOneWidget);

    // First tap downloads APK and gets permissionRequired
    await tester.tap(find.text('Update'));
    await tester.pumpAndSettle();

    expect(downloadCount, 1);
    expect(installCalls, 1);
    expect(installedPath, isNotNull);
    expect(installedPath!.endsWith('LocalAgent-android.apk'), isTrue);
    expect(
      find.text('Allow "Install unknown apps" for Local Agent, then tap Install.'),
      findsOneWidget,
    );
    expect(find.text('Install'), findsOneWidget);

    // Second tap reuses cached APK without re-downloading
    await tester.tap(find.text('Install'));
    await tester.pumpAndSettle();

    expect(downloadCount, 1);
    expect(installCalls, 2);
    expect(find.text('Confirm the update in Android installer.'), findsOneWidget);

    // Open left drawer and check App Updates tile
    final scaffoldState = tester.state<ScaffoldState>(find.byType(Scaffold));
    scaffoldState.openDrawer();
    await tester.pumpAndSettle();

    expect(find.text('App Updates'), findsOneWidget);
    expect(find.text('Update available: v1.0.0 (#7)'), findsWidgets);
  });

  test('stripMarkdownForSpeech and TtsService handle Kokoro audio and local fallback', () async {
    final tmpDir = Directory.systemTemp.createTempSync('rigpilot_tts_test_');
    addTearDown(() {
      if (tmpDir.existsSync()) tmpDir.deleteSync(recursive: true);
    });

    final cleaned = stripMarkdownForSpeech(
      '<think>hidden thought</think>**Hello** `world`! Check [docs](https://example.com).\n```dart\nprint(1);\n```',
    );
    expect(cleaned, isNot(contains('hidden thought')));
    expect(cleaned, contains('Hello world!'));
    expect(cleaned, contains('docs'));
    expect(cleaned, contains('code block omitted.'));

    var return501 = false;
    final playedPaths = <String>[];
    final spokenLocal = <String>[];

    final client = _FakeHttpClient((req) async {
      if (req.uri.path == '/api/tts/status') {
        return _jsonResp(<String, dynamic>{
          'ok': true,
          'engine': 'kokoro',
          'voice': 'af_heart',
          'voices': <String>['af_heart', 'am_michael'],
        });
      }
      if (req.uri.path == '/api/tts') {
        expect(req.headers['CF-Access-Client-Id'], 'id-tts');
        if (return501) {
          return _jsonResp(<String, dynamic>{'error': 'unavailable'}, status: 501);
        }
        return http.StreamedResponse(
          Stream<List<int>>.value(<int>[0x49, 0x44, 0x33, 0x03]),
          200,
          headers: const <String, String>{'content-type': 'audio/mpeg'},
        );
      }
      return _jsonResp(<String, dynamic>{'error': 'not found'}, status: 404);
    });

    const cfg = ServerConfig(
      baseUrl: 'https://chat.example.com',
      authMode: AuthMode.cloudflareServiceToken,
      cfClientId: 'id-tts',
      cfClientSecret: 'sec-tts',
    );

    final tts = TtsService(
      client: client,
      isAndroidOverride: true,
      getCacheDirOverride: () async => tmpDir.path,
      playAudioOverride: (path) async {
        playedPaths.add(path);
        return true;
      },
      speakLocalOverride: (text, speed) async {
        spokenLocal.add(text);
        return true;
      },
    );

    final status = await tts.fetchStatus(cfg);
    expect(status.engine, 'kokoro');
    expect(status.usesBackendAudio, isTrue);
    expect(status.voices, const <String>['af_heart', 'am_michael']);

    await tts.speakText(cfg, 'Hello there.', status: status);
    expect(playedPaths.length, 1);
    expect(spokenLocal, isEmpty);

    return501 = true;
    await tts.speakText(cfg, 'Fallback test.', status: status);
    expect(spokenLocal, const <String>['Fallback test.']);
  });

  test('RigPilotApi supports Memory, Profile, and Community endpoints with auth headers', () async {
    final client = _FakeHttpClient((req) async {
      if (req.uri.path == '/api/memory' && req.method == 'GET') {
        return _jsonResp(<Map<String, dynamic>>[
          <String, dynamic>{
            'id': 1,
            'category': 'preference',
            'content': 'Prefer concise answers',
            'updated_at': '2026-12-31 12:00:00',
          },
        ]);
      }
      if (req.uri.path == '/api/memory/status') {
        return _jsonResp(<String, dynamic>{
          'ok': true,
          'embedding_model': 'nomic-embed-text-v1.5',
          'embeddings_cached': 12,
          'semantic_active': true,
        });
      }
      if (req.uri.path == '/api/profile' && req.method == 'GET') {
        return _jsonResp(<String, dynamic>{
          'name': 'RigPilot',
          'persona': 'Sharp assistant',
          'boundaries': 'Ask before pushing',
          'ongoing_projects': 'rigpilot-app',
          'scratchpad': '- ship OTA',
        });
      }
      if (req.uri.path == '/api/community' && req.method == 'GET') {
        final bytes = utf8.encode(jsonEncode(<Map<String, dynamic>>[
          <String, dynamic>{
            'id': 5,
            'author_email': 'alice@example.com',
            'author_label': 'Alice',
            'role': 'user',
            'content': 'Hey team!',
          },
        ]));
        return http.StreamedResponse(
          Stream<List<int>>.value(bytes),
          200,
          headers: const <String, String>{
            'content-type': 'application/json',
            'x-current-user-email': 'owner@example.com',
            'x-is-owner': '1',
          },
        );
      }
      return _jsonResp(<String, dynamic>{'error': 'unexpected'}, status: 404);
    });

    final api = RigPilotApi(client: client);
    const cfg = ServerConfig(
      baseUrl: 'https://chat.example.com',
      authMode: AuthMode.bearerToken,
      bearerToken: 'tok-mem',
    );

    final mems = await api.fetchUserMemories(cfg);
    expect(mems.single.category, 'preference');
    final mStatus = await api.fetchMemoryStatus(cfg);
    expect(mStatus.pillLabel, 'Embeddings: nomic-embed-text-v1.5');
    final prof = await api.fetchAgentProfile(cfg);
    expect(prof.name, 'RigPilot');
    final feed = await api.fetchCommunityMessages(cfg);
    expect(feed.isOwner, isTrue);
    expect(feed.currentUser, 'owner@example.com');
    expect(feed.messages.single.displayAuthor, 'Alice');

    for (final req in client.requests) {
      expect(req.headers['Authorization'], 'Bearer tok-mem');
    }
  });

  testWidgets('ChatScreen supports Read Aloud, Speak button, Memory & Identity drawer, and Community Board drawer', (tester) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final spokenTexts = <String>[];
    final postedCommunity = <String>[];
    var savedProfileName = '';

    final client = _FakeHttpClient((req) async {
      if (req.uri.path == '/api/threads') {
        return _jsonResp(<Map<String, dynamic>>[
          <String, dynamic>{'id': 1, 'title': 'Main Chat'},
        ]);
      }
      if (req.uri.path == '/api/models') {
        return _jsonResp(<String>['google/gemma-4-e4b']);
      }
      if (req.uri.path == '/api/mentions') {
        return _jsonResp(<String, dynamic>{'is_owner': true});
      }
      if (req.uri.path == '/api/inbox') {
        return _jsonResp(<String, dynamic>{'unread_count': 0, 'items': <Object>[]});
      }
      if (req.uri.path == '/api/schedules') {
        return _jsonResp(<Object>[]);
      }
      if (req.uri.path == '/api/tts/status') {
        return _jsonResp(<String, dynamic>{
          'ok': true,
          'engine': 'kokoro',
          'voice': 'af_heart',
          'voices': <String>['af_heart', 'bm_george'],
        });
      }
      if (req.uri.path == '/api/tts') {
        return _jsonResp(<String, dynamic>{'error': 'fallback'}, status: 501);
      }
      if (req.uri.path == '/api/threads/1/messages') {
        return _jsonResp(<Map<String, dynamic>>[
          <String, dynamic>{
            'id': 10,
            'role': 'assistant',
            'content': 'Systems look great today.',
          },
        ]);
      }
      if (req.uri.path == '/api/memory' && req.method == 'GET') {
        return _jsonResp(<Map<String, dynamic>>[
          <String, dynamic>{
            'id': 1,
            'category': 'workflow',
            'content': 'Run flutter analyze before pushing',
            'updated_at': '2026-12-31 12:00:00',
          },
        ]);
      }
      if (req.uri.path == '/api/memory/status') {
        return _jsonResp(<String, dynamic>{'ok': true, 'semantic_active': false});
      }
      if (req.uri.path == '/api/profile' && req.method == 'GET') {
        return _jsonResp(<String, dynamic>{
          'name': 'Local Agent',
          'persona': 'Helpful partner',
        });
      }
      if (req.uri.path == '/api/profile' && req.method == 'POST') {
        final body = jsonDecode(req.body) as Map<String, dynamic>;
        savedProfileName = (body['name'] ?? '').toString();
        return _jsonResp(<String, dynamic>{
          'ok': true,
          'profile': <String, dynamic>{
            'name': savedProfileName,
            'persona': body['persona'],
            'updated_at': '2026-12-31 15:00:00',
          },
        });
      }
      if (req.uri.path == '/api/community' && req.method == 'GET') {
        final bytes = utf8.encode(jsonEncode(<Map<String, dynamic>>[
          <String, dynamic>{
            'id': 1,
            'author_email': 'friend@example.com',
            'author_label': 'Friend',
            'role': 'user',
            'content': 'Anyone testing Kokoro?',
          },
        ]));
        return http.StreamedResponse(
          Stream<List<int>>.value(bytes),
          200,
          headers: const <String, String>{
            'content-type': 'application/json',
            'x-current-user-email': 'owner@example.com',
            'x-is-owner': '1',
          },
        );
      }
      if (req.uri.path == '/api/community' && req.method == 'POST') {
        final body = jsonDecode(req.body) as Map<String, dynamic>;
        final msgText = (body['content'] ?? '').toString();
        postedCommunity.add(msgText);
        return _jsonResp(<String, dynamic>{
          'id': 2,
          'author_email': 'owner@example.com',
          'author_label': 'owner',
          'role': 'user',
          'content': msgText,
        }, status: 201);
      }
      return _jsonResp(<String, dynamic>{'ok': true});
    });

    final ttsService = TtsService(
      client: client,
      isAndroidOverride: true,
      stopOverride: () async {},
      getCacheDirOverride: () async => '',
      speakLocalOverride: (text, speed) async {
        spokenTexts.add(text);
        return true;
      },
    );

    final repo = ChatRepository(
      api: RigPilotApi(client: client),
      store: SettingsStore(),
    );
    final vm = ChatViewModel(repository: repo, ttsService: ttsService);
    await vm.init();
    await vm.updateServerConfig(
      const ServerConfig(
        baseUrl: 'https://chat.example.com',
        authMode: AuthMode.bearerToken,
        bearerToken: 'tok-ui',
      ),
    );

    await tester.pumpWidget(RigPilotApp(viewModel: vm));
    await tester.pumpAndSettle();

    // Toggle Read Aloud in AppBar
    await tester.tap(find.byTooltip('Auto Read Aloud (kokoro)'));
    await tester.pumpAndSettle();
    expect(vm.readAloud, isTrue);

    // Tap per-message Speak button
    await tester.tap(find.text('Speak'));
    await tester.pumpAndSettle();
    expect(spokenTexts, const <String>['Systems look great today.']);

    // Open left drawer -> Memory & Identity
    final scaffoldState = tester.state<ScaffoldState>(find.byType(Scaffold));
    scaffoldState.openDrawer();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Memory & Identity'));
    await tester.pumpAndSettle();

    expect(find.text('Run flutter analyze before pushing'), findsOneWidget);
    expect(find.text('FTS5 Hybrid'), findsOneWidget);

    await tester.tap(find.text('Identity & Goals'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Local Agent'),
      'Jarvis',
    );
    await tester.tap(find.text('Save Identity'));
    await tester.pumpAndSettle();
    expect(savedProfileName, 'Jarvis');

    // Close end drawer, then open Community Board
    Navigator.of(tester.element(find.text('Save Identity'))).pop();
    await tester.pumpAndSettle();
    scaffoldState.openDrawer();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Community Board'));
    await tester.pumpAndSettle();

    expect(find.text('Anyone testing Kokoro?'), findsOneWidget);
    await tester.enterText(
      find.widgetWithText(TextField, 'Share a message... (@gemma or @ai for AI)'),
      '@gemma hello',
    );
    await tester.tap(find.byTooltip('Send community message'));
    await tester.pumpAndSettle();
    expect(postedCommunity, const <String>['@gemma hello']);

    // Close Community drawer to dispose its periodic refresh timer cleanly
    await tester.tap(find.byTooltip('Close Community Board'));
    await tester.pumpAndSettle();
  });
}
