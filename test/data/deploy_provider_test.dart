import 'dart:async';
import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:torex_ai/core/database/app_database.dart';
import 'package:torex_ai/core/errors/failure.dart';
import 'package:torex_ai/features/providers/data/provider_clients.dart';
import 'package:torex_ai/features/providers/data/provider_repository.dart';
import 'package:torex_ai/features/providers/domain/provider_contract.dart';
import 'package:torex_ai/features/providers/domain/provider_models.dart';

/// Everything specific to the Deploy integration: endpoints, streaming text,
/// the reasoning trace, the reasoning effort parameter and error mapping.
void main() {
  const deployConnection = ProviderConnection(
    id: 'deploy',
    kind: 'deploy',
    baseUrl: 'https://api-cdn.deploy.com/api/v1',
    apiKey: 'DEPLOY_API_KEY',
  );

  const request = CompletionRequest(
    model: 'deepseek-ai/deepseek-v4.1-flash-1017',
    messages: [ChatMessage(role: ChatRole.user, content: 'Salom')],
  );

  group('Deploy preset', () {
    test('is registered with the documented endpoint and model', () {
      final deploy = ProviderPresets.byId('deploy');
      expect(deploy, isNotNull);
      expect(deploy!.name, 'Deploy');
      expect(deploy.kind, ProviderKind.deploy);
      expect(deploy.baseUrl, 'https://api-cdn.deploy.com/api/v1');
      expect(deploy.builtIn, isTrue);
      expect(
        deploy.models.map((m) => m.id),
        contains('deepseek-ai/deepseek-v4.1-flash-1017'),
      );
    });

    test('is OpenAI compatible and requires a key', () {
      expect(ProviderKind.deploy.isOpenAiCompatible, isTrue);
      expect(ProviderPresets.deploy.allowsKeylessRequests, isFalse);
    });

    test('ships reasoning metadata for the DeepSeek model', () {
      final model = ProviderPresets.deploy.models.firstWhere(
        (m) => m.id == 'deepseek-ai/deepseek-v4.1-flash-1017',
      );
      expect(model.reasoning, isTrue);
      expect(model.displayName, 'DeepSeek V4.1 Flash 1017');
      expect(model.reasoningEfforts, contains(ReasoningEffort.max));
      expect(model.reasoningEfforts, contains(ReasoningEffort.none));
    });

    test('defaults to the documented high effort', () {
      expect(ProviderPresets.deploy.reasoningEffort, ReasoningEffort.high);
      expect(ProviderPresets.deploy.supportsReasoning, isTrue);
    });

    test('appears in the seeded catalogue and survives a reload', () async {
      final db = AppDatabase.withExecutor(NativeDatabase.memory());
      addTearDown(db.close);
      final repo = ProviderRepository(db);

      await repo.seedDefaults();
      final providers = await repo.all();
      final deploy = providers.firstWhere((p) => p.id == 'deploy');

      expect(deploy.models, hasLength(3));
      expect(deploy.reasoningEffort, ReasoningEffort.high);
      // A second seed must not duplicate or overwrite the row.
      await repo.seedDefaults();
      expect((await repo.all()).where((p) => p.id == 'deploy'), hasLength(1));
    });
  });

  group('request shape', () {
    test('hits /api/v1/chat/completions and forwards the effort', () async {
      late http.BaseRequest captured;
      late Map<String, dynamic> body;

      final client = OpenAiCompatibleClient(
        client: MockClient.streaming((request, bodyStream) async {
          captured = request;
          body = jsonDecode(await bodyStream.bytesToString());
          return http.StreamedResponse(
            Stream.value(utf8.encode('data: [DONE]\n\n')),
            200,
          );
        }),
      );

      await client
          .stream(
            request: const CompletionRequest(
              model: 'deepseek-ai/deepseek-v4.1-flash-1017',
              messages: [
                ChatMessage(role: ChatRole.user, content: 'Salom'),
              ],
              reasoningEffort: 'high',
            ),
            connection: deployConnection,
            token: CancellationToken(),
          )
          .drain<void>();

      expect(
        captured.url.toString(),
        'https://api-cdn.deploy.com/api/v1/chat/completions',
      );
      expect(captured.headers['Authorization'], 'Bearer DEPLOY_API_KEY');
      expect(captured.headers['Accept'], 'text/event-stream');
      expect(body['model'], 'deepseek-ai/deepseek-v4.1-flash-1017');
      expect(body['stream'], isTrue);
      expect(body['reasoning_effort'], 'high');
    });

    test('omits reasoning_effort when the provider does not support it', () async {
      late Map<String, dynamic> body;
      final client = OpenAiCompatibleClient(
        client: MockClient.streaming((request, bodyStream) async {
          body = jsonDecode(await bodyStream.bytesToString());
          return http.StreamedResponse(
            Stream.value(utf8.encode('data: [DONE]\n\n')),
            200,
          );
        }),
      );

      await client
          .stream(
            request: request,
            connection: const ProviderConnection(
              id: 'openai',
              kind: 'openai',
              baseUrl: 'https://api.openai.com/v1',
              apiKey: 'sk-test',
            ),
            token: CancellationToken(),
          )
          .drain<void>();

      expect(body.containsKey('reasoning_effort'), isFalse);
    });

    test('the factory routes deploy traffic to the OpenAI dialect', () {
      final factory = ProviderClientFactory();
      expect(factory.create(ProviderKind.deploy), isA<OpenAiCompatibleClient>());
    });
  });

  group('streaming', () {
    test('separates reasoning_content from the answer', () async {
      final client = OpenAiCompatibleClient(
        client: MockClient.streaming((request, bodyStream) async {
          await bodyStream.bytesToString();
          final controller = StreamController<List<int>>();
          for (final event in [
            '{"choices":[{"delta":{"reasoning_content":"Foydalanuvchi "}}]}',
            '{"choices":[{"delta":{"reasoning_content":"salom dedi."}}]}',
            '{"choices":[{"delta":{"content":"Salom"}}]}',
            '{"choices":[{"delta":{"content":", qanday yordam beray?"}}]}',
          ]) {
            controller.add(utf8.encode('data: $event\n\n'));
          }
          controller.add(utf8.encode('data: [DONE]\n\n'));
          unawaited(controller.close());
          return http.StreamedResponse(controller.stream, 200);
        }),
      );

      final deltas = await client
          .stream(
            request: request,
            connection: deployConnection,
            token: CancellationToken(),
          )
          .toList();

      final answer = deltas.map((d) => d.content ?? '').join();
      final reasoning = deltas.map((d) => d.reasoning ?? '').join();

      expect(answer, 'Salom, qanday yordam beray?');
      expect(reasoning, 'Foydalanuvchi salom dedi.');
      // The trace must never leak into the answer body.
      expect(answer.contains('Foydalanuvchi'), isFalse);
      expect(reasoning.contains('yordam'), isFalse);
    });

    test('ignores the empty final usage chunk', () async {
      final client = OpenAiCompatibleClient(
        client: MockClient.streaming((request, bodyStream) async {
          await bodyStream.bytesToString();
          return http.StreamedResponse(
            Stream.value(
              utf8.encode(
                'data: {"choices":[{"delta":{"content":"ok"}}]}\n\n'
                'data: {"choices":[],"usage":{"prompt_tokens":1,"completion_tokens":1}}\n\n'
                'data: [DONE]\n\n',
              ),
            ),
            200,
          );
        }),
      );

      final deltas = await client
          .stream(
            request: request,
            connection: deployConnection,
            token: CancellationToken(),
          )
          .toList();

      expect(deltas.where((d) => d.content != null).map((d) => d.content).join(), 'ok');
    });

    test('accepts reasoning under the alternate `reasoning` key', () {
      final client = OpenAiCompatibleClient();
      final delta = client.decodeEvent({
        'choices': [
          {
            'delta': {'reasoning': 'ichki fikr'},
          },
        ],
      });
      expect(delta?.reasoning, 'ichki fikr');
      expect(delta?.content, isNull);
    });
  });

  group('errors', () {
    test('405 maps to insufficient credit, not a generic failure', () async {
      final client = OpenAiCompatibleClient(
        client: MockClient.streaming((request, bodyStream) async {
          await bodyStream.bytesToString();
          return http.StreamedResponse(
            Stream.value(
              utf8.encode(
                '{"status_code":405,"message":"Your Organization is currently paused."}',
              ),
            ),
            405,
          );
        }),
      );

      await expectLater(
        client
            .stream(
              request: request,
              connection: deployConnection,
              token: CancellationToken(),
            )
            .toList(),
        throwsA(
          isA<AppFailure>()
              .having(
                (AppFailure f) => f.kind,
                'kind',
                FailureKind.insufficientCredit,
              )
              .having((AppFailure f) => f.statusCode, 'status', 405),
        ),
      );
    });

    test('401 and 429 keep their documented meanings', () {
      expect(failureForStatus(401).kind, FailureKind.unauthorized);
      expect(failureForStatus(429).kind, FailureKind.rateLimited);
      expect(failureForStatus(400).kind, FailureKind.unknown);
    });
  });

  group('reasoning effort serialization', () {
    test('omitting the effort leaves the request identical to stock OpenAI', () {
      final withoutEffort = jsonDecode(jsonEncode(request.toJson()));
      expect(withoutEffort.containsKey('reasoning_effort'), isFalse);
    });

    test('parses effort names from storage', () {
      expect(ReasoningEffort.fromWire('max'), ReasoningEffort.max);
      expect(ReasoningEffort.fromWire('none'), ReasoningEffort.none);
      expect(ReasoningEffort.fromWire('unknown'), isNull);
      expect(ReasoningEffort.fromWire(null), isNull);
    });
  });

  group('vision payloads', () {
    test('text-only messages serialize exactly as before', () {
      const message = ChatMessage(role: ChatRole.user, content: 'Salom');
      expect(message.toJson(), {'role': 'user', 'content': 'Salom'});
      expect(message.hasImages, isFalse);
    });

    test('images become content parts for OpenAI-compatible providers', () {
      const message = ChatMessage(
        role: ChatRole.user,
        content: 'Nima bu?',
        imageDataUrls: ['data:image/png;base64,QUJD'],
      );
      final json = message.toJson();
      final content = json['content'] as List;
      expect(content.first, {'type': 'text', 'text': 'Nima bu?'});
      expect(content.last, {
        'type': 'image_url',
        'image_url': {'url': 'data:image/png;base64,QUJD'},
      });
    });

    test('Anthropic turns use base64 image blocks', () {
      final client = AnthropicClient();
      final body = client.bodyFor(
        const CompletionRequest(
          model: 'claude-sonnet-4',
          messages: [
            ChatMessage(
              role: ChatRole.user,
              content: 'Izohla',
              imageDataUrls: ['data:image/jpeg;base64,WFla'],
            ),
          ],
        ),
        const ProviderConnection(
          id: 'a',
          kind: 'anthropic',
          baseUrl: 'https://api.anthropic.com/v1',
          apiKey: 'k',
        ),
      ) as Map<String, dynamic>;

      final turn = (body['messages'] as List).first as Map<String, dynamic>;
      final blocks = turn['content'] as List;
      final image = blocks.first as Map<String, dynamic>;
      expect(image['type'], 'image');
      expect((image['source'] as Map)['type'], 'base64');
      expect((image['source'] as Map)['media_type'], 'image/jpeg');
      expect((image['source'] as Map)['data'], 'WFla');
    });

    test('Gemini turns use inline_data parts', () {
      final client = GeminiClient();
      final body = client.bodyFor(
        const CompletionRequest(
          model: 'gemini-2.5-flash',
          messages: [
            ChatMessage(
              role: ChatRole.user,
              content: 'Izohla',
              imageDataUrls: ['data:image/png;base64,QUJD'],
            ),
          ],
        ),
        const ProviderConnection(
          id: 'g',
          kind: 'gemini',
          baseUrl: 'https://generativelanguage.googleapis.com/v1beta',
          apiKey: 'k',
        ),
      ) as Map<String, dynamic>;

      final turn = (body['contents'] as List).first as Map<String, dynamic>;
      final parts = turn['parts'] as List;
      final inline = parts.first as Map<String, dynamic>;
      expect((inline['inline_data'] as Map)['mime_type'], 'image/png');
      expect((inline['inline_data'] as Map)['data'], 'QUJD');
    });
  });
}