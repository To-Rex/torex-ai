import 'package:flutter/material.dart';

import '../features/chat/presentation/home_screen.dart';
import '../features/projects/presentation/projects_screen.dart';
import '../features/search/presentation/search_screen.dart';
import '../features/settings/presentation/settings_screen.dart';

/// Central route table. Keeping names here avoids stringly-typed navigation
/// scattered across features.
abstract final class Routes {
  static const home = '/';
  static const projects = '/projects';
  static const search = '/search';
  static const settings = '/settings';

  static Route<dynamic> onGenerate(RouteSettings settings) {
    final builder = switch (settings.name) {
      projects => (_) => const ProjectsScreen(),
      search => (_) => const SearchScreen(),
      Routes.settings => (_) => const SettingsScreen(),
      _ => (_) => const HomeScreen(),
    };
    return MaterialPageRoute(builder: builder, settings: settings);
  }
}
