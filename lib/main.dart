// lib/main.dart
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:rinf/rinf.dart';

import 'app/router.dart';
import 'app/theme.dart';
import 'features/chat/chat_view_model.dart';
import 'features/vision/vision_view_model.dart';
import 'features/tts/tts_view_model.dart';
import 'features/ocr/ocr_view_model.dart';
import 'shared/models/settings_model.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Initialise the Rinf Rust backend.
  // This boots the Tokio runtime and starts the Rust message loop.
  await initializeRust(assignRustSignal);

  runApp(const CraneApp());
}

class CraneApp extends StatelessWidget {
  const CraneApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => SettingsModel()..init()),
        ChangeNotifierProvider(create: (_) => ChatViewModel()..init()),
        ChangeNotifierProvider(create: (_) => VisionViewModel()..init()),
        ChangeNotifierProvider(create: (_) => TtsViewModel()..init()),
        ChangeNotifierProvider(create: (_) => OcrViewModel()..init()),
      ],
      child: Consumer<SettingsModel>(
        builder: (context, settings, _) => MaterialApp.router(
          title: 'Crane',
          debugShowCheckedModeBanner: false,
          theme: craneTheme(dark: false),
          darkTheme: craneTheme(dark: true),
          themeMode: settings.themeMode,
          routerConfig: appRouter,
        ),
      ),
    );
  }
}
