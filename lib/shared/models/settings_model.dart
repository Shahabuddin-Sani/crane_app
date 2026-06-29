// lib/shared/models/settings_model.dart
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class SettingsModel extends ChangeNotifier {
  ThemeMode _themeMode = ThemeMode.system;
  String _llmModelPath = '';
  String _vlmModelPath = '';
  String _ttsModelPath = '';
  String _ocrModelPath = '';

  ThemeMode get themeMode => _themeMode;
  String get llmModelPath => _llmModelPath;
  String get vlmModelPath => _vlmModelPath;
  String get ttsModelPath => _ttsModelPath;
  String get ocrModelPath => _ocrModelPath;

  Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    _llmModelPath = prefs.getString('llm_model_path') ?? '';
    _vlmModelPath = prefs.getString('vlm_model_path') ?? '';
    _ttsModelPath = prefs.getString('tts_model_path') ?? '';
    _ocrModelPath = prefs.getString('ocr_model_path') ?? '';
    final theme = prefs.getString('theme_mode') ?? 'system';
    _themeMode = theme == 'dark'
        ? ThemeMode.dark
        : theme == 'light'
            ? ThemeMode.light
            : ThemeMode.system;
    notifyListeners();
  }

  Future<void> setLlmModelPath(String path) async {
    _llmModelPath = path;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('llm_model_path', path);
    notifyListeners();
  }

  Future<void> setVlmModelPath(String path) async {
    _vlmModelPath = path;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('vlm_model_path', path);
    notifyListeners();
  }

  Future<void> setTtsModelPath(String path) async {
    _ttsModelPath = path;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('tts_model_path', path);
    notifyListeners();
  }

  Future<void> setOcrModelPath(String path) async {
    _ocrModelPath = path;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('ocr_model_path', path);
    notifyListeners();
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    _themeMode = mode;
    final prefs = await SharedPreferences.getInstance();
    final label = mode == ThemeMode.dark
        ? 'dark'
        : mode == ThemeMode.light
            ? 'light'
            : 'system';
    await prefs.setString('theme_mode', label);
    notifyListeners();
  }
}
