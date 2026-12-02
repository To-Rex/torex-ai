import 'dart:convert';
import '../../../core/errors/failure.dart';
import 'provider_contract.dart';

/// Transport families understood by the app.
///
/// [deploy] is a first-class OpenAI-compatible endpoint: it is kept separate
/// only so the model catalogue and reasoning options can be preset, while the
/// wire protocol is shared with [openai].
enum ProviderKind {
  openai('openai'),
  deploy('deploy'),
  anthropic('anthropic'),
  gemini('gemini'),
  custom('custom');

  const ProviderKind(this.wire);
  final String wire;

  bool get isOpenAiCompatible => switch (this) {
    ProviderKind.openai || ProviderKind.deploy || ProviderKind.custom => true,
    _ => false,
  };

  static ProviderKind fromWire(String? wire) =>
      ProviderKind.values.firstWhere(
        (k) => k.wire == wire,
        orElse: () => ProviderKind.openai,
      );
}

/// How much internal reasoning a model may spend before answering.
///
/// Only providers that advertise it (Deploy, and any custom endpoint that
/// forwards `reasoning_effort`) receive the parameter, so standard OpenAI
/// requests stay byte-for-byte the same.
enum ReasoningEffort {
  none('none'),
  low('low'),
  medium('medium'),
  high('high'),
  max('max');

  const ReasoningEffort(this.wire);
  final String wire;

  static ReasoningEffort? fromWire(String? wire) => wire == null
      ? null
      : ReasoningEffort.values
            .where((e) => e.wire == wire)
            .firstOrNull;
}

/// A model offered by a provider.
class ProviderModel {
  const ProviderModel({
    required this.id,
    this.label,
    this.reasoning = false,
    this.reasoningEfforts = const [],
    this.serverSearch = false,
    this.pricingJson,
  });

  final String id;
  final String? label;

  /// Whether the provider can stream `reasoning_content` for this model.
  final bool reasoning;

  /// Effort levels the provider documents for this model, in display order.
  final List<ReasoningEffort> reasoningEfforts;

  /// The provider can run a web search itself and return citations.
  final bool serverSearch;

  /// USD per million tokens as `{"in":x,"out":y}`. Null when the price is
  /// unknown, which is different from free.
  final String? pricingJson;

  String get displayName => (label?.trim().isNotEmpty ?? false) ? label! : id;

  Map<String, dynamic> toJson() => {
    'id': id,
    if (label != null) 'label': label,
    if (reasoning) 'reasoning': true,
    if (reasoningEfforts.isNotEmpty)
      'reasoningEfforts': reasoningEfforts.map((e) => e.wire).toList(),
    if (serverSearch) 'serverSearch': true,
    if (pricingJson != null) 'pricingJson': pricingJson,
  };

  static ProviderModel fromJson(Object? json) {
    if (json is String) return ProviderModel(id: json);
    if (json is Map) {
      final efforts = (json['reasoningEfforts'] as List? ?? [])
          .map((e) => ReasoningEffort.fromWire(e?.toString()))
          .whereType<ReasoningEffort>()
          .toList();
      return ProviderModel(
        id: (json['id'] ?? '').toString(),
        label: json['label']?.toString(),
        reasoning: json['reasoning'] == true || efforts.isNotEmpty,
        reasoningEfforts: efforts,
        serverSearch: json['serverSearch'] == true,
        pricingJson: json['pricingJson']?.toString(),
      );
    }
    return const ProviderModel(id: '');
  }
}

/// A provider definition as known to the domain. Credentials live separately in
/// secure storage and are never part of this object.
class ProviderConfig {
  const ProviderConfig({
    required this.id,
    required this.name,
    required this.kind,
    required this.baseUrl,
    required this.models,
    this.headers = const {},
    this.enabled = true,
    this.builtIn = false,
    this.timeoutSeconds = 90,
    this.reasoningEffort,
    this.createdAt,
  });

  final String id;
  final String name;
  final ProviderKind kind;
  final String baseUrl;
  final List<ProviderModel> models;
  final Map<String, String> headers;
  final bool enabled;
  final bool builtIn;
  final int timeoutSeconds;

