import 'package:material_ui/material_ui.dart';

import '../../app/device_info.dart';
import '../../l10n/app_localizations.dart';

/// Ouvre [url] dans le navigateur ; sinon, montre l'adresse à saisir.
Future<void> openPage(
  BuildContext context,
  DeviceInfo device,
  String url,
) async {
  final messenger = ScaffoldMessenger.of(context);
  final l10n = AppLocalizations.of(context);
  if (await device.openPage(url)) return;
  messenger.showSnackBar(
    SnackBar(
      content: Text(l10n.syncOpenFailed(url)),
      duration: const Duration(seconds: 30),
      showCloseIcon: true,
    ),
  );
}
