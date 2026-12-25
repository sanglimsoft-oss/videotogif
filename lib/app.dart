import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'features/home/home_page.dart';

class App extends StatelessWidget {
  const App({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      supportedLocales: const [Locale('en'), Locale('ko')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: _theme(Brightness.light),
      darkTheme: _theme(Brightness.dark),
      home: const HomePage(),
    );
  }
}

/// Neutral surfaces with a single accent for actions and selection.
ThemeData _theme(Brightness brightness) {
  final accent = brightness == Brightness.light
      ? const Color(0xff1f5f8b)
      : const Color(0xff9ccbee);
  return ThemeData(
    colorScheme:
        ColorScheme.fromSeed(
          seedColor: accent,
          brightness: brightness,
          dynamicSchemeVariant: DynamicSchemeVariant.neutral,
        ).copyWith(
          primary: accent,
          onPrimary: brightness == Brightness.light
              ? Colors.white
              : const Color(0xff00344f),
        ),
  );
}
