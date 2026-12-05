import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:media_kit/media_kit.dart';

import 'models.dart';
import 'screens/home_screen.dart';
import 'screens/login_screen.dart';
import 'storage.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  MediaKit.ensureInitialized();
  final account = await AccountStorage.load();
  runApp(XtreamPlayerApp(initialAccount: account));
}

class XtreamPlayerApp extends StatelessWidget {
  final Account? initialAccount;

  const XtreamPlayerApp({super.key, this.initialAccount});

  @override
  Widget build(BuildContext context) {
    const seed = Color(0xFF2E7DFF);
    return MaterialApp(
      title: 'Xtream Player',
      debugShowCheckedModeBanner: false,
      // Botão central do controle remoto (DPAD_CENTER) = clicar.
      shortcuts: {
        ...WidgetsApp.defaultShortcuts,
        const SingleActivator(LogicalKeyboardKey.select): const ActivateIntent(),
        const SingleActivator(LogicalKeyboardKey.enter): const ActivateIntent(),
        const SingleActivator(LogicalKeyboardKey.gameButtonA):
            const ActivateIntent(),
      },
      themeMode: ThemeMode.dark,
      darkTheme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: seed,
          brightness: Brightness.dark,
        ),
        // Destaque bem visível do item focado (essencial na TV).
        focusColor: seed.withValues(alpha: 0.45),
        listTileTheme: ListTileThemeData(
          selectedTileColor: seed.withValues(alpha: 0.18),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
      ),
      home: initialAccount == null
          ? const LoginScreen()
          : HomeScreen(account: initialAccount!),
    );
  }
}
