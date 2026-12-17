# Consignes pour les développements de Notium

- **Chaque bug signalé reçoit un test de non-régression** (unitaire ou de widget) qui échoue avant la correction et passe après. Le nom du test mentionne le bug et sa date de signalement. Règle demandée par Bertrand le 17/12/2026, valable pour tous les développements futurs.
- Chaque critère d'acceptation de la spécification (`CA-…`) est couvert par un test.
- Toute nouvelle dépendance passe par `dart run tool/generate_sbom.dart` (le test `test/repo/sbom_test.dart` le vérifie).
- Avant de pousser : `dart format`, `flutter analyze`, `flutter test`.
