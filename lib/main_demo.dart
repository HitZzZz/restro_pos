import 'package:flutter/material.dart';

import 'main.dart';
import 'state/session.dart';
import 'theme.dart';

/// Runs the app with in-memory sample data and no login or Firebase.
/// Nothing is saved. Start it with:
///   flutter run -t lib/main_demo.dart -d chrome
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final theme = await ThemeController.load();
  runApp(RestroPosApp(session: LocalSession(), theme: theme));
}
