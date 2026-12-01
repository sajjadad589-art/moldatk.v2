import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moldatk_flutter/app/moldatk_theme.dart';

void main() {
  test('shared theme preserves the existing light and dark palette', () {
    final light = MoldatkTheme.build(Brightness.light);
    final dark = MoldatkTheme.build(Brightness.dark);
    expect(light.brightness, Brightness.light);
    expect(dark.brightness, Brightness.dark);
    expect(light.scaffoldBackgroundColor, const Color(0xFFF7F9FC));
    expect(dark.scaffoldBackgroundColor, const Color(0xFF081521));
    expect(light.appBarTheme.backgroundColor, MoldatkTheme.navy);
    expect(dark.appBarTheme.backgroundColor, MoldatkTheme.navy);
    expect(MoldatkTheme.gold, const Color(0xFFF2B544));
  });
}
