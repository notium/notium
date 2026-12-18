# Consignes pour les développements de Notium

- **Chaque bug signalé reçoit un test de non-régression** (unitaire ou de widget) qui échoue avant la correction et passe après. Le nom du test mentionne le bug et sa date de signalement. Règle demandée par Bertrand le 17/12/2026, valable pour tous les développements futurs.
- Chaque critère d'acceptation de la spécification (`CA-…`) est couvert par un test.
- Toute nouvelle dépendance passe par `dart run tool/generate_sbom.dart` (le test `test/repo/sbom_test.dart` le vérifie).
- Avant de pousser : `dart format`, `flutter analyze`, `flutter test`.
- **Dépendances copiées sous l'organisation** (demande de Bertrand du 18/12/2026) : chaque dépendance est forkée sous `notium`, figée sur un commit, et ses forks sont tenus synchronisés avec leur source, pour pouvoir maintenir l'application si une source disparaît.
- **Forks : prévenir Bertrand.** Claude ne peut pas créer de fork sous l'organisation `notium`. Dès qu'une dépendance doit être forkée (nouvelle dépendance, ou dépendance existante pas encore copiée), Claude le dit à Bertrand avec le lien du dépôt source, avant de l'utiliser. Un fork peut porter un autre nom que sa source, pour éviter les conflits : utiliser le nom que donne Bertrand, jamais un nom deviné. Règle demandée par Bertrand le 18/12/2026, valable pour Notium et pour Notium BG.
