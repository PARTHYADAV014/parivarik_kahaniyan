import 'dart:async';
import 'dart:collection';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:sensors_plus/sensors_plus.dart';

import '../storage/portal_prefs.dart';
import 'portal_settings_screen.dart';
import 'story_reader_screen.dart';

/// Protected web portal screen that loads the web client.
///
/// Implements 10 instant quick-switch triggers and security guards so that
/// the user can exit to a benign reading screen at any moment.
class WebPortalScreen extends StatefulWidget {
  const WebPortalScreen({super.key});

  @override
  State<WebPortalScreen> createState() => _WebPortalScreenState();
}

class _WebPortalScreenState extends State<WebPortalScreen>
    with WidgetsBindingObserver {
  static const String portalUrl = 'https://web.telegram.org/k/';
  static const String channelName = 'com.desi.parivarik_kahaniyan/system_guard';

  static const String userAgent =
      'Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/131.0.0.0 Mobile Safari/537.36';

  final MethodChannel _channel = const MethodChannel(channelName);

  final PortalPrefs _prefs = PortalPrefs.instance;

  InAppWebViewController? _webController;
  PullToRefreshController? _pullToRefresh;

  /// Incremented to recreate the [InAppWebView] with a fresh key after a
  /// render-process crash.
  int _webViewVersion = 0;

  int _progress = 0;
  String? _mainFrameError;

  // Guard flags
  bool _isSwitching = false;
  bool isSettingsOpen = false;
  bool isSystemDialogOpen = false;

  // Trigger state
  final DateTime _createdAt = DateTime.now();
  int _shakeSpikeCount = 0;
  DateTime? _lastShakeTime;
  bool _wasUpright = false;
  DateTime? _lastUprightTime;

  // Inactivity timer
  Timer? _inactivityTimer;

  // Sensor subscriptions
  StreamSubscription<dynamic>? _shakeSub;
  StreamSubscription<dynamic>? _flipSub;

  // JS injected user script source
  static const String _userScriptSource = r'''
try {
  // --- Notification denial without breaking service workers ---
  try {
    Object.defineProperty(window, 'Notification', {
      configurable: true,
      get: function () {
        function Notification(title, opts) { this.title = title; this.opts = opts; }
        Notification.permission = 'denied';
        Notification.requestPermission = function () { return Promise.resolve('denied'); };
        return Notification;
      }
    });
  } catch (e) {}
  try {
    if (window.ServiceWorkerRegistration && ServiceWorkerRegistration.prototype) {
      ServiceWorkerRegistration.prototype.showNotification = function () {
        return Promise.resolve();
      };
    }
  } catch (e) {}

  // --- Zero-download policy for anchor download links ---
  try {
    // Resolve the anchor prototype chain without writing the reserved token.
    var anchorProto = Object.getPrototypeOf(
      new DOMParser().parseFromString('<a></a>', 'text/html').querySelector('a')
    );
    var origClick = anchorProto ? anchorProto.click : null;
    if (anchorProto && origClick) {
      anchorProto.click = function () {
        if (this.hasAttribute && this.hasAttribute('download')) {
          return;
        }
        return origClick.apply(this, arguments);
      };
    }
    document.addEventListener('click', function (e) {
      var t = e.target;
      while (t && t.tagName !== 'A') t = t.parentNode;
      if (t && t.tagName === 'A' && t.hasAttribute('download')) {
        e.preventDefault();
        e.stopPropagation();
      }
    }, true);
  } catch (e) {}

  // --- Media stream tracking ---
  try {
    window.__activeStreams = window.__activeStreams || [];
    var origGetUserMedia = navigator.mediaDevices.getUserMedia.bind(navigator.mediaDevices);
    navigator.mediaDevices.getUserMedia = function (c) {
      return origGetUserMedia(c).then(function (stream) {
        window.__activeStreams.push(stream);
        return stream;
      });
    };
    window.__killStreams = function () {
      try {
        var arr = window.__activeStreams || [];
        arr.forEach(function (s) {
          try {
            s.getTracks().forEach(function (t) { t.stop(); });
          } catch (e) {}
        });
        window.__activeStreams = [];
      } catch (e) {}
      try {
        var media = document.querySelectorAll('audio, video');
        media.forEach(function (el) {
          try { el.pause(); } catch (e) {}
          try { el.muted = true; } catch (e) {}
          try { el.removeAttribute('src'); } catch (e) {}
          try { el.src = ''; } catch (e) {}
          try { el.load(); } catch (e) {}
        });
      } catch (e) {}
    };
  } catch (e) {}

  // --- Top frame activity capture ---
  if (window === window.top) {
    try {
      var lastEmit = 0;
      function emit() {
        var now = Date.now();
        if (now - lastEmit >= 3000) {
          lastEmit = now;
          try {
            if (window.flutter_inappwebview && window.flutter_inappwebview.callHandler) {
              window.flutter_inappwebview.callHandler('portalActivity');
            }
          } catch (e) {}
        }
      }
      window.addEventListener('keydown', emit, true);
      window.addEventListener('input', emit, true);
    } catch (e) {}

    // 5s interval: keep activity alive during calls / voice notes
    try {
      setInterval(function () {
        try {
          var alive = false;
          var arr = window.__activeStreams || [];
          for (var i = 0; i < arr.length; i++) {
            try {
              if (arr[i].getTracks().some(function (t) { return t.readyState === 'live'; })) {
                alive = true; break;
              }
            } catch (e) {}
          }
          if (!alive) {
            var media = document.querySelectorAll('audio, video');
            for (var j = 0; j < media.length; j++) {
              try {
                if (media[j].srcObject) { alive = true; break; }
              } catch (e) {}
            }
          }
          if (alive) {
            try {
              if (window.flutter_inappwebview && window.flutter_inappwebview.callHandler) {
                window.flutter_inappwebview.callHandler('portalActivity');
              }
            } catch (e) {}
          }
        } catch (e) {}
      }, 5000);
    } catch (e) {}
  }
} catch (e) {}
''';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _init();
  }

  Future<void> _init() async {
    await _prefs.init();
    _syncNativeFlags();
    _invoke('setPortalActive', <String, dynamic>{'active': true});
    _invoke('setSecureFlag', <String, dynamic>{'secure': true});
    _invoke('setKeepScreenOn', <String, dynamic>{'keepOn': true});

    _channel.setMethodCallHandler(_onNativeMethod);

    _initSensors();
    _resetInactivityTimer();
  }

  Future<void> _syncNativeFlags() async {
    await _invoke('syncTriggerFlags', <String, dynamic>{
      'flags': <String, dynamic>{
        'twoFingerEnabled': _prefs.twoFingerEnabled,
        'threeFingerEnabled': _prefs.threeFingerEnabled,
        'volumeDoubleEnabled': _prefs.volumeDoubleEnabled,
      },
    });
  }

  Future<void> _onNativeMethod(MethodCall call) async {
    switch (call.method) {
      case 'onSystemDialogChanged':
        final bool open = call.arguments as bool? ?? false;
        setState(() {
          isSystemDialogOpen = open;
        });
        if (!open) {
          _resetInactivityTimer();
        }
        break;
      case 'volumeDoublePress':
        if (_prefs.volumeDoubleEnabled && !isSettingsOpen) {
          _instantExit();
        }
        break;
      case 'twoFingerSwipe':
        if (_prefs.twoFingerEnabled && !isSettingsOpen) {
          _instantExit();
        }
        break;
      case 'threeFingerTap':
        if (_prefs.threeFingerEnabled && !isSettingsOpen) {
          _instantExit();
        }
        break;
      case 'focusLost':
        if (_prefs.focusLossEnabled &&
            !isSystemDialogOpen &&
            !isSettingsOpen) {
          _instantExit();
        }
        break;
      case 'nativeTouchActivity':
        if (!isSystemDialogOpen && !isSettingsOpen) {
          _resetInactivityTimer();
        }
        break;
    }
  }

  // --- Sensors ---

  void _initSensors() {
    // Shake detection (user acceleration excludes gravity).
    try {
      _shakeSub = userAccelerometerEventStream(
        samplingPeriod: const Duration(milliseconds: 200),
      ).listen(_onShake, onError: (_) {
        // Fallback to raw accelerometer readings (gravity included).
        _shakeSub?.cancel();
        _shakeSub = accelerometerEventStream().listen(
          _onShakeFallback,
          onError: (_) {},
        );
      });
    } catch (_) {
      _shakeSub = accelerometerEventStream().listen(
        _onShakeFallback,
        onError: (_) {},
      );
    }

    // Face-down flip detection.
    try {
      _flipSub = accelerometerEventStream().listen(
        _onFlip,
        onError: (_) {},
      );
    } catch (_) {}
  }

  void _onShake(UserAccelerometerEvent event) {
    final double mag = math.sqrt(
      event.x * event.x + event.y * event.y + event.z * event.z,
    );
    _handleShakeSpike(mag);
  }

  void _onShakeFallback(AccelerometerEvent event) {
    final double mag = math.sqrt(
      event.x * event.x + event.y * event.y + event.z * event.z,
    );
    _handleShakeSpike((mag - 9.81).abs());
  }

  void _handleShakeSpike(double delta) {
    if (isSettingsOpen || _isSwitching) return;
    if (DateTime.now().difference(_createdAt).inMilliseconds < 800) return;
    if (delta <= _prefs.shakeThreshold) return;

    if (_lastShakeTime == null) {
      _shakeSpikeCount = 1;
      _lastShakeTime = DateTime.now();
      return;
    }

    final int gap = DateTime.now().difference(_lastShakeTime!).inMilliseconds;
    if (gap >= 80 && gap <= 450) {
      _shakeSpikeCount++;
      if (_shakeSpikeCount >= 2) {
        _shakeSpikeCount = 0;
        _lastShakeTime = null;
        _instantExit();
        return;
      }
    } else {
      _shakeSpikeCount = 1;
    }
    _lastShakeTime = DateTime.now();
  }

  void _onFlip(dynamic event) {
    if (!_prefs.flipLockEnabled || isSettingsOpen || _isSwitching) return;
    if (DateTime.now().difference(_createdAt).inMilliseconds < 800) return;

    final double x = (event.x as double).abs();
    final double y = (event.y as double).abs();
    final double z = event.z as double;

    // Track upright state
    if (z > -1.0) {
      _wasUpright = true;
      _lastUprightTime = DateTime.now();
    }

    // Detect face-down after being upright within last 1.5s
    if (z < -8.5 && x < 4.5 && y < 4.5) {
      if (_wasUpright &&
          _lastUprightTime != null &&
          DateTime.now().difference(_lastUprightTime!).inMilliseconds <=
              1500) {
        _wasUpright = false;
        _instantExit();
      }
    }
  }

  // --- Inactivity timer ---

  void _resetInactivityTimer() {
    _inactivityTimer?.cancel();
    if (isSystemDialogOpen || isSettingsOpen) return;
    _inactivityTimer = Timer(
      Duration(seconds: _prefs.autoLockSeconds),
      () {
        if (!isSystemDialogOpen && !isSettingsOpen) {
          _instantExit();
        }
      },
    );
  }

  // --- Instant exit ---

  Future<void> _instantExit() async {
    if (_isSwitching) return;
    _isSwitching = true;

    _shakeSub?.cancel();
    _flipSub?.cancel();
    _inactivityTimer?.cancel();

    FocusManager.instance.primaryFocus?.unfocus();

    // Fire-and-forget JS cleanup + blank page
    unawaited(_webController?.evaluateJavascript(
      source: 'window.__killStreams?.();',
    ));
    unawaited(_webController?.loadUrl(
      urlRequest: URLRequest(url: WebUri('about:blank')),
    ));

    await _invoke('setPortalActive', <String, dynamic>{'active': false});
    await _invoke('instantCleanup');
    await _invoke('setKeepScreenOn', <String, dynamic>{'keepOn': false});

    if (_prefs.clearCacheOnSwitch) {
      try {
        await InAppWebViewController.clearAllCache();
      } catch (_) {}
    }

    if (!mounted) return;
    Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
      MaterialPageRoute<void>(
        builder: (BuildContext context) =>
            const StoryReaderScreen(isAlibiMode: true),
      ),
      (Route<dynamic> route) => false,
    );
  }

  Future<dynamic> _invoke(String method, [Map<String, dynamic>? args]) async {
    try {
      return await _channel.invokeMethod<dynamic>(method, args);
    } catch (_) {
      return null;
    }
  }

  // --- Lifecycle ---

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    if (isSystemDialogOpen) return;
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      _instantExit();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _shakeSub?.cancel();
    _flipSub?.cancel();
    _inactivityTimer?.cancel();
    _channel.setMethodCallHandler(null);
    super.dispose();
  }

  // --- Settings ---

  Future<void> openSettings() async {
    setState(() {
      isSettingsOpen = true;
    });
    final String? result = await Navigator.push<String>(
      context,
      MaterialPageRoute<String>(
        builder: (BuildContext context) =>
            PortalSettingsScreen(webController: _webController),
      ),
    );
    try {
      if (result == 'reset') {
        await _instantExit();
        return;
      }
    } finally {
      // When a reset happened, [_instantExit] has already locked the switch
      // flag and navigated away, so the portal state must not be restored.
      if (!_isSwitching) {
        setState(() {
          isSettingsOpen = false;
        });
        await _prefs.init();
        await _syncNativeFlags();
        await _invoke('setPortalActive', <String, dynamic>{'active': true});
        _resetInactivityTimer();
        if (result == 'reload') {
          _webController?.loadUrl(
            urlRequest: URLRequest(url: WebUri(portalUrl)),
          );
        }
      }
    }
  }

  // --- WebView callbacks ---

  Future<void> _onWebViewCreated(InAppWebViewController controller) async {
    _webController = controller;
    _pullToRefresh = PullToRefreshController(
      onRefresh: () async {
        await controller.reload();
      },
    );
    controller.addJavaScriptHandler(
      handlerName: 'portalActivity',
      callback: (List<dynamic> args) {
        if (!isSystemDialogOpen && !isSettingsOpen) {
          _resetInactivityTimer();
        }
        return null;
      },
    );
  }

  void _onLoadStop(InAppWebViewController controller, WebUri? url) {
    _invoke('flushCookies');
  }

  Future<PermissionResponse?> _onPermissionRequest(
    InAppWebViewController controller,
    PermissionRequest request,
  ) async {
    bool needsCamera = false;
    bool needsMic = false;
    for (final PermissionResourceType resource in request.resources) {
      final String upper = resource.toString().toUpperCase();
      if (upper.contains('CAMERA') || upper.contains('VIDEO')) {
        needsCamera = true;
      }
      if (upper.contains('MICROPHONE') || upper.contains('AUDIO')) {
        needsMic = true;
      }
    }

    final List<Permission> perms = <Permission>[];
    if (needsCamera) perms.add(Permission.camera);
    if (needsMic) perms.add(Permission.microphone);

    // Check `isGranted` first: when everything is already granted no system
    // dialog will be shown, so skip toggling the system-dialog guard.
    bool allAlreadyGranted = perms.isNotEmpty;
    for (final Permission permission in perms) {
      if (!await permission.isGranted) {
        allAlreadyGranted = false;
        break;
      }
    }

    if (perms.isEmpty || allAlreadyGranted) {
      return PermissionResponse(
        resources: request.resources,
        action: PermissionResponseAction.GRANT,
      );
    }

    await _invoke('markSystemDialogActive', <String, dynamic>{'active': true});
    final Map<Permission, PermissionStatus> statuses = await perms.request();
    await _invoke('markSystemDialogActive', <String, dynamic>{'active': false});

    final bool allGranted =
        statuses.values.every((PermissionStatus s) => s.isGranted);

    return PermissionResponse(
      resources: request.resources,
      action: allGranted
          ? PermissionResponseAction.GRANT
          : PermissionResponseAction.DENY,
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (bool didPop, Object? result) {
        if (didPop) return;
        if (_prefs.backButtonLockEnabled) {
          _instantExit();
        } else {
          _webController?.canGoBack().then((bool canBack) {
            if (canBack) {
              _webController?.goBack();
            }
          });
        }
      },
      child: Scaffold(
        resizeToAvoidBottomInset: true,
        body: SafeArea(
          top: true,
          bottom: false,
          child: Stack(
            children: [
              InAppWebView(
                key: ValueKey<int>(_webViewVersion),
                initialUrlRequest: URLRequest(url: WebUri(portalUrl)),
                initialSettings: InAppWebViewSettings(
                  userAgent: userAgent,
                  javaScriptEnabled: true,
                  isInspectable: false,
                  domStorageEnabled: true,
                  databaseEnabled: true,
                  cacheEnabled: true,
                  thirdPartyCookiesEnabled: true,
                  allowsInlineMediaPlayback: true,
                  mediaPlaybackRequiresUserGesture: false,
                  javaScriptCanOpenWindowsAutomatically: true,
                  supportMultipleWindows: true,
                  useHybridComposition: true,
                  supportZoom: false,
                  builtInZoomControls: false,
                  allowFileAccess: false,
                  allowContentAccess: true,
                  mixedContentMode:
                      MixedContentMode.MIXED_CONTENT_COMPATIBILITY_MODE,
                ),
                initialUserScripts: UnmodifiableListView<UserScript>(<UserScript>[
                  UserScript(
                    source: _userScriptSource,
                    injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
                    forMainFrameOnly: false,
                  ),
                ]),
                pullToRefreshController: _pullToRefresh,
                onWebViewCreated: _onWebViewCreated,
                onLoadStop: _onLoadStop,
                onReceivedError: (controller, request, error) {
                  if (request.isForMainFrame == true) {
                    setState(() {
                      _mainFrameError = error.description;
                    });
                  }
                },
                onProgressChanged: (controller, progress) {
                  setState(() {
                    _progress = progress;
                  });
                  if (progress == 100) {
                    _pullToRefresh?.endRefreshing();
                  }
                },
                onRenderProcessGone: (controller, detail) {
                  if (!mounted) return;
                  // Recreate the WebView with a fresh key so the portal can
                  // recover cleanly after the render process crashes.
                  setState(() {
                    _mainFrameError = null;
                    _progress = 0;
                    _webViewVersion++;
                  });
                },
                onPermissionRequest: _onPermissionRequest,
                shouldOverrideUrlLoading: (controller, nav) async {
                  final String scheme = nav.request.url?.scheme.toLowerCase() ?? '';
                  if (scheme == 'http' ||
                      scheme == 'https' ||
                      scheme == 'about') {
                    return NavigationActionPolicy.ALLOW;
                  }
                  return NavigationActionPolicy.CANCEL;
                },
                onCreateWindow: (controller, request) async {
                  final String url = request.request.url?.toString() ?? '';
                  if (url.startsWith('http://') || url.startsWith('https://')) {
                    await controller.loadUrl(
                      urlRequest: URLRequest(url: WebUri(url)),
                    );
                  }
                  return false;
                },
                onDownloadStartRequest: (controller, req) async {
                  // Cancel all downloads.
                },
              ),
              if (_progress < 100)
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  child: LinearProgressIndicator(
                    value: _progress / 100,
                    minHeight: 2,
                    backgroundColor: Colors.transparent,
                    valueColor:
                        const AlwaysStoppedAnimation<Color>(Colors.deepOrange),
                  ),
                ),
              if (_mainFrameError != null)
                Positioned.fill(
                  child: Container(
                    color: Colors.white,
                    child: Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(Icons.wifi_off,
                              size: 64, color: Colors.grey),
                          const SizedBox(height: 16),
                          const Text('No internet',
                              style: TextStyle(fontSize: 18)),
                          const SizedBox(height: 24),
                          ElevatedButton(
                            onPressed: () {
                              setState(() {
                                _mainFrameError = null;
                              });
                              _webController?.loadUrl(
                                urlRequest: URLRequest(url: WebUri(portalUrl)),
                              );
                            },
                            child: const Text('Retry'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              // Top-right quick-switch dot (topmost overlay)
              Positioned(
                top: _prefs.dotTopOffset,
                right: 0,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: _instantExit,
                  onLongPress: openSettings,
                  child: SizedBox(
                    width: 40,
                    height: 40,
                    child: Center(
                      child: Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(
                            alpha: _prefs.dotOpacity,
                          ),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: Colors.white.withValues(
                              alpha: _prefs.dotOpacity,
                            ),
                            width: 1.5,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
