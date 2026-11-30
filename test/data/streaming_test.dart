import 'dart:async';
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:torex_ai/core/errors/failure.dart';
import 'package:torex_ai/features/providers/data/provider_clients.dart';
import 'package:torex_ai/features/providers/domain/provider_contract.dart';



/// A fake SSE body that emits the given chunks.
Stream<List<int>> sseBody(List<String> payloads) async* {
  for (final payload in payloads) {
    yield utf8.encode('data: $payload\n\n');
  }
  yield utf8.encode('data: [DONE]\n\n');
}

const connection = ProviderConnection(
  id: 'test',
  kind: 'openai',
  baseUrl: 'https://example.com/v1',
  apiKey: 'sk-test',
);

const request = CompletionRequest(
  model: 'gpt-4o',
  messages: [ChatMessage(role: ChatRole.user, content: 'Salom')],
);

void main() {
  test('openai stream yields concatenated content then done', () async {
    final client = OpenAiCompatibleClient(
      client: MockClient.streaming((request, bodyStream) async {
        expect(request.url.path, endsWith('/chat/completions'));
        expect(request.headers['Authorization'], 'Bearer sk-test');
        final body = jsonDecode(await bodyStream.bytesToString());
        expect(body['model'], 'gpt-4o');
        expect(body['stream'], isTrue);
        return http.StreamedResponse(
          sseBody([
            '{"choices":[{"delta":{"content":"Sal"}}]}',
            '{"choices":[{"delta":{"content":"om"}}]}',
          ]),
          200,
        );
      }),
    );

    final deltas = await client
        .stream(
          request: request,
          connection: connection,
          token: CancellationToken(),
        )
        .toList();

    final text = deltas.map((d) => d.content ?? '').join();
    expect(text, 'Salom');
    expect(deltas.last.done, isTrue);
  });

  test('http 401 surfaces an unauthorized failure', () async {
    final client = OpenAiCompatibleClient(
      client: MockClient.streaming((request, bodyStream) async {
        return http.StreamedResponse(
          Stream.value(utf8.encode('{"error":{"message":"bad key"}}')),
          401,
        );
      }),
    );

    expect(
      client
          .stream(
            request: request,
            connection: connection,
            token: CancellationToken(),
          )
          .toList(),
      throwsA(
        isA<AppFailure>().having(
          (f) => f.kind,
          'kind',
          FailureKind.unauthorized,
        ),
      ),
    );
  });

  test('cancelling stops the stream early', () async {
    final controller = StreamController<List<int>>();
    final client = OpenAiCompatibleClient(
      client: MockClient.streaming((request, bodyStream) async {
        return http.StreamedResponse(controller.stream, 200);
      }),
    );

    final token = CancellationToken();
    final received = <String>[];
    final sub = client
        .stream(request: request, connection: connection, token: token)
        .listen((d) => received.add(d.content ?? ''));

    controller.add(utf8.encode('data: {"choices":[{"delta":{"content":"a"}}]}\n\n'));
    await Future<void>.delayed(const Duration(milliseconds: 20));
    token.cancel();
    await Future<void>.delayed(const Duration(milliseconds: 40));
    await sub.cancel();

    expect(received.join(), 'a');
  });

  test('anthropic builds system prompt out of the turn list', () async {
    late Map<String, dynamic> sent;
    final client = AnthropicClient(
      client: MockClient.streaming((request, bodyStream) async {
        sent = jsonDecode(await bodyStream.bytesToString());
        expect(request.headers['x-api-key'], 'sk-test');
        expect(request.headers['anthropic-version'], isNotNull);
        return http.StreamedResponse(
          sseBody([
            '{"type":"content_block_delta","delta":{"type":"text_delta","text":"Hi"}}',
          ]),
          200,
        );
      }),
    );

    final deltas = await client
        .stream(
          request: const CompletionRequest(
            model: 'claude-sonnet-4',
            messages: [
              ChatMessage(role: ChatRole.system, content: 'Be brief.'),
              ChatMessage(role: ChatRole.user, content: 'Hello'),
            ],
          ),
          connection: const ProviderConnection(
            id: 'anthropic',
            kind: 'anthropic',
            baseUrl: 'https://api.anthropic.com/v1',
            apiKey: 'sk-test',
          ),
          token: CancellationToken(),
        )
        .toList();

    expect(sent['system'], 'Be brief.');
    expect((sent['messages'] as List).length, 1);
    expect(deltas.map((d) => d.content ?? '').join(), 'Hi');
  });

  test('gemini uses the key as a query parameter', () async {
    final client = GeminiClient(
      client: MockClient.streaming((request, bodyStream) async {
        expect(request.url.queryParameters['key'], 'g-key');
        expect(request.url.path, contains('streamGenerateContent'));
        return http.StreamedResponse(
          sseBody([
            '{"candidates":[{"content":{"parts":[{"text":"Hi"}]}}]}',
          ]),
          200,
        );
      }),
    );

    final deltas = await client
        .stream(
          request: const CompletionRequest(
            model: 'gemini-2.5-flash',
            messages: [ChatMessage(role: ChatRole.user, content: 'Hello')],
          ),
          connection: const ProviderConnection(
            id: 'gemini',
            kind: 'gemini',
            baseUrl: 'https://generativelanguage.googleapis.com/v1beta',
            apiKey: 'g-key',
          ),
          token: CancellationToken(),
        )
        .toList();

    expect(deltas.map((d) => d.content ?? '').join(), 'Hi');
  });

  test('a buffered non-stream JSON response still resolves', () async {
    final client = OpenAiCompatibleClient(
      client: MockClient.streaming((request, bodyStream) async {
        await bodyStream.bytesToString();
        return http.StreamedResponse(
          Stream.value(
            utf8.encode(
              '{"choices":[{"message":{"content":"Buffered"}}]}',
            ),
          ),
          200,
        );
      }),
    );

    final deltas = await client
        .stream(
          request: request,
          connection: connection,
          token: CancellationToken(),
        )
        .toList();

    expect(deltas.map((d) => d.content ?? '').join(), 'Buffered');
  });

  test('ping reports success and failure correctly', () async {
    final ok = OpenAiCompatibleClient(
      client: MockClient.streaming((request, bodyStream) async {
        await bodyStream.bytesToString();
        return http.StreamedResponse(Stream.value(utf8.encode('{}')), 200);
      }),
    );
    await expectLater(
      ok.ping(connection: connection, token: CancellationToken()),
      completes,
    );

    final bad = OpenAiCompatibleClient(
      client: MockClient.streaming((request, bodyStream) async {
        await bodyStream.bytesToString();
        return http.StreamedResponse(Stream.value(utf8.encode('{}')), 400);
      }),
    );
    await expectLater(
      bad.ping(connection: connection, token: CancellationToken()),
      throwsA(isA<AppFailure>()),
    );
  });
}