  /// Preferred thinking level to forward with every request, when supported.
  final ReasoningEffort? reasoningEffort;

  final DateTime? createdAt;

  bool get supportsReasoning =>
      kind == ProviderKind.deploy ||
      kind == ProviderKind.custom ||
      models.any((m) => m.reasoning);

  ProviderConfig copyWith({
    String? name,
    ProviderKind? kind,
    String? baseUrl,
    List<ProviderModel>? models,
    Map<String, String>? headers,
    bool? enabled,
    int? timeoutSeconds,
    ReasoningEffort? reasoningEffort,
    bool clearReasoningEffort = false,
  }) {
    return ProviderConfig(
      id: id,
      name: name ?? this.name,
      kind: kind ?? this.kind,
      baseUrl: baseUrl ?? this.baseUrl,
      models: models ?? this.models,
      headers: headers ?? this.headers,
      enabled: enabled ?? this.enabled,
      builtIn: builtIn,
      timeoutSeconds: timeoutSeconds ?? this.timeoutSeconds,
      reasoningEffort: clearReasoningEffort
          ? null
          : (reasoningEffort ?? this.reasoningEffort),
      createdAt: createdAt,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'kind': kind.wire,
    'baseUrl': baseUrl,
    'models': models.map((m) => m.toJson()).toList(),
    'headers': headers,
    'enabled': enabled,
    'builtIn': builtIn,
    'timeoutSeconds': timeoutSeconds,
    if (reasoningEffort != null) 'reasoningEffort': reasoningEffort!.wire,
  };

  factory ProviderConfig.fromJson(Map<String, dynamic> json) => ProviderConfig(
    id: json['id'] as String,
    name: json['name'] as String,
    kind: ProviderKind.fromWire(json['kind'] as String?),
    baseUrl: json['baseUrl'] as String? ?? '',
    models: (json['models'] as List? ?? [])
        .map(ProviderModel.fromJson)
        .where((m) => m.id.isNotEmpty)
        .toList(),
    headers: (json['headers'] as Map?)?.map(
          (k, v) => MapEntry(k.toString(), v.toString()),
        ) ??
        const {},
    enabled: json['enabled'] as bool? ?? true,
    builtIn: json['builtIn'] as bool? ?? false,
    timeoutSeconds: (json['timeoutSeconds'] as num?)?.toInt() ?? 90,
    reasoningEffort: ReasoningEffort.fromWire(
      json['reasoningEffort']?.toString(),
    ),
  );

  /// Self-hosted servers (Ollama, LM Studio, llama.cpp, vLLM) usually accept
  /// requests without credentials, so a key is optional for loopback hosts.
  bool get allowsKeylessRequests {
    final uri = Uri.tryParse(
      baseUrl.trim().startsWith('http')
          ? baseUrl.trim()
          : 'https://${baseUrl.trim()}',
    );
    final host = uri?.host.toLowerCase() ?? '';
    return host == 'localhost' ||
        host == '127.0.0.1' ||
        host == '0.0.0.0' ||
        host == '::1' ||
        host.endsWith('.local') ||
        host.startsWith('192.168.') ||
        host.startsWith('10.');
  }

  ProviderConnection connection({
    required String apiKey,
    required bool hasKey,
  }) {
    return ProviderConnection(
      id: id,
      kind: kind.wire,
      baseUrl: baseUrl,
      apiKey: hasKey ? apiKey : null,
      headers: headers,
      timeout: Duration(seconds: timeoutSeconds),
    );
  }
}

/// DeepSeek V4.1 Flash on Deploy reasons by default, so every effort level is
/// offered up to `max`.
const _deepseekEfforts = [
  ReasoningEffort.none,
  ReasoningEffort.low,
  ReasoningEffort.high,
  ReasoningEffort.max,
];

/// GLM on Deploy cannot disable thinking, so `none` is not offered.
const _glmEfforts = [
  ReasoningEffort.low,
  ReasoningEffort.high,
  ReasoningEffort.max,
];

/// Factory defaults for the providers that ship with the app. Models are
/// seeded but can be freely edited or extended by the user.
abstract final class ProviderPresets {
  /// Published list prices, per model, used as a starting point so the cost
  /// view means something before the user types anything. They are not a
  /// promise -- every plan, region and discount differs -- and the editor lets
  /// any of them be changed or cleared. No entry means "unknown", which shows
  /// tokens only rather than pretending the model is free.
  static const openai = ProviderConfig(
    id: 'openai',
    name: 'OpenAI',
    kind: ProviderKind.openai,
    baseUrl: 'https://api.openai.com/v1',
    builtIn: true,
    models: [
      ProviderModel(id: 'gpt-4o', pricingJson: '{"in":2.5,"out":10}'),
      ProviderModel(id: 'gpt-4o-mini', pricingJson: '{"in":0.15,"out":0.6}'),
      ProviderModel(id: 'gpt-4.1', pricingJson: '{"in":2,"out":8}'),
      ProviderModel(id: 'gpt-4.1-mini', pricingJson: '{"in":0.4,"out":1.6}'),
      ProviderModel(id: 'o4-mini', pricingJson: '{"in":1.1,"out":4.4}'),
    ],
  );

