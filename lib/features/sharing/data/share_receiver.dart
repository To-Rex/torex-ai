import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:receive_sharing_intent/receive_sharing_intent.dart';

/// Something handed to the app by another app.
@immutable
class SharedContent {
  const SharedContent({this.text = '', this.files = const []});

  /// Text or a URL the user shared from a browser, a note, a mail client.
  final String text;

  /// Images or documents that arrived with it, as absolute paths.
  final List<String> files;

  bool get isEmpty => text.trim().isEmpty && files.isEmpty;
  bool get hasText => text.trim().isNotEmpty;
  bool get hasFiles => files.isNotEmpty;

  /// A short line for the composer preview.
  String get summary {
    if (hasText) return text.trim();
    if (files.isNotEmpty) return files.first.split('/').last;
    return '';
  }
}

/// Receives shares from other apps.
///
/// Two entry points matter: the intent that launched the app, and intents that
/// arrive while it is already running. Both funnel into [stream], so the UI
/// only has to listen in one place.
///
/// iOS needs a Share Extension target, which is configured in Xcode rather than
/// in code; until then this is a no-op there and the app behaves exactly as
/// before.
abstract class ShareReceiver {
  /// Shares that arrived before the UI was listening, such as the intent that
  /// cold-started the app.
  Future<SharedContent?> initialShare();

  /// Shares arriving while the app runs.
  Stream<SharedContent> get stream;

  Future<void> dispose();
}

class PlatformShareReceiver implements ShareReceiver {
  PlatformShareReceiver() {
    if (defaultTargetPlatform != TargetPlatform.android) return;
    // The channel is absent in tests and wherever the plugin did not register.
    // The failure arrives as an *uncaught async* error from the event channel
    // rather than from listen() itself, so it is caught in the zone the
    // subscription runs in. Sharing is a convenience; it must never be able to
    // take the chat down.
    try {
      _sub = runZonedGuarded(
        () => ReceiveSharingIntent.instance.getMediaStream().listen(
          _emit,
          onError: (Object _) {},
        ),
        (error, stack) {
          if (kDebugMode) {
            // ignore: avoid_print
            print('Share channel unavailable: $error');
          }
        },
      );
    } on Object {
      _sub = null;
    }
  }

  StreamSubscription<List<SharedMediaFile>>? _sub;
  final _controller = StreamController<SharedContent>.broadcast();

  void _emit(List<SharedMediaFile> files) {
    if (files.isEmpty) return;
    final content = _toContent(files);
    if (!content.isEmpty) _controller.add(content);
    // The plugin holds on to the last payload; clearing it stops a rotation or
    // a fast resume from replaying the same share.
    unawaited(ReceiveSharingIntent.instance.reset());
  }

  SharedContent _toContent(List<SharedMediaFile> files) {
    final text = StringBuffer();
    final paths = <String>[];
    for (final file in files) {
      if (file.type == SharedMediaType.text ||
          file.type == SharedMediaType.url) {
        if (file.path.trim().isNotEmpty) {
          if (text.isNotEmpty) text.write(' ');
          text.write(file.path.trim());
        }
      } else if (File(file.path).existsSync()) {
        paths.add(file.path);
      }
    }
    return SharedContent(text: text.toString(), files: paths);
  }

  @override
  Future<SharedContent?> initialShare() async {
    if (defaultTargetPlatform != TargetPlatform.android) return null;
    try {
      final files = await ReceiveSharingIntent.instance.getInitialMedia();
      if (files.isEmpty) return null;
      final content = _toContent(files);
      unawaited(ReceiveSharingIntent.instance.reset());
      return content.isEmpty ? null : content;
    } on Object {
      return null;
    }
  }

  @override
  Stream<SharedContent> get stream => _controller.stream;

  @override
  Future<void> dispose() async {
    await _sub?.cancel();
    await _controller.close();
  }
}

final shareReceiverProvider = Provider<ShareReceiver>((ref) {
  final receiver = PlatformShareReceiver();
  ref.onDispose(receiver.dispose);
  return receiver;
});

/// The share waiting to be turned into a message, if any.
///
/// The home screen consumes this: it opens a new chat, drops the text into the
/// composer and stages the images as attachments, so a share from a browser
/// becomes a question rather than a silent no-op.
class PendingShareController extends Notifier<SharedContent?> {
  @override
  SharedContent? build() => null;

  void offer(SharedContent content) {
    if (content.isEmpty) return;
    state = content;
  }

  SharedContent? consume() {
    final value = state;
    state = null;
    return value;
  }
}

final pendingShareProvider =
    NotifierProvider<PendingShareController, SharedContent?>(
      PendingShareController.new,
    );
