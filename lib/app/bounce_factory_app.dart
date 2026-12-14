import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'package:bounce_ball/core/theme/bounce_theme.dart';
import 'package:bounce_ball/features/factory/domain/progress.dart'
    show Appearance;
import 'package:bounce_ball/features/factory/presentation/factory_screen.dart';

class BounceBall extends StatefulWidget {
  const BounceBall({super.key});

  @override
  State<BounceBall> createState() => _BounceBallState();
}

class _BounceBallState extends State<BounceBall> {
  static final _lightTheme = bounceTheme(Brightness.light);
  static final _darkTheme = bounceTheme(Brightness.dark);
  Locale? _locale;
  Appearance _appearance = Appearance.dark;

  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: 'BounceBall',
    locale: _locale,
    supportedLocales: const [Locale('en'), Locale('es')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    theme: _lightTheme,
    darkTheme: _darkTheme,
    themeMode: switch (_appearance) {
      Appearance.system => ThemeMode.system,
      Appearance.light => ThemeMode.light,
      Appearance.dark => ThemeMode.dark,
    },
    home: FactoryScreen(
      onLanguage: (language) {
        setState(() => _locale = Locale(language));
      },
      onAppearance: (appearance) => setState(() => _appearance = appearance),
    ),
  );
}
