// Langues (spécification §7.4) : CA-7.4-1.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

Map<String, String> _messages(String path) {
  final json =
      jsonDecode(File(path).readAsStringSync()) as Map<String, dynamic>;
  return {
    for (final entry in json.entries)
      if (!entry.key.startsWith('@')) entry.key: entry.value as String,
  };
}

void main() {
  final fr = _messages('lib/l10n/app_fr.arb');
  final en = _messages('lib/l10n/app_en.arb');

  test('CA-7.4-1 : mêmes clés en français et en anglais', () {
    expect(
      en.keys.toSet().difference(fr.keys.toSet()),
      isEmpty,
      reason: 'clés absentes du français',
    );
    expect(
      fr.keys.toSet().difference(en.keys.toSet()),
      isEmpty,
      reason: 'clés absentes de l\'anglais',
    );
  });

  test('aucune traduction vide', () {
    for (final (lang, messages) in [('fr', fr), ('en', en)]) {
      for (final MapEntry(:key, :value) in messages.entries) {
        expect(value.trim(), isNotEmpty, reason: '$lang : $key');
      }
    }
  });

  test('CA-S02-2 : la page 3 de la présentation ne contient pas « Git »', () {
    for (final messages in [fr, en]) {
      for (final key in ['onboardingPage3Title', 'onboardingPage3Body']) {
        expect(messages[key]!.toLowerCase(), isNot(contains('git')));
      }
    }
  });
}
