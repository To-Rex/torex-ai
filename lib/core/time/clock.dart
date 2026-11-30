import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The single source of "now" for anything the UI renders.
///
/// Widgets read it through a provider so tests can freeze time and golden
/// screenshots stay byte-identical from one run to the next, instead of
/// drifting with phrases like "12 minutes ago".
final clockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

/// Snapshot helper: the current instant according to [clockProvider].
DateTime nowOf(Ref ref) => ref.read(clockProvider)();
