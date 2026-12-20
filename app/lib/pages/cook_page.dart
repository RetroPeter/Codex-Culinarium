import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../core/format.dart';
import '../core/models.dart' hide Step;
import '../core/timer_alerts.dart';
import '../core/scope.dart';
import '../l10n/app_localizations.dart';
import '../theme/theme.dart';
import '../widgets/common.dart';
import 'recipe_page.dart' show StepText;

/// Ein laufender Küchentimer
class CookTimer {
  CookTimer(this.label, this.total) : _endsAt = DateTime.now().add(total);

  final String label;
  final Duration total;
  DateTime? _endsAt;
  Duration? _pausedLeft;
  bool rang = false;

  /// Geplante Systembenachrichtigung
  int? alertId;

  DateTime? get endsAt => paused ? null : _endsAt;

  bool get paused => _pausedLeft != null;
  Duration get left => _pausedLeft ?? _endsAt!.difference(DateTime.now());
  bool get done => left <= Duration.zero;

  void toggle() {
    if (paused) {
      _endsAt = DateTime.now().add(_pausedLeft!);
      _pausedLeft = null;
    } else {
      _pausedLeft = left;
    }
  }
}

/// Kochmodus: ein Schritt groß, die Zutaten dieses Schritts mit Menge, Timer oben,
/// Weiter doppelt so groß wie Zurück. Der Bildschirm bleibt an.
class CookPage extends StatefulWidget {
  const CookPage({super.key, required this.recipe, required this.factor});

  final Recipe recipe;
  final double factor;

  @override
  State<CookPage> createState() => _CookPageState();
}