  /// Deploy hosts open-source frontier models behind an OpenAI-compatible API.
  /// The CDN endpoint keeps latency low outside the US.
  static const deploy = ProviderConfig(
    id: 'deploy',
    name: 'Deploy',
    kind: ProviderKind.deploy,
    baseUrl: 'https://api-cdn.deploy.com/api/v1',
    builtIn: true,
    reasoningEffort: ReasoningEffort.high,
    models: [
      ProviderModel(
        id: 'deepseek-ai/deepseek-v4.1-flash-1017',
        label: 'DeepSeek V4.1 Flash 1017',
        reasoning: true,
        reasoningEfforts: _deepseekEfforts,
        pricingJson: '{"in":0.28,"out":0.42}',
      ),
      ProviderModel(
        id: 'deepseek-ai/deepseek-v4.1-flash',
        label: 'DeepSeek V4.1 Flash',
        reasoning: true,
        reasoningEfforts: _deepseekEfforts,
        pricingJson: '{"in":0.28,"out":0.42}',
      ),
      ProviderModel(
        id: 'zai-org/glm-5.3-flash',
        label: 'Z.AI GLM 5.3 Flash',
        reasoning: true,
        reasoningEfforts: _glmEfforts,
        pricingJson: '{"in":0.2,"out":1.0}',
      ),
    ],
  );

  static const anthropic = ProviderConfig(
    id: 'anthropic',
    name: 'Anthropic Claude',
    kind: ProviderKind.anthropic,
    baseUrl: 'https://api.anthropic.com/v1',
    builtIn: true,
    models: [
      ProviderModel(id: 'claude-sonnet-4-20250514'),
      ProviderModel(id: 'claude-3-7-sonnet-latest'),
      ProviderModel(id: 'claude-3-5-haiku-latest'),
    ],
  );

  static const gemini = ProviderConfig(
    id: 'gemini',
    name: 'Google Gemini',
    kind: ProviderKind.gemini,
    baseUrl: 'https://generativelanguage.googleapis.com/v1beta',
    builtIn: true,
    models: [
      ProviderModel(id: 'gemini-2.5-pro'),
      ProviderModel(id: 'gemini-2.5-flash'),
      ProviderModel(id: 'gemini-2.0-flash'),
    ],
  );

  static const deepseek = ProviderConfig(
    id: 'deepseek',
    name: 'DeepSeek',
    kind: ProviderKind.openai,
    baseUrl: 'https://api.deepseek.com/v1',
    builtIn: true,
    models: [
      ProviderModel(id: 'deepseek-chat'),
      ProviderModel(id: 'deepseek-reasoner'),
    ],
  );

  static const grok = ProviderConfig(
    id: 'grok',
    name: 'xAI Grok',
    kind: ProviderKind.openai,
    baseUrl: 'https://api.x.ai/v1',
    builtIn: true,
    models: [
      ProviderModel(id: 'grok-3'),
      ProviderModel(id: 'grok-3-mini'),
      ProviderModel(id: 'grok-2-1212'),
    ],
  );

  static const mistral = ProviderConfig(
    id: 'mistral',
    name: 'Mistral AI',
    kind: ProviderKind.openai,
    baseUrl: 'https://api.mistral.ai/v1',
    builtIn: true,
    models: [
      ProviderModel(id: 'mistral-large-latest'),
      ProviderModel(id: 'mistral-small-latest'),
    ],
  );

