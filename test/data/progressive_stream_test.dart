import 'dart:async';
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:torex_ai/features/providers/data/provider_clients.dart';
import 'package:torex_ai/features/providers/domain/provider_contract.dart';



/// End-to-end proof that a streamed answer arrives progressively: the first
/// delta must be observed before the server closes the body.
void main() {
  test('deltas are delivered while the response is still open', () async {
    final gate = Completer<void>();
    var released = false;

    final client = OpenAiCompatibleClient(
      client: MockClient.streaming((request, bodyStream) async {
        await bodyStream.bytesToString();
        final controller = StreamController<List<int>>();
        controller.add(
          utf8.encode('data: {"choices":[{"delta":{"content":"Birinchi"}}]}\n\n'),
        );
        unawaited(
          gate.future.then((_) {
            released = true;
            controller
              ..add(
                utf8.encode(
                  'data: {"choices":[{"delta":{"content":" ikkinchi"}}]}\n\n',
                ),
              )
              ..add(utf8.encode('data: [DONE]\n\n'))
              ..close();
          }),
        );
        return http.StreamedResponse(controller.stream, 200);
      }),
    );

    final firstDelta = Completer<String>();
    final all = StringBuffer();
    late final StreamSubscription<StreamDelta> sub;
    sub = client
        .stream(
          request: const CompletionRequest(
            model: 'gpt-4o',
            messages: [ChatMessage(role: ChatRole.user, content: 'Salom')],
          ),
          connection: const ProviderConnection(
            id: 't',
            kind: 'openai',
            baseUrl: 'https://example.com/v1',
            apiKey: 'k',
          ),
          token: CancellationToken(),
        )
        .listen((delta) {
          if (delta.content != null) {
            all.write(delta.content);
            if (!firstDelta.isCompleted) firstDelta.complete(delta.content!);
          }
        });

    // The first chunk must arrive before the body is closed.
    expect(await firstDelta.future, 'Birinchi');
    expect(released, isFalse);

    gate.complete();
    await sub.asFuture<void>().catchError((Object _) {});
    await sub.cancel();
    expect(all.toString(), 'Birinchi ikkinchi');
  });
}
