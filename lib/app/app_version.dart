/// Version affichée dans les réglages, injectée à la construction
/// (`--dart-define=NOTIUM_VERSION=x.y.z`), en remplacement de `package_info`
/// (spécification, Annexe C.4).
const appVersion = String.fromEnvironment(
  'NOTIUM_VERSION',
  defaultValue: '0.2.0-dev',
);
