import 'package:drift/drift.dart';

/// Provider definitions. Credentials never live here — they are kept in the
/// platform keychain keyed by [Providers.id].
@DataClassName('ProviderRow')
class Providers extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get kind => text()();
  TextColumn get baseUrl => text()();
  TextColumn get modelsJson => text().withDefault(const Constant('[]'))();
  TextColumn get headersJson => text().withDefault(const Constant('{}'))();
  BoolColumn get enabled => boolean().withDefault(const Constant(true))();
  BoolColumn get builtIn => boolean().withDefault(const Constant(false))();
  IntColumn get timeoutSeconds => integer().withDefault(const Constant(90))();

  /// Preferred `reasoning_effort` to forward, when the model supports it.
  TextColumn get reasoningEffort => text().nullable()();

  /// USD per million input/output tokens, as JSON `{"in":0.15,"out":0.6}`.
  /// Null means "unknown": the UI shows token counts but no money, because a
  /// guessed price is worse than a missing one.
  TextColumn get pricingJson => text().nullable()();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('ProjectRow')
class Projects extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get description => text().withDefault(const Constant(''))();
  TextColumn get instructions => text().withDefault(const Constant(''))();
  TextColumn get emoji => text().withDefault(const Constant('✦'))();
  IntColumn get color => integer().withDefault(const Constant(0))();
  BoolColumn get archived => boolean().withDefault(const Constant(false))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('FolderRow')
class Folders extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('ChatRow')
class Chats extends Table {
  TextColumn get id => text()();
  TextColumn get title => text().withDefault(const Constant(''))();
  TextColumn get projectId => text().nullable()();
  TextColumn get folderId => text().nullable()();
  TextColumn get providerId => text()();
  TextColumn get modelId => text()();
  TextColumn get systemPrompt => text().withDefault(const Constant(''))();
  BoolColumn get pinned => boolean().withDefault(const Constant(false))();
  BoolColumn get archived => boolean().withDefault(const Constant(false))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get lastMessageAt =>
      dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('MessageRow')
class Messages extends Table {
  TextColumn get id => text()();
  TextColumn get chatId =>
      text().references(Chats, #id, onDelete: KeyAction.cascade)();
  TextColumn get role => text()();
  TextColumn get content => text().withDefault(const Constant(''))();
  TextColumn get modelId => text().nullable()();
  TextColumn get providerId => text().nullable()();

  /// Private chain of thought streamed by reasoning models (Deploy, DeepSeek).
  TextColumn get reasoningContent => text().nullable()();
  IntColumn get reasoningTokens => integer().nullable()();

  /// Alternatives of one answer share a group id; exactly one is active and
  /// rendered in the timeline, the rest stay retrievable.
  TextColumn get variantGroupId => text().nullable()();
  BoolColumn get variantActive => boolean().withDefault(const Constant(true))();
  IntColumn get variantIndex => integer().withDefault(const Constant(0))();

  /// JSON of the web search that supported this answer, if any.
  TextColumn get searchJson => text().nullable()();

  /// Pinned by the reader. Bookmarks are a separate axis from [variantActive]
  /// so an answer can be both an alternative and saved.
  BoolColumn get bookmarked => boolean().withDefault(const Constant(false))();

  /// What the request cost, kept separately so a cost estimate can bill input
  /// and output tokens at their different rates.
  IntColumn get promptTokens => integer().nullable()();
  IntColumn get completionTokens => integer().nullable()();

  IntColumn get status => integer().withDefault(const Constant(0))();
  TextColumn get errorKind => text().nullable()();
  IntColumn get tokenCount => integer().nullable()();
  IntColumn get sortIndex => integer().withDefault(const Constant(0))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {id};
}

/// Files the user attached to a prompt: images, PDFs, text and code.
///
/// Bytes live on disk under the app's support directory; only metadata and the
/// relative path are stored here so the database stays small.
@DataClassName('AttachmentRow')
class Attachments extends Table {
  TextColumn get id => text()();
  TextColumn get chatId =>
      text().references(Chats, #id, onDelete: KeyAction.cascade)();
  TextColumn get messageId => text().nullable()();

  /// `image`, `document` or `text`.
  TextColumn get kind => text().withDefault(const Constant('document'))();
  TextColumn get fileName => text()();
  TextColumn get mimeType => text().withDefault(const Constant(''))();
  IntColumn get byteSize => integer().withDefault(const Constant(0))();

  /// Path relative to the attachments directory.
  TextColumn get storagePath => text()();
  TextColumn get extractedText => text().nullable()();
  IntColumn get width => integer().nullable()();
  IntColumn get height => integer().nullable()();

  /// First row of the image, encoded for vision models, when generated.
  TextColumn get thumbnailBase64 => text().nullable()();

  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {id};
}

/// Saved prompt templates the user can insert from the composer.
@DataClassName('PromptRow')
class Prompts extends Table {
  TextColumn get id => text()();
  TextColumn get title => text()();
  TextColumn get body => text()();
  TextColumn get category => text().withDefault(const Constant('general'))();
  IntColumn get useCount => integer().withDefault(const Constant(0))();
  BoolColumn get builtIn => boolean().withDefault(const Constant(false))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {id};
}

/// Answers the user flagged as unacceptable. Kept on device so the list can be
/// reviewed and exported; nothing leaves the phone without the user's action.
@DataClassName('ReportRow')
class Reports extends Table {
  TextColumn get id => text()();
  TextColumn get chatId => text()();
  TextColumn get messageId => text()();
  TextColumn get reason => text()();
  TextColumn get note => text().withDefault(const Constant(''))();
  TextColumn get modelId => text().nullable()();
  TextColumn get providerId => text().nullable()();

  /// A redacted excerpt, never the whole conversation.
  TextColumn get excerpt => text().withDefault(const Constant(''))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();

  @override
  Set<Column> get primaryKey => {id};
}

/// Flexible key/value store for typed app preferences.
@DataClassName('SettingRow')
class Settings extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();

  @override
  Set<Column> get primaryKey => {key};
}