class _CookPageState extends State<CookPage> {
  int _step = 0;
  final List<CookTimer> _timers = [];
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (context.settings.keepScreenOn) WakelockPlus.enable().catchError((_) {});
    });
    _tick = Timer.periodic(const Duration(milliseconds: 500), (_) => _onTick());
  }

  @override
  void dispose() {
    _tick?.cancel();
    for (final t in _timers) {
      TimerAlerts.cancel(t.alertId);
    }
    WakelockPlus.disable().catchError((_) {});
    super.dispose();
  }

  void _onTick() {
    if (_timers.isEmpty) return;
    for (final t in _timers) {
      if (t.done && !t.rang) {
        t.rang = true;
        _ring(t);
      }
    }
    setState(() {});
  }

  /// Klingeln: Systemton und Vibration, dazu ein Hinweis
  Future<void> _ring(CookTimer t) async {
    TimerAlerts.cancel(t.alertId);
    for (var i = 0; i < 3; i++) {
      SystemSound.play(SystemSoundType.alert);
      HapticFeedback.heavyImpact();
      await Future<void>.delayed(const Duration(milliseconds: 700));
    }
    if (mounted) showMessage(context, L.of(context).timerDone(t.label));
  }

  Future<void> _startTimer(Duration d, String label) async {
    final t = CookTimer(label, d);
    setState(() => _timers.add(t));
    await _askAlerts();
    await _schedule(t);
  }

  /// Systembenachrichtigung zum Ablauf, damit der Timer auch bei gesperrtem Handy meldet
  Future<void> _schedule(CookTimer t) async {
    final at = t.endsAt;
    if (at == null || !TimerAlerts.supported || !mounted) return;
    final title = L.of(context).timerDone(t.label);
    t.alertId = await TimerAlerts.schedule(at, title, widget.recipe.name);
  }

  void _toggle(CookTimer t) {
    setState(t.toggle);
    TimerAlerts.cancel(t.alertId);
    t.alertId = null;
    if (!t.paused) _schedule(t);
  }

  void _remove(CookTimer t) {
    TimerAlerts.cancel(t.alertId);
    setState(() => _timers.remove(t));
  }

  /// Beim ersten Timer: Benachrichtigungen erlauben, unter Android einmal nach
  /// „Wecker und Erinnerungen“ fragen (sonst meldet sich der Timer evtl. verspätet).
  Future<void> _askAlerts() async {
    if (!TimerAlerts.supported) return;
    final st = context.settings;
    await TimerAlerts.requestPermission();
    if (st.exactAlarmAsked || await TimerAlerts.exactAllowed() || !mounted) return;
    await st.setExactAlarmAsked();
    if (!mounted) return;
    final l = L.of(context);
    if (await confirm(context, title: l.exactAlarmTitle, text: l.exactAlarmText, yes: l.allow)) {
      await TimerAlerts.requestExact();
    }
  }

  Future<void> _customTimer() async {
    final l = L.of(context);
    final text = await askText(context, title: l.newTimer, hint: l.minutesHint, ok: l.start);
    final minutes = double.tryParse((text ?? '').replaceAll(',', '.'));
    if (minutes == null || minutes <= 0 || minutes > 24 * 60) return;
    _startTimer(Duration(seconds: (minutes * 60).round()), l.timerLabel(formatNumber(minutes, decimal: l.decimal)));
  }

  Future<void> _finish() async {
    final l = L.of(context);
    final mark = await confirm(context, title: l.cookDoneTitle, text: l.cookDoneText, yes: l.markCooked);
    if (!mounted) return;
    if (mark) context.kitchen.cooked(widget.recipe.id);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final l = L.of(context);
    final p = context.pal;
    final r = widget.recipe;
    final steps = r.steps;
    final step = steps[_step];
    final last = _step == steps.length - 1;
    final used = mentions(step.text, r.ingredients).map((m) => m.$3).toSet().toList();
    final textStyle = TextStyle(
      fontFamily: serif,
      fontWeight: FontWeight.w600,
      fontSize: 25,
      height: 1.3,
      color: p.ink,
    );

    return Scaffold(
      body: SafeArea(
        child: Constrained(
          maxWidth: 720,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 4, 4, 0),
                child: Row(
                  children: [
                    IconButton(
                      icon: const Icon(Icons.close),
                      tooltip: l.close,
                      onPressed: () => Navigator.pop(context),
                    ),
                    Expanded(
                      child: Text(
                        l.stepOf(_step + 1, steps.length),
                        textAlign: TextAlign.center,
                        style: TextStyle(color: p.muted, fontSize: 13),
                      ),
                    ),
                    IconButton(icon: const Icon(Icons.timer_outlined), tooltip: l.newTimer, onPressed: _customTimer),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 4),
                child: Row(
                  children: [
                    for (var i = 0; i < steps.length; i++)
                      Expanded(
                        child: Container(
                          height: 4,
                          margin: const EdgeInsets.symmetric(horizontal: 2),
                          decoration: BoxDecoration(
                            color: i <= _step ? p.ink : p.line,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              if (_timers.isNotEmpty)
                SizedBox(
                  height: 66,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                    children: [
                      for (final t in _timers)
                        _TimerTile(
                          timer: t,
                          onTap: () => _toggle(t),
                          onRemove: () => _remove(t),
                        ),
                    ],
                  ),
                ),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (_step > 0)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
                          child: Text(
                            steps[_step - 1].text,
                            style: TextStyle(color: p.muted, fontSize: 14),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          color: p.card,
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: p.line),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            StepText(step: step, ingredients: r.ingredients, factor: widget.factor, style: textStyle),
                            if (used.isNotEmpty) ...[
                              const SizedBox(height: 16),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  for (final i in used)
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                      decoration: BoxDecoration(color: p.soft, borderRadius: BorderRadius.circular(10)),
                                      child: Text.rich(
                                        TextSpan(
                                          children: [
                                            TextSpan(
                                              text: amountText(i, widget.factor, decimal: l.decimal),
                                              style: const TextStyle(fontWeight: FontWeight.w600),
                                            ),
                                            TextSpan(text: ' ${i.food}'),
                                          ],
                                        ),
                                        style: const TextStyle(fontSize: 14),
                                      ),
                                    ),
                                ],
                              ),
                            ],
                            if (step.timerSeconds != null) ...[
                              const SizedBox(height: 16),
                              OutlinedButton.icon(
                                onPressed: () =>
                                    _startTimer(Duration(seconds: step.timerSeconds!), l.stepTimerLabel(_step + 1)),
                                icon: const Icon(Icons.timer_outlined, size: 18),
                                label: Text(l.startTimer(formatClock(Duration(seconds: step.timerSeconds!)))),
                              ),
                            ],
                          ],
                        ),
                      ),
                      if (!last)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(4, 14, 4, 0),
                          child: Text(
                            steps[_step + 1].text,
                            style: TextStyle(color: p.muted.withValues(alpha: 0.7), fontSize: 14),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                child: Row(
                  children: [
                    Expanded(
                      child: _BigButton(
                        icon: Icons.chevron_left,
                        label: l.back,
                        onTap: _step == 0 ? null : () => setState(() => _step--),
                        background: p.card,
                        foreground: p.ink,
                        border: p.line,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 2,
                      child: _BigButton(
                        icon: last ? Icons.check : Icons.chevron_right,
                        label: last ? l.done : l.next,
                        onTap: last ? _finish : () => setState(() => _step++),
                        background: p.button,
                        foreground: p.onButton,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BigButton extends StatelessWidget {
  const _BigButton({
    required this.icon,
    required this.label,
    required this.onTap,
    required this.background,
    required this.foreground,
    this.border,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final Color background;
  final Color foreground;
  final Color? border;

  @override
  Widget build(BuildContext context) => Material(
    color: onTap == null ? background.withValues(alpha: 0.5) : background,
    borderRadius: BorderRadius.circular(18),
    child: InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: onTap,
      child: Container(
        height: 84,
        decoration: border == null
            ? null
            : BoxDecoration(
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: border!),
              ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: onTap == null ? foreground.withValues(alpha: 0.35) : foreground, size: 28),
            Text(
              label,
              style: TextStyle(
                color: onTap == null ? foreground.withValues(alpha: 0.35) : foreground,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _TimerTile extends StatelessWidget {
  const _TimerTile({required this.timer, required this.onTap, required this.onRemove});

  final CookTimer timer;
  final VoidCallback onTap;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final done = timer.done;
    final bg = done ? p.accent : p.button;
    final fg = done ? Palette.navy : p.onButton;
    final l = L.of(context);
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Material(
        color: bg,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: done ? onRemove : onTap,
          onLongPress: onRemove,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(timer.label, style: TextStyle(fontSize: 11, color: fg.withValues(alpha: 0.8))),
                Text(
                  done ? l.timerFinished : formatClock(timer.left) + (timer.paused ? ' ‖' : ''),
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                    color: fg,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
