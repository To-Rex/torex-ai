import 'package:drift/drift.dart';
import '../../../core/database/app_database.dart';

/// A reusable prompt the user can drop into the composer.
class PromptTemplate {
  const PromptTemplate({
    required this.id,
    required this.title,
    required this.body,
    required this.category,
    required this.useCount,
    required this.builtIn,
  });

  final String id;
  final String title;
  final String body;
  final String category;
  final int useCount;
  final bool builtIn;

  factory PromptTemplate.fromRow(PromptRow row) => PromptTemplate(
    id: row.id,
    title: row.title,
    body: row.body,
    category: row.category,
    useCount: row.useCount,
    builtIn: row.builtIn,
  );
}

/// Prompts that ship with the app. They are inserted once and can be edited or
/// deleted like any other.
abstract final class BuiltInPrompts {
  static const categoryGeneral = 'general';
  static const categoryCode = 'code';
  static const categoryWriting = 'writing';

  static const List<PromptTemplate> all = [
    PromptTemplate(
      id: 'builtin-code-review',
      title: 'Code review',
      body:
          'Review the code below and report issues in this order: correctness, '
          'security, performance, readability. For each finding give the line, '
          'why it matters and a concrete fix.\n\n```\n\n```',
      category: categoryCode,
      useCount: 0,
      builtIn: true,
    ),
    PromptTemplate(
      id: 'builtin-explain',
      title: 'Explain like I am five',
      body:
          'Explain the following in plain language a beginner can follow. '
          'Use one short analogy, then the precise definition.\n\n',
      category: categoryGeneral,
      useCount: 0,
      builtIn: true,
    ),
    PromptTemplate(
      id: 'builtin-unit-tests',
      title: 'Write unit tests',
      body:
          'Write focused unit tests for the code below. Cover the happy path, '
          'one edge case and one failure mode. Use the testing library already '
          'present in the file.\n\n```\n\n```',
      category: categoryCode,
      useCount: 0,
      builtIn: true,
    ),
    PromptTemplate(
      id: 'builtin-bug-hunt',
      title: 'Find the bug',
      body:
          'Find the bug in this code. Explain the root cause first, then give '
          'the smallest correct fix and why it works.\n\n```\n\n```',
      category: categoryCode,
      useCount: 0,
      builtIn: true,
    ),
    PromptTemplate(
      id: 'builtin-refactor',
      title: 'Refactor',
      body:
          'Refactor the code below for clarity without changing behaviour. '
          'Call out every behaviour change you were tempted to make but did not.'
          '\n\n```\n\n```',
      category: categoryCode,
      useCount: 0,
      builtIn: true,
    ),
    PromptTemplate(
      id: 'builtin-summarize',
      title: 'Summarize',
      body:
          'Summarize the text below in three bullet points, then one sentence '
          'of "so what". Keep the author\'s claims separate from your own.\n\n',
      category: categoryGeneral,
      useCount: 0,
      builtIn: true,
    ),
    PromptTemplate(
      id: 'builtin-translate',
      title: 'Translate naturally',
      body:
          'Translate the text below into English. Preserve tone and formatting; '
          'do not add explanations.\n\n',
      category: categoryWriting,
      useCount: 0,
      builtIn: true,
    ),
    PromptTemplate(
      id: 'builtin-email',
      title: 'Write an email',
      body:
          'Write a concise, polite email. State the request in the first two '
          'sentences, then the context. Suggest a subject line.\n\nSituation: ',
      category: categoryWriting,
      useCount: 0,
      builtIn: true,
    ),
    PromptTemplate(
      id: 'builtin-compare',
      title: 'Compare options',
      body:
          'Compare the options below in a table: criteria, strengths, '
          'weaknesses, best fit. Finish with one recommendation and the '
          'trade-off it accepts.\n\nOptions: ',
      category: categoryGeneral,
      useCount: 0,
      builtIn: true,
    ),
    PromptTemplate(
      id: 'builtin-uzbek',
      title: 'O‘zbek tilida yoz',
      body:
          'Quyidagi mavzuda o‘zbek tilida, sodda va aniq tilda yoz. '
          'Ortiqcha bezaklarsiz, amaliy misollar bilan.\n\nMavzu: ',
      category: categoryWriting,
      useCount: 0,
      builtIn: true,
    ),
  ];
}

class PromptRepository {
  PromptRepository(this._db);

  final AppDatabase _db;

  Stream<List<PromptTemplate>> watch() =>
      _db.watchPrompts().map((rows) => rows.map(PromptTemplate.fromRow).toList());

  /// Inserts built-ins that are not present yet. Deleting one is respected: the
  /// id is remembered so seeding never resurrects it.
  Future<void> seedBuiltIns() async {
    final existing = await _db.getPrompts();
    final known = existing.map((p) => p.id).toSet();
    for (final prompt in BuiltInPrompts.all) {
      if (known.contains(prompt.id)) continue;
      await _db.upsertPrompt(
        PromptsCompanion.insert(
          id: prompt.id,
          title: prompt.title,
          body: prompt.body,
          category: Value(prompt.category),
          builtIn: const Value(true),
          createdAt: Value(DateTime.now()),
          updatedAt: Value(DateTime.now()),
        ),
      );
    }
  }

  Future<void> save(PromptTemplate prompt) {
    return _db.upsertPrompt(
      PromptsCompanion(
        id: Value(prompt.id),
        title: Value(prompt.title),
        body: Value(prompt.body),
        category: Value(prompt.category),
        builtIn: Value(prompt.builtIn),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  Future<void> delete(String id) => _db.deletePrompt(id);

  Future<void> recordUse(String id) => _db.bumpPromptUse(id);
}
