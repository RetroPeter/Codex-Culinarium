import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'timer_alerts.dart';

/// Ein Küchentimer. Er zählt an der Uhrzeit entlang, nicht an einem Takt:
/// so stimmt er auch, wenn die App eine Weile im Hintergrund war.
class CookTimer {
  CookTimer({
    required this.id,
    required this.recipeId,
    required this.recipeName,
    required this.step,
    required this.label,
    required this.alertTitle,
    required this.total,
    DateTime? endsAt,
    Duration? pausedLeft,
    this.rang = false,
  }) : _endsAt = endsAt ?? DateTime.now().add(total),
       _pausedLeft = pausedLeft;

  factory CookTimer.fromJson(Map<String, dynamic> j) => CookTimer(
    id: j['id'] as int,
    recipeId: j['recipe'] as String,
    recipeName: j['name'] as String? ?? '',
    step: j['step'] as int?,
    label: j['label'] as String? ?? '',
    alertTitle: j['title'] as String? ?? '',
    total: Duration(milliseconds: j['total'] as int),
    endsAt: DateTime.fromMillisecondsSinceEpoch(j['ends'] as int),
    pausedLeft: j['paused'] == null ? null : Duration(milliseconds: j['paused'] as int),
    rang: j['rang'] as bool? ?? false,
  );

  /// Auch die Kennung der Systembenachrichtigung
  final int id;
  final String recipeId;
  final String recipeName;

  /// Schritt im Rezept (ab 0); null bei einem eigenen Timer
  final int? step;
  final String label;
  final String alertTitle;
  final Duration total;
  DateTime _endsAt;
  Duration? _pausedLeft;
  bool rang;

  bool get paused => _pausedLeft != null;
  Duration get left => _pausedLeft ?? _endsAt.difference(DateTime.now());
  bool get done => left <= Duration.zero;
  DateTime get endsAt => _endsAt;

  /// Abgelaufener Anteil, 0 bis 1
  double get progress =>
      total.inMilliseconds == 0 ? 1 : (1 - left.inMilliseconds / total.inMilliseconds).clamp(0.0, 1.0);

  void _toggle() {
    if (paused) {
      _endsAt = DateTime.now().add(_pausedLeft!);
      _pausedLeft = null;
    } else {
      _pausedLeft = left;
    }
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'recipe': recipeId,
    'name': recipeName,
    'step': step,
    'label': label,
    'title': alertTitle,
    'total': total.inMilliseconds,
    'ends': _endsAt.millisecondsSinceEpoch,
    'paused': _pausedLeft?.inMilliseconds,
    'rang': rang,
  };
}

/// Alle Küchentimer der App. Sie bleiben über Schritte, Seiten und einen Neustart
/// der App hinweg erhalten, bis man sie entfernt. Läuft einer ab, während die App
/// zu ist, meldet sich das System mit einer Benachrichtigung.
class CookTimers extends ChangeNotifier {
  CookTimers._(this._prefs) {
    _restore();
  }

  static Future<CookTimers> load() async => CookTimers._(await SharedPreferences.getInstance());

  static const _key = 'cook_timers';
  static const _nextKey = 'cook_timer_next';

  /// Abgelaufene Timer, die so lange niemand weggeräumt hat, fallen beim Start weg.
  static const _forget = Duration(hours: 12);

  /// Später als das bemerkt (App war im Hintergrund): die Systembenachrichtigung kam schon.
  static const _late = Duration(seconds: 5);

  final SharedPreferences _prefs;
  final List<CookTimer> _all = [];
  Timer? _tick;

  /// Wird aufgerufen, wenn ein Timer bei offener App abläuft
  void Function(CookTimer timer)? onRing;

  List<CookTimer> get all => List.unmodifiable(_all);

  void _restore() {
    final raw = _prefs.getString(_key);
    if (raw == null) return;
    try {
      for (final j in jsonDecode(raw) as List) {
        _all.add(CookTimer.fromJson(j as Map<String, dynamic>));
      }
    } catch (_) {
      _all.clear();
    }
    final now = DateTime.now();
    _all.removeWhere((t) => t.done && now.difference(t.endsAt) > _forget);
    // Mit Systembenachrichtigung hat sich ein abgelaufener Timer schon gemeldet;
    // im Browser gibt es keine, dort klingelt er beim nächsten Takt nach.
    if (TimerAlerts.supported) {
      for (final t in _all) {
        if (t.done) t.rang = true;
      }
    }
    _save();
    _run();
  }

  void _save() => _prefs.setString(_key, jsonEncode([for (final t in _all) t.toJson()]));

  int _nextId() {
    final id = _prefs.getInt(_nextKey) ?? 1;
    _prefs.setInt(_nextKey, id >= 1 << 30 ? 1 : id + 1);
    return id;
  }

  CookTimer start({
    required String recipeId,
    required String recipeName,
    required int? step,
    required String label,
    required String alertTitle,
    required Duration duration,
  }) {
    final t = CookTimer(
      id: _nextId(),
      recipeId: recipeId,
      recipeName: recipeName,
      step: step,
      label: label,
      alertTitle: alertTitle,
      total: duration,
    );
    _all.add(t);
    _changed();
    unawaited(_schedule(t));
    return t;
  }

  /// Pause bzw. weiter; ein abgelaufener Timer wird dabei entfernt.
  void toggle(CookTimer t) {
    if (t.done) return remove(t);
    t._toggle();
    unawaited(TimerAlerts.cancel(t.id));
    if (!t.paused) unawaited(_schedule(t));
    _changed();
  }

  void remove(CookTimer t) {
    unawaited(TimerAlerts.cancel(t.id));
    _all.remove(t);
    _changed();
  }

  Future<void> _schedule(CookTimer t) async {
    if (t.paused || t.done) return;
    await TimerAlerts.schedule(t.id, t.endsAt, t.alertTitle, t.recipeName);
  }

  void _changed() {
    _save();
    _run();
    notifyListeners();
  }

  /// Takt nur, solange ein Timer läuft
  void _run() {
    final running = _all.any((t) => !t.paused && !t.rang);
    if (!running) {
      _tick?.cancel();
      _tick = null;
    } else {
      _tick ??= Timer.periodic(const Duration(milliseconds: 500), (_) => _onTick());
    }
  }

  void _onTick() {
    var rang = false;
    for (final t in _all) {
      if (t.done && !t.rang) {
        t.rang = true;
        rang = true;
        final noticed = TimerAlerts.supported && DateTime.now().difference(t.endsAt) >= _late;
        if (!noticed) unawaited(_ring(t));
      }
    }
    if (rang) {
      _save();
      _run();
    }
    notifyListeners();
  }

  /// Klingeln bei offener App: Systemton und Vibration
  Future<void> _ring(CookTimer t) async {
    unawaited(TimerAlerts.cancel(t.id));
    onRing?.call(t);
    for (var i = 0; i < 3; i++) {
      SystemSound.play(SystemSoundType.alert);
      HapticFeedback.heavyImpact();
      await Future<void>.delayed(const Duration(milliseconds: 700));
    }
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }
}
