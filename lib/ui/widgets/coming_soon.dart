import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';

/// Signale une fonction prévue mais pas encore branchée.
void showComingSoon(BuildContext context) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(content: Text(AppLocalizations.of(context).comingSoon)),
    );
}
