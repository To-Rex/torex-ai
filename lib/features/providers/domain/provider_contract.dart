import 'dart:async';

/// A single incremental chunk emitted while a reply streams in.
///
/// [reasoning] carries a model's private chain of thought (Deploy and other
/// OpenAI-compatible gateways stream it as `reasoning_content`). It is shown in
/// a separate, collapsed block and never merged into the answer body.
class StreamDelta {
  const StreamDelta({
    this.content,
    this.reasoning,
    this.model,
    this.done = false,
  });

  final String? content;
  final String? reasoning;
  final String? model;
  final bool done;
}

/// Raised when the user (or the app) aborts an in-flight generation.
class GenerationCancelled implements Exception {
  const GenerationCancelled();
  @override
  String toString() => 'GenerationCancelled';
}

class ChatMessage {
  const ChatMessage({
    required this.role,
    required this.content,
    this.name,
  });

  final ChatRole role;
  final String content;
  final String? name;

  Map<String, dynamic> toJson() => {
    'role': role.wire,
    if (content.isNotEmpty) 'content': content,
    if (name != null) 'name': name,
  };
}

enum ChatRole {
  system('system'),
  user('user'),
  assistant('assistant');

  const ChatRole(this.wire);
  final String wire;

  static ChatRole fromWire(String? wire) => switch (wire) {
    'system' => ChatRole.system,
    'assistant' => ChatRole.assistant,
    _ => ChatRole.user,
  };
}

/// Everything a provider needs to produce a reply.
class CompletionRequest {
  const CompletionRequest({
    required this.model,
    required this.messages,
    this.temperature,
    this.maxTokens,
    this.stream = true,
    this.reasoningEffort,
  });

  final String model;
  final List<ChatMessage> messages;
  final double? temperature;
  final int? maxTokens;
  final bool stream;

  /// Forwarded as `reasoning_effort` when the provider supports it.
  final String? reasoningEffort;

  Map<String, dynamic> toJson({String? system}) {
    return {
      'model': model,
      'messages': [
        if (system != null && system.trim().isNotEmpty)
          {'role': 'system', 'content': system.trim()},
        ...messages.map((m) => m.toJson()),
      ],
      if (temperature != null) 'temperature': temperature,
      if (maxTokens != null) 'max_tokens': maxTokens,
      if (reasoningEffort != null) 'reasoning_effort': reasoningEffort,
      'stream': stream,
    };
  }
}

/// Abstract transport every AI provider implements.
///
/// Implementations must be stateless apart from their resolved config and must
/// surface localized-agnostic [AppFailure]s instead of raw exceptions.
abstract class AiProviderClient {
  String get kind;

  Stream<StreamDelta> stream({
    required CompletionRequest request,
    required ProviderConnection connection,
    required CancellationToken token,
  });

  /// Lightweight request used by "test connection".
  Future<void> ping({
    required ProviderConnection connection,
    required CancellationToken token,
  });
}

/// Immutable resolved credentials/config handed to a client per request.
class ProviderConnection {
  const ProviderConnection({
    required this.id,
    required this.kind,
    required this.baseUrl,
    required this.apiKey,
    this.headers = const {},
    this.timeout = const Duration(seconds: 90),
  });

  final String id;
  final String kind;
  final String baseUrl;
  final String? apiKey;
  final Map<String, String> headers;
  final Duration timeout;
}

/// Cooperative cancellation for streams and HTTP requests.
class CancellationToken {
  bool _cancelled = false;
  final _controller = StreamController<void>.broadcast();
  Completer<void>? _abort;

  bool get isCancelled => _cancelled;
  Stream<void> get onCancel => _controller.stream;

  void cancel() {
    if (_cancelled) return;
    _cancelled = true;
    _controller.add(null);
    _abort?.complete();
  }

  /// Completes when the token is cancelled; used by HTTP clients.
  Future<void> get future {
    if (_cancelled) return Future.value();
    return (_abort ??= Completer<void>()).future;
  }

  void dispose() {
    _controller.close();
  }
}
