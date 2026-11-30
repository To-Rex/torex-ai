import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../errors/failure.dart';
import 'l10n/app_localizations.dart';

/// Localization shortcut with the app's own generated class.
extension L10nX on BuildContext {
  AppLocalizations get l10n => AppLocalizations.of(this);
}

/// Maps a [FailureKind] onto a fully localized message.
String localizeFailure(AppLocalizations l10n, FailureKind kind) {
  return switch (kind) {
    FailureKind.network => l10n.errorNetwork,
    FailureKind.timeout => l10n.errorTimeout,
    FailureKind.unauthorized => l10n.errorUnauthorized,
    FailureKind.forbidden => l10n.errorForbidden,
    FailureKind.rateLimited => l10n.errorRateLimit,
    FailureKind.server => l10n.errorServer,
    FailureKind.invalidResponse => l10n.errorInvalidResponse,
    FailureKind.noApiKey => l10n.errorNoApiKey,
    FailureKind.providerDisabled => l10n.errorProviderDisabled,
    FailureKind.noModels => l10n.errorNoModels,
    FailureKind.modelNotFound => l10n.errorModelNotFound,
    FailureKind.invalidUrl => l10n.errorInvalidUrl,
    FailureKind.streamInterrupted => l10n.errorStreamInterrupted,
    FailureKind.insufficientCredit => l10n.errorInsufficientCredit,
    FailureKind.cancelled => l10n.responseStopped,
    FailureKind.unknown => l10n.somethingWentWrong,
  };
}

/// Convenience: resolve a message for any thrown object.
String localizeError(AppLocalizations l10n, Object error) {
  if (error is AppFailure) return localizeFailure(l10n, error.kind);
  return l10n.somethingWentWrong;
}

/// Shows a standard floating notice. Errors are localized before display.
extension NoticesX on BuildContext {
  void showNotice(String message, {bool isError = false}) {
    final messenger = ScaffoldMessenger.maybeOf(this);
    if (messenger == null) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          duration: Duration(milliseconds: isError ? 3600 : 2200),
        ),
      );
  }

  void showFailure(Object error) => showNotice(localizeError(l10n, error), isError: true);
}

/// Keeps widget code free of provider plumbing for simple reads.
extension RefL10n on WidgetRef {
  AppLocalizations l10nOf(BuildContext context) => context.l10n;
}
