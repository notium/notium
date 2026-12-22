# Consignes pour les développements de Notium

- **Chaque bug signalé reçoit un test de non-régression** (unitaire ou de widget) qui échoue avant la correction et passe après. Le nom du test mentionne le bug et sa date de signalement. Règle demandée par Bertrand le 17/12/2026, valable pour tous les développements futurs.
- Chaque critère d'acceptation de la spécification (`CA-…`) est couvert par un test.
- Toute nouvelle dépendance passe par `dart run tool/generate_sbom.dart` (le test `test/repo/sbom_test.dart` le vérifie).
- **Règle des 10 jours** : n'utiliser qu'une version stable publiée depuis au moins 10 jours, pour toute dépendance ajoutée ou mise à jour, transitives comprises. Elle protège d'une version publiée par un acteur malveillant après la compromission d'une dépendance. `dart run tool/check_dependency_age.dart` le vérifie (lancé par la CI). Règle demandée par Bertrand le 22/12/2026, sans exception sauf accord de sa part.
- Les forks sous `notium` se synchronisent avec `dart run tool/sync_forks.dart` (voir `README.md`), jamais avec le bouton « Sync fork » de GitHub, qui prend aussi le code non publié.
- Avant de pousser : `dart format`, `flutter analyze`, `flutter test`.
