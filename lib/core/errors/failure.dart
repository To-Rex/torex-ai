/// Domain-level failure taxonomy. Presentation maps these to localized
/// messages, so no user-facing string ever leaks from the data layer.
enum FailureKind {
  network,
  timeout,
  unauthorized,
  forbidden,
  rateLimited,
  server,
  invalidResponse,
  noApiKey,
  providerDisabled,
  noModels,
  modelNotFound,
  invalidUrl,
  streamInterrupted,
  insufficientCredit,
  cancelled,
  unknown,
}

class AppFailure implements Exception {
  const AppFailure(this.kind, {this.message, this.statusCode, this.cause});

  final FailureKind kind;
  final String? message;
  final int? statusCode;
  final Object? cause;

  bool get isRetryable => switch (kind) {
    FailureKind.network ||
    FailureKind.timeout ||
    FailureKind.server ||
    FailureKind.rateLimited ||
    FailureKind.streamInterrupted => true,
    _ => false,
  };

  factory AppFailure.fromStatus(int status, {String? body}) {
    final kind = switch (status) {
      401 => FailureKind.unauthorized,
      403 => FailureKind.forbidden,
      404 => FailureKind.modelNotFound,
      408 => FailureKind.timeout,
      429 => FailureKind.rateLimited,
      >= 500 => FailureKind.server,
      _ => FailureKind.unknown,
    };
    return AppFailure(kind, statusCode: status, message: body);
  }

  @override
  String toString() => 'AppFailure($kind, $statusCode, $message)';
}

extension ObjectFailureX on Object {
  AppFailure toFailure() {
    if (this is AppFailure) return this as AppFailure;
    final text = toString().toLowerCase();
    if (text.contains('socketexception') ||
        text.contains('failed host lookup') ||
        text.contains('network is unreachable') ||
        text.contains('connection refused') ||
        text.contains('clientexception')) {
      return AppFailure(FailureKind.network, cause: this);
    }
    if (text.contains('timeout')) {
      return AppFailure(FailureKind.timeout, cause: this);
    }
    if (text.contains('handshake') || text.contains('certificate')) {
      return AppFailure(FailureKind.network, cause: this);
    }
    return AppFailure(FailureKind.unknown, message: toString(), cause: this);
  }
}
