import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/providers/app_providers.dart';
import '../../chat/domain/chat_models.dart';

/// USD per million tokens, split because input and output are billed differently.
@immutable
class ModelPricing {
  const ModelPricing({required this.input, required this.output});

  final double input;
  final double output;

  bool get isSet => input > 0 || output > 0;

  /// Cost of one turn in US dollars.
  double costOf({required int promptTokens, required int completionTokens}) {
    return (promptTokens / 1000000) * input +
        (completionTokens / 1000000) * output;
  }

  Map<String, dynamic> toJson() => {'in': input, 'out': output};

  static ModelPricing? tryParse(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      num read(String key) {
        final value = decoded[key];
        return value is num ? value : 0;
      }

      final pricing = ModelPricing(
        input: read('in').toDouble(),
        output: read('out').toDouble(),
      );
      return pricing.isSet ? pricing : null;
    } on Object {
      // A malformed price must never break the chat: fall back to "unknown".
      return null;
    }
  }
}

/// What one conversation has cost so far.
@immutable
class CostSummary {
  const CostSummary({
    required this.promptTokens,
    required this.completionTokens,
    required this.total,
    this.estimatedTurns = 0,
    this.countedTurns = 0,
  });

  final int promptTokens;
  final int completionTokens;

  /// Null when no model in the range has a price, so the UI can say "tokens
  /// only" instead of showing a misleading $0.00.
  final double? total;

  /// How many turns contributed tokens that were estimated rather than
  /// reported, so the number can label itself honestly.
  final int estimatedTurns;
  final int countedTurns;

  /// True when every counted turn had its split reported by the provider.
  bool get tokensAreExact => countedTurns > 0 && estimatedTurns == 0;

  int get totalTokens => promptTokens + completionTokens;

  bool get isEstimated => estimatedTurns > 0;

  static const empty = CostSummary(
    promptTokens: 0,
    completionTokens: 0,
    total: null,
  );
}

/// Where the numbers came from, for the label under the total.
enum CostSource { none, estimate, exact, mixed }

/// A price is a property of a model, not of the provider that sells it: one
/// provider lists a $2.50 model and a $0.15 one side by side.
typedef PricingTable = Map<String, ModelPricing>;

/// The key a price is stored under.
String pricingKey(String providerId, String modelId) => '$providerId::$modelId';

ModelPricing? pricingFor(PricingTable pricing, ChatMessageEntity message) {
  final providerId = message.providerId;
  final modelId = message.modelId;
  if (providerId == null || modelId == null) return null;
  return pricing[pricingKey(providerId, modelId)];
}

/// Aggregates token usage over a message list.
///
/// Every message stores its own counts, so cost can be recomputed for any
/// range -- today, a week, a whole conversation -- without a ledger table that
/// would drift out of sync with deletions.
CostSummary summariseCost({
  required Iterable<ChatMessageEntity> messages,
  required PricingTable pricingByProvider,
}) {
  var prompt = 0;
  var completion = 0;
  var total = 0.0;
  var priced = false;
  var estimated = 0;
  var counted = 0;

  for (final message in messages) {
    final completionTokens = message.completionTokens ?? message.tokenCount ?? 0;
    final promptTokens = message.promptTokens ?? 0;
    if (promptTokens == 0 && completionTokens == 0) continue;

    prompt += promptTokens;
    completion += completionTokens;
    counted++;

    // Whether the provider reported the split is visible to the user: a turn
    // with only a total was estimated.
    if (message.promptTokens == null) estimated++;

    final pricing = pricingFor(pricingByProvider, message);
    if (pricing != null) {
      total += pricing.costOf(
        promptTokens: promptTokens,
        completionTokens: completionTokens,
      );
      priced = true;
    }
  }

  return CostSummary(
    promptTokens: prompt,
    completionTokens: completion,
    total: priced ? total : null,
    estimatedTurns: estimated,
    countedTurns: counted,
  );
}

/// Token usage for the whole workspace, grouped by provider.
final providerPricingProvider = FutureProvider<PricingTable>((ref) async {
  final providers = await ref.watch(providerRepositoryProvider).all();
  final out = <String, ModelPricing>{};
  for (final provider in providers) {
    for (final model in provider.models) {
      final pricing = ModelPricing.tryParse(model.pricingJson);
      if (pricing != null) {
        out[pricingKey(provider.id, model.id)] = pricing;
      }
    }
  }
  return out;
});

/// Formats money so a cent never hides and a large amount stays readable.
String formatUsd(double value) {
  if (value == 0) return r'$0.00';
  if (value < 0.01) return '\$${value.toStringAsFixed(4)}';
  if (value < 10) return '\$${value.toStringAsFixed(2)}';
  if (value < 1000) return '\$${value.toStringAsFixed(2)}';
  return '\$${value.toStringAsFixed(0)}';
}
