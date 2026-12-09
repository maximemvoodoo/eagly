import 'package:eagly/features/logs/data/models/log_message_color.dart';
import 'package:eagly/presentation/theme/app_theme.dart';
import 'package:eagly/services/preferences_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late EaglyTheme theme;

  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    GoogleFonts.config.allowRuntimeFetching = false;
    theme = AppTheme.darkTheme.extension<EaglyTheme>()!;
  });

  test('neutral grey is the default and reads back from preferences', () async {
    SharedPreferences.setMockInitialValues({});
    await PreferencesService.init();
    expect(PreferencesService.logMessageColor, LogMessageColor.neutral);

    PreferencesService.logMessageColor = const LogMessageColor.custom(
      Color(0xFF67E8F9),
    );
    expect(
      PreferencesService.logMessageColor,
      const LogMessageColor.custom(Color(0xFF67E8F9)),
    );
    expect(
      PreferencesService.logMessageColorListenable.value,
      const LogMessageColor.custom(Color(0xFF67E8F9)),
    );
    PreferencesService.logMessageColor = LogMessageColor.neutral;
  });

  test('encode and decode round-trip; junk falls back to neutral', () {
    for (final color in [
      LogMessageColor.neutral,
      LogMessageColor.byLevel,
      const LogMessageColor.custom(Color(0x80FF8800)),
    ]) {
      expect(LogMessageColor.decode(color.encode()), color);
    }
    expect(LogMessageColor.decode('nonsense'), LogMessageColor.neutral);
    expect(LogMessageColor.decode(null), LogMessageColor.neutral);
  });

  test('the base colour covers verbose to info; warnings and errors keep '
      'their own', () {
    const cyan = LogMessageColor.custom(Color(0xFF67E8F9));
    for (final level in ['V', 'D', 'I']) {
      expect(
        LogMessageColor.neutral.resolve(theme, Brightness.dark, level),
        LogMessageColor.neutralColor(Brightness.dark),
      );
      expect(
        cyan.resolve(theme, Brightness.dark, level),
        const Color(0xFF67E8F9),
      );
    }
    for (final level in ['W', 'E', 'F']) {
      expect(
        cyan.resolve(theme, Brightness.dark, level),
        theme.logLevelColor(level),
      );
    }
    expect(
      LogMessageColor.byLevel.resolve(theme, Brightness.dark, 'I'),
      theme.infoColor,
    );
  });

  test('neutral is light on the dark theme and dark on the light one', () {
    expect(
      LogMessageColor.neutralColor(Brightness.dark).computeLuminance(),
      greaterThan(0.5),
    );
    expect(
      LogMessageColor.neutralColor(Brightness.light).computeLuminance(),
      lessThan(0.1),
    );
  });
}
