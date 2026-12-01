import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import '../storage/portal_prefs.dart';

/// Settings screen for the protected web portal.
class PortalSettingsScreen extends StatefulWidget {
  const PortalSettingsScreen({super.key, this.webController});

  /// Optional controller of the live portal WebView, used to unregister any
  /// active ServiceWorkers when resetting all portal data.
  final InAppWebViewController? webController;

  @override
  State<PortalSettingsScreen> createState() => _PortalSettingsScreenState();
}

class _PortalSettingsScreenState extends State<PortalSettingsScreen> {
  final PortalPrefs _prefs = PortalPrefs.instance;
  static const MethodChannel _channel =
      MethodChannel('com.desi.parivarik_kahaniyan/system_guard');

  final TextEditingController _pinController = TextEditingController();
  final TextEditingController _newPinController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _pinController.text = _prefs.accessPin;
  }

  @override
  void dispose() {
    _pinController.dispose();
    _newPinController.dispose();
    super.dispose();
  }

  Future<void> _savePin() async {
    final String current = _pinController.text.trim();
    final String newPin = _newPinController.text.trim();

    if (current != _prefs.accessPin) {
      _showMessage('Current PIN is incorrect.');
      return;
    }
    if (newPin.length < 4) {
      _showMessage('New PIN must be at least 4 characters.');
      return;
    }

    await _prefs.setAccessPin(newPin);
    _pinController.text = newPin;
    _newPinController.clear();
    _showMessage('PIN updated.');
  }

  Future<void> _showMessage(String msg) async {
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          content: Text(msg),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('OK'),
            ),
          ],
        );
      },
    );
  }

  Future<void> _reloadPortal() async {
    Navigator.pop(context, 'reload');
  }

  Future<void> _resetAllData() async {
    final bool? confirm = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: const Text('Reset All Portal Data?'),
          content: const Text(
            'This will clear all cookies, local storage, and cache for the portal. Continue?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Reset'),
            ),
          ],
        );
      },
    );

    if (confirm != true) return;

    try {
      await CookieManager.instance().deleteAllCookies();
      await _channel.invokeMethod<void>('flushCookies');
      await WebStorageManager.instance().deleteAllData();
      await InAppWebViewController.clearAllCache();

      // Unregister any active ServiceWorkers.
      final InAppWebViewController? controller = widget.webController;
      if (controller != null) {
        try {
          await controller.evaluateJavascript(
            source: r'''
              (function () {
                try {
                  if (navigator.serviceWorker && navigator.serviceWorker.getRegistrations) {
                    navigator.serviceWorker.getRegistrations().then(function (rs) {
                      rs.forEach(function (r) {
                        try { r.unregister(); } catch (e) {}
                      });
                    });
                  }
                } catch (e) {}
              })();
            ''',
          );
        } catch (_) {}
      }
    } catch (_) {}

    if (!mounted) return;
    Navigator.pop(context, 'reset');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Portal Settings'),
        backgroundColor: Colors.deepOrange,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // PIN section
          const SectionHeader(title: 'Access PIN'),
          TextField(
            controller: _pinController,
            decoration: const InputDecoration(labelText: 'Current PIN'),
            obscureText: true,
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _newPinController,
            decoration: const InputDecoration(labelText: 'New PIN (min 4 chars)'),
            obscureText: true,
          ),
          const SizedBox(height: 8),
          ElevatedButton(
            onPressed: _savePin,
            child: const Text('Save PIN'),
          ),
          const Divider(height: 32),

          // Sliders
          const SectionHeader(title: 'Sensitivity & Timeouts'),
          SliderTile(
            title: 'Auto-Lock Timeout',
            value: _prefs.autoLockSeconds.toDouble(),
            min: 15,
            max: 600,
            divisions: 117,
            label: '${_prefs.autoLockSeconds}s',
            onChanged: (double v) {
              setState(() {
                _prefs.setAutoLockSeconds(v.round());
              });
            },
          ),
          SliderTile(
            title: 'Shake Sensitivity',
            value: _prefs.shakeThreshold,
            min: 2.5,
            max: 20.0,
            divisions: 35,
            label: _prefs.shakeThreshold.toStringAsFixed(1),
            onChanged: (double v) {
              setState(() {
                _prefs.setShakeThreshold(v);
              });
            },
          ),
          SliderTile(
            title: 'Dot Opacity',
            value: _prefs.dotOpacity,
            min: 0.2,
            max: 1.0,
            divisions: 16,
            label: _prefs.dotOpacity.toStringAsFixed(2),
            onChanged: (double v) {
              setState(() {
                _prefs.setDotOpacity(v);
              });
            },
          ),
          SliderTile(
            title: 'Dot Top Offset',
            value: _prefs.dotTopOffset,
            min: 0,
            max: 160,
            divisions: 32,
            label: '${_prefs.dotTopOffset.round()}px',
            onChanged: (double v) {
              setState(() {
                _prefs.setDotTopOffset(v);
              });
            },
          ),
          const Divider(height: 32),

          // Toggles
          const SectionHeader(title: 'Quick-Switch Triggers'),
          ToggleTile(
            title: 'Face-Down Flip Lock',
            value: _prefs.flipLockEnabled,
            onChanged: (bool v) {
              setState(() {
                _prefs.setFlipLockEnabled(v);
              });
            },
          ),
          ToggleTile(
            title: 'Double-Press Volume Down Lock',
            value: _prefs.volumeDoubleEnabled,
            onChanged: (bool v) {
              setState(() {
                _prefs.setVolumeDoubleEnabled(v);
              });
            },
          ),
          ToggleTile(
            title: 'Two-Finger Swipe Lock',
            value: _prefs.twoFingerEnabled,
            onChanged: (bool v) {
              setState(() {
                _prefs.setTwoFingerEnabled(v);
              });
            },
          ),
          ToggleTile(
            title: 'Three-Finger Tap Lock',
            value: _prefs.threeFingerEnabled,
            onChanged: (bool v) {
              setState(() {
                _prefs.setThreeFingerEnabled(v);
              });
            },
          ),
          ToggleTile(
            title: 'Notification Shade / Focus-Loss Lock',
            value: _prefs.focusLossEnabled,
            onChanged: (bool v) {
              setState(() {
                _prefs.setFocusLossEnabled(v);
              });
            },
          ),
          ToggleTile(
            title: 'System Back Button Lock',
            value: _prefs.backButtonLockEnabled,
            onChanged: (bool v) {
              setState(() {
                _prefs.setBackButtonLockEnabled(v);
              });
            },
          ),
          ToggleTile(
            title: 'Clear media cache on quick-switch',
            value: _prefs.clearCacheOnSwitch,
            onChanged: (bool v) {
              setState(() {
                _prefs.setClearCacheOnSwitch(v);
              });
            },
          ),
          const Divider(height: 32),

          // Actions
          const SectionHeader(title: 'Actions'),
          ElevatedButton.icon(
            onPressed: _reloadPortal,
            icon: const Icon(Icons.refresh),
            label: const Text('Reload Portal Page'),
          ),
          const SizedBox(height: 8),
          ElevatedButton.icon(
            onPressed: _resetAllData,
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            icon: const Icon(Icons.delete_forever),
            label: const Text('Reset All Portal Data'),
          ),
        ],
      ),
    );
  }
}

class SectionHeader extends StatelessWidget {
  final String title;
  const SectionHeader({super.key, required this.title});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Text(
        title,
        style: const TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.bold,
          color: Colors.deepOrange,
        ),
      ),
    );
  }
}

class SliderTile extends StatelessWidget {
  final String title;
  final double value;
  final double min;
  final double max;
  final int divisions;
  final String label;
  final ValueChanged<double> onChanged;

  const SliderTile({
    super.key,
    required this.title,
    required this.value,
    required this.min,
    required this.max,
    required this.divisions,
    required this.label,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(title, style: const TextStyle(fontWeight: FontWeight.w500)),
            Text(label, style: const TextStyle(color: Colors.grey)),
          ],
        ),
        Slider(
          value: value,
          min: min,
          max: max,
          divisions: divisions,
          label: label,
          onChanged: onChanged,
        ),
      ],
    );
  }
}

class ToggleTile extends StatelessWidget {
  final String title;
  final bool value;
  final ValueChanged<bool> onChanged;

  const ToggleTile({
    super.key,
    required this.title,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return SwitchListTile(
      title: Text(title),
      value: value,
      onChanged: onChanged,
      activeThumbColor: Colors.deepOrange,
    );
  }
}
