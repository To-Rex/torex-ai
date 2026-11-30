# Adding a provider

Three cases, in increasing order of effort.

## 1. A new OpenAI-compatible service

No code needed. In **Settings → AI providers → +**:

| Field | Example |
| --- | --- |
| Name | Together AI |
| Type | OpenAI compatible |
| Base URL | `https://api.together.xyz/v1` |
| API key | your key |
| Models | `meta-llama/Llama-3.3-70B-Instruct-Turbo` |

The app appends `/chat/completions` to the base URL and speaks the standard
`choices[0].delta.content` dialect. Test with **Test connection** before saving.

If it needs special headers (an `HTTP-Referer`, an organisation id, an Azure
`api-key` header), add them under **Custom headers**.

## 1b. A reasoning model

Reasoning models stream a private chain of thought. Declare it so the UI can
show the collapsible block and offer effort levels:

```dart
ProviderModel(
  id: 'deepseek-ai/deepseek-v4.1-flash-1017',
  label: 'DeepSeek V4.1 Flash 1017',
  reasoning: true,
  reasoningEfforts: [
    ReasoningEffort.none,
    ReasoningEffort.low,
    ReasoningEffort.high,
    ReasoningEffort.max,
  ],
)
```

If the endpoint is OpenAI-compatible, that is all: `OpenAiCompatibleClient`
already reads `reasoning_content` (and the alternate `reasoning` key) and the
request forwards `reasoning_effort` when a level is configured. A provider whose
dialect differs should set `StreamDelta.reasoning` from its own decoder.

## 2. A built-in preset

Presets appear out of the box on first launch.

1. Add a `ProviderConfig` constant in
   `lib/features/providers/domain/provider_models.dart` inside
   `ProviderPresets`, then register it in `ProviderPresets.all`.
2. That is enough: `ProviderRepository.seedDefaults()` inserts every preset
   that is not already present. Existing rows are never overwritten, so user
   edits survive the upgrade.

```dart
static const together = ProviderConfig(
  id: 'together',
  name: 'Together AI',
  kind: ProviderKind.openai,
  baseUrl: 'https://api.together.xyz/v1',
  builtIn: true,
  models: [
    ProviderModel(id: 'meta-llama/Llama-3.3-70B-Instruct-Turbo'),
  ],
);
```

## 3. A new API dialect

When the wire format is not OpenAI's, implement a client.

1. Subclass `BaseHttpProvider` in
   `lib/features/providers/data/provider_clients.dart`.
2. Implement five members:

```dart
class CohereClient extends BaseHttpProvider {
  @override
  String get kind => 'cohere';

  @override
  String get completionPath => '/v2/chat';

  @override
  Uri buildUri(ProviderConnection c, String path, [Map<String, String>? q]) =>
      Uri.parse('${normalizeBase(c.baseUrl, keepVersion: true)}$path');

  @override
  Map<String, String> buildHeaders(ProviderConnection c) => {
    'Content-Type': 'application/json',
    'Authorization': 'Bearer ${c.apiKey}',
    ...c.headers,
  };

  @override
  Object bodyFor(CompletionRequest r, ProviderConnection c) => {
    'model': r.model,
    'messages': r.messages.map((m) => m.toJson()).toList(),
    'stream': r.stream,
  };

  @override
  StreamDelta? decodeEvent(Map<String, dynamic> json) {
    // Return the incremental text in this event, or null to ignore it.
    final type = json['type'];
    if (type == 'content-delta') {
      return StreamDelta(
        content: json['delta']?['message']?['content']?['text'] as String?,
      );
    }
    return null;
  }
}
```

`BaseHttpProvider` already handles:

- opening the streamed request with the provider timeout,
- incremental UTF-8 decoding and SSE line buffering,
- racing each read against the cancellation token (stop releases the socket),
- falling back to a buffered JSON document for non-streaming gateways,
- mapping status codes, socket errors, timeouts and in-band `error` objects to
  `AppFailure`.

3. Add a `ProviderKind` value and map it in `ProviderClientFactory.create`.
4. Add the dialect to the **Type** chips in `provider_editor_screen.dart` with a
   localized label in all three ARBs.

### Testing

Use `MockClient.streaming` from `package:http/testing.dart` — see
`test/data/streaming_test.dart` for the pattern. Assert on:

- the request path, headers and body,
- the concatenated deltas,
- the failure kind for a 4xx/5xx response,
- that cancelling closes the stream early.
