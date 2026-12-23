/// Version affichée dans les réglages, injectée à la construction
/// (`--dart-define=NOTIUM_VERSION=x.y.z`), en remplacement de `package_info`
/// (spécification, Annexe C.4).
const appVersion = String.fromEnvironment(
  'NOTIUM_VERSION',
  defaultValue: '1.8.1-dev',
);

/// Canal de la construction (`--dart-define=NOTIUM_CHANNEL=dev` pour
/// « Notium dev », installable à côté de la version stable ; demande de
/// Bertrand du 19/12/2026). Vide pour la version stable.
const appChannel = String.fromEnvironment('NOTIUM_CHANNEL');

/// Nom de l'application affiché à l'écran : [title] (« Notium »), suivi de
/// « dev » pour la variante de développement.
String appDisplayName(String title, {String channel = appChannel}) =>
    channel == 'dev' ? '$title dev' : title;
