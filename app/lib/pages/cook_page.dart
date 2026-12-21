import 'dart:async';

import 'package:flutter/material.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../core/format.dart';
import '../core/models.dart' hide Step;
import '../core/cook_timers.dart';
import '../core/scope.dart';
import '../core/timer_alerts.dart';
import '../l10n/app_localizations.dart';
import '../theme/theme.dart';
import '../widgets/common.dart';
import 'recipe_page.dart' show StepText;

/// Kochmodus: ein Schritt groß, die Zutaten dieses Schritts mit Menge, Timer oben,
/// Weiter doppelt so groß wie Zurück. Der Bildschirm bleibt an.
/// Der Timer des Schritts steht in der Schrittkarte, alle anderen oben als Pillen.
/// Timer überdauern den Kochmodus und die App, bis man sie entfernt.
class CookPage extends StatefulWidget {
  const CookPage({super.key, required this.recipe, required this.factor});

  final Recipe recipe;
  final double factor;

  @override
  State<CookPage> createState() => _CookPageState();
}

class _CookPageState extends State<CookPage> {
  int _step = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (context.settings.keepScreenOn) WakelockPlus.enable().catchError((_) {});
    });
  }

  @override
  void dispose() {
    WakelockPlus.disable().catchError((_) {});
    super.dispose();
  }

  Future<void> _startTimer(Duration d, String label, int? step) async {
    context.timers.start(
      recipeId: widget.recipe.id,
      recipeName: widget.recipe.name,
      step: step,
      label: label,
      alertTitle: L.of(context).timerDone(label),
      duration: d,
    );
    await _askAlerts();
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
    _startTimer(Duration(seconds: (minutes * 60).round()), l.timerLabel(formatNumber(minutes, decimal: l.decimal)), null);
  }

  Future<void> _finish() async {
    final l = L.of(context);
    final mark = await confirm(context, title: l.cookDoneTitle, text: l.cookDoneText, yes: l.markCooked);
    if (!mounted) return;
    if (mark) context.kitchen.cooked(widget.recipe.id);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) =>
      ListenableBuilder(listenable: context.timers, builder: (context, _) => _build(context));

  Widget _build(BuildContext context) {
    final l = L.of(context);
    final timers = context.timers;
    final p = context.pal;
    final r = widget.recipe;
    final steps = r.steps;
    final step = steps[_step];
    final last = _step == steps.length - 1;
    bool here(CookTimer t) => t.recipeId == r.id && t.step == _step;
    final own = timers.all.where(here).toList();
    final others = timers.all.where((t) => !here(t)).toList();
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
              if (others.isNotEmpty)
                SizedBox(
                  height: 54,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                    children: [
                      for (final t in others)
                        _TimerPill(
                          timer: t,
                          // Timer aus einem anderen Rezept tragen dessen Namen
                          title: t.recipeId == r.id ? t.label : t.recipeName,
                          onTap: () => timers.toggle(t),
                          onRemove: () => timers.remove(t),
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
                            for (final t in own) ...[
                              const SizedBox(height: 16),
                              _StepTimer(timer: t, onToggle: () => timers.toggle(t), onRemove: () => timers.remove(t)),
                            ],
                            if (step.timerSeconds != null && own.isEmpty) ...[
                              const SizedBox(height: 16),
                              OutlinedButton.icon(
                                onPressed: () => _startTimer(
                                  Duration(seconds: step.timerSeconds!),
                                  l.stepTimerLabel(_step + 1),
                                  _step,
                                ),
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

/// Kleiner Timer oben: Antippen = Pause/Weiter, X = entfernen
class _TimerPill extends StatelessWidget {
  const _TimerPill({required this.timer, required this.title, required this.onTap, required this.onRemove});

  final CookTimer timer;
  final String title;
  final VoidCallback onTap;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final l = L.of(context);
    final done = timer.done;
    final bg = done ? p.accent : p.button;
    final fg = done ? Palette.navy : p.onButton;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Material(
        color: bg,
        shape: const StadiumBorder(),
        clipBehavior: Clip.antiAlias,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Semantics(
              button: true,
              label: '$title, ${done ? l.timerFinished : formatClock(timer.left)}',
              hint: done ? l.removeTimer : (timer.paused ? l.resumeTimer : l.pauseTimer),
              excludeSemantics: true,
              child: InkWell(
                onTap: onTap,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 0, 2, 0),
                  child: SizedBox(
                    height: 44,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 120),
                          child: Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 12, color: fg.withValues(alpha: 0.85)),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          done ? l.timerFinished : formatClock(timer.left),
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: fg,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                        if (done || timer.paused) ...[
                          const SizedBox(width: 4),
                          Icon(done ? Icons.notifications_active_outlined : Icons.pause, size: 16, color: fg),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
            IconButton(
              icon: const Icon(Icons.close, size: 18),
              color: fg,
              tooltip: l.removeTimer,
              onPressed: onRemove,
            ),
          ],
        ),
      ),
    );
  }
}

/// Der Timer des aktuellen Schritts, groß in der Schrittkarte
class _StepTimer extends StatelessWidget {
  const _StepTimer({required this.timer, required this.onToggle, required this.onRemove});

  final CookTimer timer;
  final VoidCallback onToggle;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final l = L.of(context);
    final done = timer.done;
    final bg = done ? p.accent : p.button;
    final fg = done ? Palette.navy : p.onButton;
    final state = done ? l.timerExpired : (timer.paused ? l.timerPaused : l.timerRunning);
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 6, 12),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(14)),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(state, style: TextStyle(fontSize: 12, color: fg.withValues(alpha: 0.85))),
                Text(
                  done ? l.timerFinished : formatClock(timer.left),
                  style: TextStyle(
                    fontSize: 34,
                    height: 1.15,
                    fontWeight: FontWeight.w600,
                    color: fg,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                if (!done) ...[
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(2),
                    child: LinearProgressIndicator(
                      value: timer.progress,
                      minHeight: 4,
                      color: p.accent,
                      backgroundColor: fg.withValues(alpha: 0.2),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (done)
            Icon(Icons.notifications_active_outlined, color: fg)
          else
            IconButton.filledTonal(
              iconSize: 24,
              style: IconButton.styleFrom(
                backgroundColor: fg.withValues(alpha: 0.16),
                foregroundColor: fg,
                minimumSize: const Size(48, 48),
              ),
              icon: Icon(timer.paused ? Icons.play_arrow : Icons.pause),
              tooltip: timer.paused ? l.resumeTimer : l.pauseTimer,
              onPressed: onToggle,
            ),
          IconButton(icon: const Icon(Icons.close), color: fg, tooltip: l.removeTimer, onPressed: onRemove),
        ],
      ),
    );
  }
}
