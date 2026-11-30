import 'package:drift/drift.dart';

import '../../../core/database/app_database.dart';

/// Persisted project, exposed to the UI.
class Project {
  const Project({
    required this.id,
    required this.name,
    required this.description,
    required this.instructions,
    required this.emoji,
    required this.color,
    required this.createdAt,
    required this.updatedAt,
    this.archived = false,
  });

  final String id;
  final String name;
  final String description;
  final String instructions;
  final String emoji;
  final int color;
  final bool archived;
  final DateTime createdAt;
  final DateTime updatedAt;

  factory Project.fromRow(ProjectRow row) => Project(
    id: row.id,
    name: row.name,
    description: row.description,
    instructions: row.instructions,
    emoji: row.emoji,
    color: row.color,
    archived: row.archived,
    createdAt: row.createdAt,
    updatedAt: row.updatedAt,
  );

  Project copyWith({
    String? name,
    String? description,
    String? instructions,
    String? emoji,
    int? color,
    bool? archived,
  }) {
    return Project(
      id: id,
      name: name ?? this.name,
      description: description ?? this.description,
      instructions: instructions ?? this.instructions,
      emoji: emoji ?? this.emoji,
      color: color ?? this.color,
      archived: archived ?? this.archived,
      createdAt: createdAt,
      updatedAt: updatedAt,
    );
  }
}

class Folder {
  const Folder({
    required this.id,
    required this.name,
    required this.sortOrder,
    required this.createdAt,
  });

  final String id;
  final String name;
  final int sortOrder;
  final DateTime createdAt;

  factory Folder.fromRow(FolderRow row) => Folder(
    id: row.id,
    name: row.name,
    sortOrder: row.sortOrder,
    createdAt: row.createdAt,
  );
}

class ProjectRepository {
  ProjectRepository(this._db);

  final AppDatabase _db;

  Stream<List<Project>> watchProjects() =>
      _db.watchProjects().map((rows) => rows.map(Project.fromRow).toList());

  Future<Project?> get(String id) async {
    final row = await _db.getProject(id);
    return row == null ? null : Project.fromRow(row);
  }

  Future<void> save(Project project) async {
    final existing = await _db.getProject(project.id);
    await _db.upsertProject(
      ProjectsCompanion(
        id: Value(project.id),
        name: Value(project.name),
        description: Value(project.description),
        instructions: Value(project.instructions),
        emoji: Value(project.emoji),
        color: Value(project.color),
        archived: Value(project.archived),
        createdAt: existing == null
            ? Value(DateTime.now())
            : Value(existing.createdAt),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  Future<void> delete(String id) => _db.deleteProject(id);
}

class FolderRepository {
  FolderRepository(this._db);

  final AppDatabase _db;

  Stream<List<Folder>> watchFolders() =>
      _db.watchFolders().map((rows) => rows.map(Folder.fromRow).toList());

  Future<void> save(Folder folder) async {
    await _db.upsertFolder(
      FoldersCompanion(
        id: Value(folder.id),
        name: Value(folder.name),
        sortOrder: Value(folder.sortOrder),
        createdAt: Value(folder.createdAt),
      ),
    );
  }

  Future<void> delete(String id) => _db.deleteFolder(id);
}
