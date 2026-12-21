import 'dart:convert';

import 'package:codex_culinarium/core/cook_timers.dart';
import 'package:codex_culinarium/core/timer_alerts.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  TimerAlerts.off = true;

  CookTimer start(CookTimers timers, {int? step = 3, Duration d = const Duration(minutes: 40)}) => timers.start(
    recipeId: 'r1',
    recipeName: 'Lasagne',
    step: step,
    label: 'Schritt 4',
    alertTitle: 'Timer „Schritt 4“ ist abgelaufen.',
    duration: d,
  );

  test('Timer überstehen einen Neustart der App', () async {
    SharedPreferences.setMockInitialValues({});
    final a = await CookTimers.load();
    final t = start(a);
    start(a, step: null);
    a.toggle(t); // Pause
    final left = t.left;
    a.dispose();

    final b = await CookTimers.load();
    expect(b.all, hasLength(2));
    final r = b.all.first;
    expect(r.recipeId, 'r1');
    expect(r.step, 3);
    expect(r.paused, isTrue);
    expect(r.left.inMilliseconds, left.inMilliseconds);
    expect(b.all.last.step, isNull);
    expect(b.all.map((t) => t.id).toSet(), hasLength(2));
    b.toggle(r); // weiter
    expect(r.paused, isFalse);
    b.remove(r);
    b.dispose();

    final c = await CookTimers.load();
    expect(c.all, hasLength(1));
    c.dispose();
  });

  test('lange abgelaufene Timer fallen beim Start weg', () async {
    final old = DateTime.now().subtract(const Duration(hours: 13));
    final fresh = DateTime.now().subtract(const Duration(minutes: 1));
    Map<String, Object?> json(int id, DateTime ends) => {
      'id': id,
      'recipe': 'r1',
      'name': 'Lasagne',
      'step': 0,
      'label': 'Schritt 1',
      'title': 't',
      'total': 60000,
      'ends': ends.millisecondsSinceEpoch,
      'paused': null,
      'rang': false,
    };
    final a = await _withTimers([json(1, old), json(2, fresh)]);
    expect(a.all.map((t) => t.id), [2]);
    expect(a.all.single.done, isTrue);
    a.dispose();
  });

  test('neue Kennungen kollidieren nicht mit alten', () async {
    SharedPreferences.setMockInitialValues({});
    final a = await CookTimers.load();
    final first = start(a).id;
    a.dispose();
    final b = await CookTimers.load();
    expect(start(b).id, isNot(first));
    b.dispose();
  });
}

Future<CookTimers> _withTimers(List<Map<String, Object?>> list) async {
  SharedPreferences.setMockInitialValues({'cook_timers': _encode(list)});
  return CookTimers.load();
}

String _encode(List<Map<String, Object?>> list) => jsonEncode(list);