  static const openrouter = ProviderConfig(
    id: 'openrouter',
    name: 'OpenRouter',
    kind: ProviderKind.openai,
    baseUrl: 'https://openrouter.ai/api/v1',
    builtIn: true,
    headers: {'HTTP-Referer': 'https://torex.ai', 'X-Title': 'Torex AI'},
    models: [
      ProviderModel(id: 'openai/gpt-4o-mini'),
      ProviderModel(id: 'anthropic/claude-sonnet-4'),
      ProviderModel(id: 'google/gemini-2.5-flash'),
    ],
  );

  static const List<ProviderConfig> all = [
    openai,
    deploy,
    anthropic,
    gemini,
    deepseek,
    grok,
    mistral,
    openrouter,
  ];

  static ProviderConfig? byId(String id) {
    for (final p in all) {
      if (p.id == id) return p;
    }
    return null;
  }

  /// A blank custom provider template for the editor.
  static ProviderConfig custom({String id = ''}) => ProviderConfig(
    id: id,
    name: '',
    kind: ProviderKind.custom,
    baseUrl: '',
    models: const [],
  );
}

/// Parses an SSE-ish stream of `data: {...}` lines into JSON objects.
///
/// Events are collected and handed back by [drain], which keeps the parsing
/// logic testable without any networking.
class SseParser {
  SseParser();

  final _buffer = StringBuffer();
  final _events = <Map<String, dynamic>>[];

  void addChunk(String chunk) {
    _buffer.write(chunk);
    final lines = _buffer.toString().split('\n');
    _buffer
      ..clear()
      ..write(lines.removeLast());
    for (final line in lines) {
      consumeLine(line);
    }
  }

  void consumeLine(String line) {
    final trimmed = line.trim();
    if (trimmed.isEmpty || !trimmed.startsWith('data:')) return;
    final payload = trimmed.substring(5).trim();
    if (payload.isEmpty || payload == '[DONE]') return;
    try {
      final decoded = jsonDecode(payload);
      if (decoded is Map<String, dynamic>) _events.add(decoded);
    } on FormatException {
      // Ignore malformed keep-alive fragments.
    }
  }

  /// Returns and clears every event decoded so far.
  List<Map<String, dynamic>> drain() {
    if (_events.isEmpty) return const [];
    final out = List<Map<String, dynamic>>.from(_events);
    _events.clear();
    return out;
  }

  /// Handles gateway responses that are a bare JSON array of chunks.
  void addJsonDocument(Object decoded) {
    if (decoded is List) {
      for (final item in decoded) {
        if (item is Map<String, dynamic>) _events.add(item);
      }
    } else if (decoded is Map<String, dynamic>) {
      _events.add(decoded);
    }
  }

  /// Some providers send a single JSON document instead of SSE.
  Map<String, dynamic>? tryWholeJson() {
    final raw = _buffer.toString().trim();
    if (raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) return decoded;
      if (decoded is List) {
        addJsonDocument(decoded);
        return const {'__drained__': true};
      }
      return null;
    } on FormatException {
      return null;
    }
  }
}

String describeFailureBody(Object? body) {
  if (body == null) return '';
  final text = body.toString();
  try {
    final decoded = jsonDecode(text);
    if (decoded is Map) {
      final err = decoded['error'];
      if (err is Map && err['message'] != null) {
        return err['message'].toString();
      }
      if (decoded['message'] != null) return decoded['message'].toString();
    }
  } on FormatException {
    // Not JSON — fall through to the raw text.
  }
  return text.length > 300 ? '${text.substring(0, 300)}…' : text;
}

AppFailure failureForStatus(int status, {String? body}) {
  // Deploy pauses an organisation with an empty balance using 405 (RFC-compliant
  // for an unsupported method, but here it means billing, not routing).
  if (status == 405) {
    return AppFailure(
      FailureKind.insufficientCredit,
      statusCode: status,
      message: describeFailureBody(body),
    );
  }
  return AppFailure.fromStatus(status, body: describeFailureBody(body));
}
