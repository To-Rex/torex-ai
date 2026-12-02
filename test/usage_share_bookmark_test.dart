import 'package:flutter_test/flutter_test.dart';

import 'package:torex_ai/features/chat/presentation/chat_providers.dart';
import 'package:torex_ai/features/providers/data/provider_clients.dart';
import 'package:torex_ai/features/providers/domain/provider_contract.dart';
import 'package:torex_ai/features/sharing/data/share_receiver.dart';

import 'support/test_harness.dart';

/// Token counts have to survive the wire in every dialect, and a share has to
/// become a sane prompt.
void main() {
  group('usage parsing', () {
    test('reads the OpenAI spelling', () {
      final usage = usageFrom({
        'usage': {'prompt_tokens': 120, 'completion_tokens': 45},
      });
      expect(usage.prompt, 120);
      expect(usage.completion, 45);
    });

    test('reads the Anthropic spelling', () {
      final usage = usageFrom({
        'usage': {'input_tokens': 300, 'output_tokens': 60},
      });
      expect(usage.prompt, 300);
      expect(usage.completion, 60);
    });

    test('reads the Gemini spelling', () {
      final usage = usageFrom({
        'usageMetadata': {
          'promptTokenCount': 800,
          'candidatesTokenCount': 120,
        },
      });
      expect(usage.prompt, 800);
      expect(usage.completion, 120);
    });

    test('a missing block is null, not zero', () {
      final usage = usageFrom({'choices': []});
      expect(usage.prompt, isNull);
      expect(usage.completion, isNull);
    });
  });

  group('usage reaches the stream', () {
    test('an OpenAI chunk with content and usage carries both', () {
      final client = OpenAiCompatibleClient();
      final delta = client.decodeEvent({
        'choices': [
          {
            'delta': {'content': 'Salom'},
          },
        ],
        'usage': {'prompt_tokens': 42, 'completion_tokens': 7},
      });

      expect(delta?.content, 'Salom');
      expect(delta?.promptTokens, 42);
      expect(delta?.completionTokens, 7);
    });

    test('a usage-only chunk still produces a delta', () {
      final client = OpenAiCompatibleClient();
      final delta = client.decodeEvent({
        'choices': [],
        'usage': {'prompt_tokens': 10, 'completion_tokens': 2},
      });

      expect(delta, isNotNull);
      expect(delta!.promptTokens, 10);
      expect(delta.content, isNull);
    });

    test('Gemini metadata is attached to the text chunk', () {
      final client = GeminiClient();
      final delta = client.decodeEvent({
        'candidates': [
          {
            'content': {
              'parts': [
                {'text': 'Javob'},
              ],
            },
          },
        ],
        'usageMetadata': {
          'promptTokenCount': 50,
          'candidatesTokenCount': 9,
        },
      });

      expect(delta?.content, 'Javob');
      expect(delta?.promptTokens, 50);
      expect(delta?.completionTokens, 9);
    });
  });

  group('shared content', () {
    test('text-only share is a prompt, not a file', () {
      const content = SharedContent(text: '  https://example.com  ');
      expect(content.hasText, isTrue);
      expect(content.hasFiles, isFalse);
      expect(content.summary, 'https://example.com');
    });

    test('an empty share is ignored', () {
      const content = SharedContent();
      expect(content.isEmpty, isTrue);
    });

    test('a file share reports the file name in the summary', () {
      const content = SharedContent(files: ['/tmp/photo.png']);
      expect(content.hasText, isFalse);
      expect(content.hasFiles, isTrue);
      expect(content.summary, 'photo.png');
    });
  });

  group('bookmarks persist', () {
    test('starring survives a re-read and is reversible', () async {
      final harness = await TestHarness.create(seedChats: true);
      addTearDown(harness.dispose);

      final repo = harness.container.read(_repoProvider);
      final messages = await repo.messages('chat-1');
      final target = messages.last;

      await repo.setBookmarked(target.id, true);
      var saved = await repo.bookmarks();
      expect(saved.map((e) => e.$1.id), contains(target.id));

      await repo.setBookmarked(target.id, false);
      saved = await repo.bookmarks();
      expect(saved.map((e) => e.$1.id), isNot(contains(target.id)));
    });

    test('a bookmark keeps the conversation it belongs to', () async {
      final harness = await TestHarness.create(seedChats: true);
      addTearDown(harness.dispose);

      final repo = harness.container.read(_repoProvider);
      final messages = await repo.messages('chat-1');
      await repo.setBookmarked(messages.last.id, true);

      final saved = await repo.bookmarks();
      expect(saved.first.$2, isNotEmpty);
    });
  });

  group('token bookkeeping', () {
    test('prompt and completion tokens are stored separately', () async {
      final harness = await TestHarness.create(seedChats: true);
      addTearDown(harness.dispose);

      final repo = harness.container.read(_repoProvider);
      final messages = await repo.messages('chat-1');
      final id = messages.last.id;

      await repo.setMessageContent(
        id,
        messages.last.content,
        tokenCount: 30,
        promptTokens: 100,
        completionTokens: 30,
      );

      final reloaded = (await repo.messages('chat-1')).last;
      expect(reloaded.promptTokens, 100);
      expect(reloaded.completionTokens, 30);
    });
  });
}

/// The repository provider, aliased so the tests read like prose.
final _repoProvider = chatRepositoryProvider;
