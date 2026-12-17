import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:notium/app/locale.dart';

void main() {
  test('français par défaut', () {
    expect(resolveAppLocale(null), const Locale('fr'));
    expect(resolveAppLocale(const [Locale('de', 'DE')]), const Locale('fr'));
  });

  test('anglais si le système le préfère', () {
    expect(resolveAppLocale(const [Locale('en', 'US')]), const Locale('en'));
    expect(
      resolveAppLocale(const [Locale('de'), Locale('en', 'GB'), Locale('fr')]),
      const Locale('en'),
    );
  });

  test('français si le système le préfère', () {
    expect(
      resolveAppLocale(const [Locale('fr', 'CA'), Locale('en')]),
      const Locale('fr'),
    );
  });
}
