import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:notium/app/locale.dart';

void main() {
  test('D-61 : anglais si le système n\'est ni en français ni en anglais', () {
    expect(resolveAppLocale(null), const Locale('en'));
    expect(resolveAppLocale(const [Locale('de', 'DE')]), const Locale('en'));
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
