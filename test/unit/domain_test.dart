import 'package:flutter_test/flutter_test.dart';
import 'package:torex_ai/core/errors/failure.dart';
import 'package:torex_ai/core/theme/palette.dart';
import 'package:torex_ai/core/utils/text_utils.dart';
import 'package:torex_ai/features/chat/domain/chat_models.dart';
import 'package:torex_ai/features/chat/presentation/chat_providers.dart';
import 'package:torex_ai/features/providers/data/provider_clients.dart';
import 'package:torex_ai/features/providers/domain/provider_models.dart';
import 'package:torex_ai/features/settings/domain/app_settings.dart';

void main() {
  group('SseParser', () {
    test('decodes data lines and skips [DONE]', () {
      final parser = SseParser();
      parser.addChunk('data: {"choices":[{"delta":{"content":"Sal"}}]}\n\n');
      parser.addChunk('data: {"choices":[{"delta":{"content":"om"}}]}\n\n');
      parser.addChunk('data: [DONE]\n\n');

      final events = parser.drain();
      expect(events, hasLength(2));
      expect(events.first['choices'], isA<List>());
    });

    test('keeps a partial line across chunks', () {
      final parser = SseParser();
      parser.addChunk('data: {"choices":[{"del');
      expect(parser.drain(), isEmpty);
      parser.addChunk('ta":{"content":"hi"}}]}\n');
      expect(parser.drain(), hasLength(1));
    });

    test('ignores keep-alive comments and malformed json', () {
      final parser = SseParser();
      parser.addChunk(': ping\n\n');
      parser.addChunk('data: {broken\n\n');
      expect(parser.drain(), isEmpty);
    });
  });

  group('OpenAI-compatible decoding', () {
    final client = OpenAiCompatibleClient();

    test('emits content deltas', () {
      final delta = client.decodeEvent({
        'model': 'gpt-4o',
        'choices': [
          {
            'delta': {'content': 'Salom'},
          },
        ],
      });
      expect(delta?.content, 'Salom');
      expect(delta?.model, 'gpt-4o');
    });

    test('returns null for role-only chunks', () {
      final delta = client.decodeEvent({
        'choices': [
          {
            'delta': {'role': 'assistant'},
          },
        ],
      });
      expect(delta, isNull);
    });

    test('raises a failure for in-band errors', () {
      expect(
        () => client.decodeEvent({
          'error': {'message': 'quota exceeded'},
        }),
        throwsA(isA<AppFailure>()),
      );
    });
  });

  group('Anthropic decoding', () {
    final client = AnthropicClient();

    test('reads content_block_delta text', () {
      final delta = client.decodeEvent({
        'type': 'content_block_delta',
        'delta': {'type': 'text_delta', 'text': 'Salom'},
      });
      expect(delta?.content, 'Salom');
    });

    test('ignores ping events', () {
      expect(client.decodeEvent({'type': 'ping'}), isNull);
    });
  });

  group('Gemini decoding', () {
    final client = GeminiClient();

    test('joins parts into one delta', () {
      final delta = client.decodeEvent({
        'candidates': [
          {
            'content': {
              'parts': [
                {'text': 'Sa'},
                {'text': 'lom'},
              ],
            },
          },
        ],
      });
      expect(delta?.content, 'Salom');
    });
  });

  group('normalizeBase', () {
    test('adds https and strips only the trailing slash', () {
      expect(
        normalizeBase('api.example.com/v1/'),
        'https://api.example.com/v1',
      );
    });

    test('preserves a multi-segment version path', () {
      expect(
        normalizeBase('https://api-cdn.deploy.com/api/v1'),
        'https://api-cdn.deploy.com/api/v1',
      );
    });

    test('throws for an empty base url', () {
      expect(() => normalizeBase('  '), throwsA(isA<AppFailure>()));
    });
  });

  group('joinUrl', () {
    test('appends the path under the provider prefix', () {
      expect(
        joinUrl('https://api-cdn.deploy.com/api/v1', '/chat/completions'),
        'https://api-cdn.deploy.com/api/v1/chat/completions',
      );
    });

    test('works for plain OpenAI bases', () {
      expect(
        joinUrl('https://api.openai.com/v1', '/chat/completions'),
        'https://api.openai.com/v1/chat/completions',
      );
    });

    test('tolerates a missing leading slash and trailing slashes', () {
      expect(
        joinUrl('https://api.x.ai/v1/', 'chat/completions'),
        'https://api.x.ai/v1/chat/completions',
      );
    });

    test('keeps self-hosted gateway prefixes intact', () {
      expect(
        joinUrl('http://192.168.1.10:8080/llm/v2', '/chat/completions'),
        'http://192.168.1.10:8080/llm/v2/chat/completions',
      );
    });
  });

  group('AppSettings serialization', () {
    test('round-trips every persisted value', () {
      const settings = AppSettings(
        themeMode: AppThemeMode.night,
        accent: AppAccent.emerald,
        languageCode: 'ru',
        textSize: TextSizePreference.large,
        haptics: false,
        showTimestamps: true,
        sendOnEnter: true,
        streaming: false,
        temperature: 1.4,
        maxTokens: 4096,
        systemPrompt: 'Qisqa javob ber.',
        defaultProviderId: 'openai',
        defaultModelId: 'gpt-4o',
        onboardingCompleted: true,
        recentSearches: ['flutter', 'dart'],
      );

      final restored = AppSettings.fromMap(settings.toMap());
      expect(restored.themeMode, AppThemeMode.night);
      expect(restored.accent, AppAccent.emerald);
      expect(restored.languageCode, 'ru');
      expect(restored.textSize, TextSizePreference.large);
      expect(restored.haptics, isFalse);
      expect(restored.showTimestamps, isTrue);
      expect(restored.sendOnEnter, isTrue);
      expect(restored.streaming, isFalse);
      expect(restored.temperature, closeTo(1.4, 0.001));
      expect(restored.maxTokens, 4096);
      expect(restored.systemPrompt, 'Qisqa javob ber.');
      expect(restored.defaultModelId, 'gpt-4o');
      expect(restored.onboardingCompleted, isTrue);
      expect(restored.recentSearches, ['flutter', 'dart']);
    });

    test('falls back to safe defaults for unknown values', () {
      final restored = AppSettings.fromMap({
        'themeMode': '??',
        'accent': 'nope',
        'language': 'de',
        'temperature': 'not-a-number',
      });
      expect(restored.themeMode, AppThemeMode.system);
      expect(restored.accent, AppAccent.saffron);
      expect(restored.languageCode, 'uz');
      expect(restored.temperature, 0.7);
    });

    test('clamps temperature into the supported range', () {
      final restored = AppSettings.fromMap({'temperature': '9.9'});
      expect(restored.temperature, lessThanOrEqualTo(2));
    });
  });

  group('Failure mapping', () {
    test('maps status codes to kinds', () {
      expect(AppFailure.fromStatus(401).kind, FailureKind.unauthorized);
      expect(AppFailure.fromStatus(403).kind, FailureKind.forbidden);
      expect(AppFailure.fromStatus(404).kind, FailureKind.modelNotFound);
      expect(AppFailure.fromStatus(429).kind, FailureKind.rateLimited);
      expect(AppFailure.fromStatus(503).kind, FailureKind.server);
    });

    test('marks transient failures as retryable', () {
      expect(AppFailure.fromStatus(500).isRetryable, isTrue);
      expect(AppFailure.fromStatus(401).isRetryable, isFalse);
    });

    test('detects socket errors', () {
      final failure = Exception('SocketException: Failed host lookup')
          .toFailure();
      expect(failure.kind, FailureKind.network);
    });
  });

  group('Text helpers', () {
    test('derives a short chat title', () {
      final title = deriveChatTitle(
        '## Iltimos, quyidagi kodni **tushuntirib** ber:\n\n```dart\nx;\n```',
      );
      expect(title.startsWith('Iltimos'), isTrue);
      expect(title.contains('**'), isFalse);
      expect(title.length, lessThanOrEqualTo(64));
    });

    test('builds initials from a name', () {
      expect(initialsOf('Torex AI'), 'TA');
      expect(initialsOf('  '), '?');
    });

    test('estimates tokens for empty and non-empty text', () {
      expect(estimateTokens(''), 0);
      expect(estimateTokens('Salom dunyo'), greaterThan(0));
    });
  });

  group('Chat grouping', () {
    final now = DateTime(2026, 5, 12, 15, 30);

    ChatSummary chat(
      String id,
      DateTime at, {
      bool pinned = false,
      bool archived = false,
    }) {
      return ChatSummary(
        id: id,
        title: id,
        providerId: 'openai',
        modelId: 'gpt-4o',
        pinned: pinned,
        archived: archived,
        updatedAt: at,
        lastMessageAt: at,
      );
    }

    test('splits into pinned, today, yesterday and older', () {
      final groups = groupChats([
        chat('pinned', now.subtract(const Duration(days: 9)), pinned: true),
        chat('today', now.subtract(const Duration(minutes: 5))),
        chat('yesterday', now.subtract(const Duration(hours: 26))),
        chat('older', now.subtract(const Duration(days: 12))),
      ], now);

      expect(groups.pinned.map((c) => c.id), ['pinned']);
      expect(groups.today.map((c) => c.id), ['today']);
      expect(groups.yesterday.map((c) => c.id), ['yesterday']);
      expect(groups.previous.map((c) => c.id), ['older']);
      expect(groups.isEmpty, isFalse);
    });

    test('reports emptiness', () {
      expect(groupChats(const [], now).isEmpty, isTrue);
    });
  });
}
