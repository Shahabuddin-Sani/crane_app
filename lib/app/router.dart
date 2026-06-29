// lib/app/router.dart
import 'package:go_router/go_router.dart';
import 'package:flutter/material.dart';

import '../features/chat/chat_screen.dart';
import '../features/vision/vision_screen.dart';
import '../features/tts/tts_screen.dart';
import '../features/ocr/ocr_screen.dart';
import '../shared/widgets/app_shell.dart';

final appRouter = GoRouter(
  initialLocation: '/chat',
  routes: [
    ShellRoute(
      builder: (context, state, child) => AppShell(child: child),
      routes: [
        GoRoute(
          path: '/chat',
          pageBuilder: (context, state) =>
              const NoTransitionPage(child: ChatScreen()),
        ),
        GoRoute(
          path: '/vision',
          pageBuilder: (context, state) =>
              const NoTransitionPage(child: VisionScreen()),
        ),
        GoRoute(
          path: '/tts',
          pageBuilder: (context, state) =>
              const NoTransitionPage(child: TtsScreen()),
        ),
        GoRoute(
          path: '/ocr',
          pageBuilder: (context, state) =>
              const NoTransitionPage(child: OcrScreen()),
        ),
      ],
    ),
  ],
);
