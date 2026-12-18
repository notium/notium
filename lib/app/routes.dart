import 'package:material_ui/material_ui.dart';

import '../ui/screens/checklist_editor_screen.dart';
import '../ui/screens/editor_screen.dart';
import '../ui/screens/folders_screen.dart';
import '../ui/screens/notes_list_screen.dart';
import '../ui/screens/onboarding_screen.dart';
import '../ui/screens/settings_screen.dart';
import '../ui/screens/sync_setup_screen.dart';
import '../ui/screens/tags_screen.dart';
import '../ui/screens/trash_screen.dart';
import 'settings/app_settings.dart';

/// Routes nommées de l'application (navigation : spécification §4.2).
abstract final class Routes {
  static const onboarding = '/onboarding';
  static const newNote = '/note/new';
  static const newChecklist = '/checklist/new';
  static const notes = '/notes';
  static const folders = '/folders';
  static const tags = '/tags';
  static const trash = '/trash';
  static const settings = '/settings';
  static const syncSetup = '/sync-setup';

  static final Map<String, WidgetBuilder> table = {
    onboarding: (_) => const OnboardingScreen(),
    newNote: (_) => const EditorScreen(),
    newChecklist: (_) => const ChecklistEditorScreen(),
    notes: (_) => const NotesListScreen(),
    folders: (_) => const FoldersScreen(),
    tags: (_) => const TagsScreen(),
    trash: (_) => const TrashScreen(),
    settings: (_) => const SettingsScreen(),
    syncSetup: (_) => const SyncSetupScreen(),
  };

  /// Écran d'accueil selon le réglage (§4.2) : nouvelle note par défaut.
  static String home(AppSettings settings) => switch (settings.homeScreen) {
    HomeScreen.newNote => newNote,
    HomeScreen.notes => notes,
    HomeScreen.folders => folders,
  };

  /// Premier écran à l'ouverture : la présentation au tout premier lancement,
  /// l'écran d'accueil ensuite.
  static String initial(AppSettings settings) =>
      settings.onboardingDone ? home(settings) : onboarding;
}
