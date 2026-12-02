import 'dart:convert';

import 'package:flutter/foundation.dart';

/// One thing the app has learned about how the reader writes.
///
/// A trait is deliberately *about form*, never about beliefs: "prefers short
/// answers" is useful, "is conservative" is neither knowable from a chat nor
/// something an assistant should act on.
@immutable
class StyleTrait {
  const StyleTrait({
    required this.id,
    required this.label,
    required this.confidence,
    this.evidence = '',
  });

  /// Stable identifier, so the UI and tests can refer to a trait by name.
  final String id;

  /// Human-readable description shown in the profile screen.
  final String label;

  /// 0..1. Derived from how much data supports it, not from a model.
  final double confidence;

  /// A short, concrete justification ("median 84 characters"), shown so the
  /// reader can judge the inference instead of trusting it.
  final String evidence;

  Map<String, dynamic> toJson() => {
    'id': id,
    'label': label,
    'confidence': confidence,
    if (evidence.isNotEmpty) 'evidence': evidence,
  };

  static StyleTrait? fromJson(Object? json) {
    if (json is! Map) return null;
    final id = json['id']?.toString();
    final label = json['label']?.toString();
    if (id == null || label == null) return null;
    return StyleTrait(
      id: id,
      label: label,
      confidence: (json['confidence'] as num?)?.toDouble() ?? 0.5,
      evidence: json['evidence']?.toString() ?? '',
    );
  }
}

/// What the app has learned about this reader, computed on the device.
///
/// Nothing here is sent anywhere. It is stored in the same local database as
/// the conversations it was derived from, so export, backup and "delete
/// everything" treat it exactly like the chats themselves.
@immutable
class StyleProfile {
  const StyleProfile({
    required this.traits,
    required this.guide,
    required this.sampleSize,
    required this.computedAt,
    this.languageCode = '',
    this.topics = const [],
  });

  /// What was inferred, each with its evidence.
  final List<StyleTrait> traits;

  /// The compact block injected into the system prompt.
  ///
  /// Deliberately short: it is paid for on every single request, so it carries
  /// only what changes the answer.
  final String guide;

  /// How many messages the profile was computed from. Shown to the reader so a
  /// profile built from four messages is not mistaken for a settled fact.
  final int sampleSize;

  final DateTime computedAt;

  /// The dominant language the reader writes in, when one is clear.
  final String languageCode;

  /// Recurring subjects, most frequent first.
  final List<String> topics;

  bool get isEmpty => traits.isEmpty || guide.trim().isEmpty;

  /// A profile built from very little data should be presented as a guess.
  bool get isProvisional => sampleSize < 25;

  Map<String, dynamic> toJson() => {
    'traits': traits.map((t) => t.toJson()).toList(),
    'guide': guide,
    'sampleSize': sampleSize,
    'computedAt': computedAt.toIso8601String(),
    'languageCode': languageCode,
    'topics': topics,
  };

  String encode() => jsonEncode(toJson());

  static StyleProfile? decode(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    try {
      final json = jsonDecode(raw);
      if (json is! Map) return null;
      final traits = (json['traits'] as List? ?? [])
          .map(StyleTrait.fromJson)
          .whereType<StyleTrait>()
          .toList();
      final guide = json['guide']?.toString() ?? '';
      if (traits.isEmpty || guide.trim().isEmpty) return null;
      return StyleProfile(
        traits: traits,
        guide: guide,
        sampleSize: (json['sampleSize'] as num?)?.toInt() ?? 0,
        computedAt:
            DateTime.tryParse(json['computedAt']?.toString() ?? '') ??
            DateTime.now(),
        languageCode: json['languageCode']?.toString() ?? '',
        topics: (json['topics'] as List? ?? [])
            .map((e) => e.toString())
            .where((e) => e.isNotEmpty)
            .toList(),
      );
    } on Object {
      // A corrupt profile must never break a chat: it is dropped instead.
      return null;
    }
  }

  static final empty = StyleProfile(
    traits: const [],
    guide: '',
    sampleSize: 0,
    computedAt: DateTime.fromMillisecondsSinceEpoch(0),
  );
}
