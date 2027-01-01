import 'package:shared_preferences/shared_preferences.dart';

import '../models/chat_models.dart';

class SettingsStore {
  static const _kBaseUrl = 'rigpilot_base_url';
  static const _kAuthMode = 'rigpilot_auth_mode';
  static const _kBearerToken = 'rigpilot_bearer_token';
  static const _kCfClientId = 'rigpilot_cf_client_id';
  static const _kCfClientSecret = 'rigpilot_cf_client_secret';
  static const _kModel = 'rigpilot_selected_model';
  static const _kStructured = 'rigpilot_structured_mode';
  static const _kActiveThread = 'rigpilot_active_thread';
  static const _kReadAloud = 'rigpilot_read_aloud';
  static const _kTtsVoice = 'rigpilot_tts_voice';

  Future<ServerConfig> loadConfig() async {
    final prefs = await SharedPreferences.getInstance();
    final modeIdx = prefs.getInt(_kAuthMode) ?? 0;
    final safeIdx = (modeIdx >= 0 && modeIdx < AuthMode.values.length) ? modeIdx : 0;
    return ServerConfig(
      baseUrl: prefs.getString(_kBaseUrl) ?? '',
      authMode: AuthMode.values[safeIdx],
      bearerToken: prefs.getString(_kBearerToken) ?? '',
      cfClientId: prefs.getString(_kCfClientId) ?? '',
      cfClientSecret: prefs.getString(_kCfClientSecret) ?? '',
    );
  }

  Future<void> saveConfig(ServerConfig config) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kBaseUrl, config.normalizedBaseUrl);
    await prefs.setInt(_kAuthMode, config.authMode.index);
    await prefs.setString(_kBearerToken, config.bearerToken.trim());
    await prefs.setString(_kCfClientId, config.cfClientId.trim());
    await prefs.setString(_kCfClientSecret, config.cfClientSecret.trim());
  }

  Future<String> loadSelectedModel() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_kModel) ?? 'google/gemma-4-e4b';
  }

  Future<void> saveSelectedModel(String model) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kModel, model);
  }

  Future<bool> loadStructuredMode() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_kStructured) ?? false;
  }

  Future<void> saveStructuredMode(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kStructured, enabled);
  }

  Future<String> loadActiveThreadId() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_kActiveThread) ?? '';
  }

  Future<void> saveActiveThreadId(String id) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kActiveThread, id);
  }

  Future<bool> loadReadAloud() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_kReadAloud) ?? false;
  }

  Future<void> saveReadAloud(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kReadAloud, enabled);
  }

  Future<String> loadTtsVoice() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_kTtsVoice) ?? '';
  }

  Future<void> saveTtsVoice(String voice) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kTtsVoice, voice);
  }
}
