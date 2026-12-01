import 'package:shared_preferences/shared_preferences.dart';

/// Stores user-configurable preferences for the application, backed by
/// [shared_preferences]. All numeric values are clamped to safe ranges.
class PortalPrefs {
  PortalPrefs._();

  static final PortalPrefs instance = PortalPrefs._();

  SharedPreferences? _prefs;

  /// Ensures the underlying [SharedPreferences] instance is loaded.
  Future<void> init() async {
    _prefs ??= await SharedPreferences.getInstance();
  }

  SharedPreferences get _store {
    if (_prefs == null) {
      throw StateError('PortalPrefs has not been initialised. Call init() first.');
    }
    return _prefs!;
  }

  // --- Access PIN ---
  static const String _accessPinKey = 'access_pin';
  static const String defaultAccessPin = '71117';

  String get accessPin => _store.getString(_accessPinKey) ?? defaultAccessPin;

  Future<void> setAccessPin(String value) async {
    await _store.setString(_accessPinKey, value);
  }

  // --- Auto lock seconds ---
  static const String _autoLockKey = 'auto_lock_seconds';
  static const int defaultAutoLockSeconds = 60;

  int get autoLockSeconds {
    final int value = _store.getInt(_autoLockKey) ?? defaultAutoLockSeconds;
    return value.clamp(15, 600);
  }

  Future<void> setAutoLockSeconds(int value) async {
    await _store.setInt(_autoLockKey, value.clamp(15, 600));
  }

  // --- Shake threshold ---
  static const String _shakeThresholdKey = 'shake_threshold';
  static const double defaultShakeThreshold = 6.0;

  double get shakeThreshold {
    final double value =
        _store.getDouble(_shakeThresholdKey) ?? defaultShakeThreshold;
    return value.clamp(2.5, 20.0);
  }

  Future<void> setShakeThreshold(double value) async {
    await _store.setDouble(_shakeThresholdKey, value.clamp(2.5, 20.0));
  }

  // --- Dot opacity ---
  static const String _dotOpacityKey = 'dot_opacity';
  static const double defaultDotOpacity = 0.7;

  double get dotOpacity {
    final double value = _store.getDouble(_dotOpacityKey) ?? defaultDotOpacity;
    return value.clamp(0.2, 1.0);
  }

  Future<void> setDotOpacity(double value) async {
    await _store.setDouble(_dotOpacityKey, value.clamp(0.2, 1.0));
  }

  // --- Dot top offset ---
  static const String _dotTopOffsetKey = 'dot_top_offset';
  static const double defaultDotTopOffset = 64.0;

  double get dotTopOffset {
    final double value =
        _store.getDouble(_dotTopOffsetKey) ?? defaultDotTopOffset;
    return value.clamp(0.0, 160.0);
  }

  Future<void> setDotTopOffset(double value) async {
    await _store.setDouble(_dotTopOffsetKey, value.clamp(0.0, 160.0));
  }

  // --- Toggles ---
  static const String _flipLockKey = 'flip_lock_enabled';
  static const String _volumeDoubleKey = 'volume_double_enabled';
  static const String _twoFingerKey = 'two_finger_enabled';
  static const String _threeFingerKey = 'three_finger_enabled';
  static const String _focusLossKey = 'focus_loss_enabled';
  static const String _backButtonLockKey = 'back_button_lock_enabled';
  static const String _clearCacheKey = 'clear_cache_on_switch';

  bool get flipLockEnabled =>
      _store.getBool(_flipLockKey) ?? true;

  Future<void> setFlipLockEnabled(bool value) async {
    await _store.setBool(_flipLockKey, value);
  }

  bool get volumeDoubleEnabled =>
      _store.getBool(_volumeDoubleKey) ?? true;

  Future<void> setVolumeDoubleEnabled(bool value) async {
    await _store.setBool(_volumeDoubleKey, value);
  }

  bool get twoFingerEnabled => _store.getBool(_twoFingerKey) ?? true;

  Future<void> setTwoFingerEnabled(bool value) async {
    await _store.setBool(_twoFingerKey, value);
  }

  bool get threeFingerEnabled => _store.getBool(_threeFingerKey) ?? true;

  Future<void> setThreeFingerEnabled(bool value) async {
    await _store.setBool(_threeFingerKey, value);
  }

  bool get focusLossEnabled => _store.getBool(_focusLossKey) ?? true;

  Future<void> setFocusLossEnabled(bool value) async {
    await _store.setBool(_focusLossKey, value);
  }

  bool get backButtonLockEnabled =>
      _store.getBool(_backButtonLockKey) ?? false;

  Future<void> setBackButtonLockEnabled(bool value) async {
    await _store.setBool(_backButtonLockKey, value);
  }

  bool get clearCacheOnSwitch =>
      _store.getBool(_clearCacheKey) ?? false;

  Future<void> setClearCacheOnSwitch(bool value) async {
    await _store.setBool(_clearCacheKey, value);
  }
}
