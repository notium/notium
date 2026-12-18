import 'package:material_ui/material_ui.dart';

import 'app/notium_app.dart';
import 'app/settings/app_settings.dart';
import 'app/settings/preferences_store.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final settings = await AppSettings.load(JsonFilePreferencesStore());
  runApp(NotiumApp(settings: settings));
}
