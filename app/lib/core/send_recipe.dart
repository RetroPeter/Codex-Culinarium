import '../l10n/app_localizations.dart';
import 'format.dart';
import 'models.dart';

/// Rezept als schlichter Text für Messenger und E-Mail, mit umgerechneten Mengen.
/// Der Aufbau lässt sich mit „Aus einem Text“ wieder einlesen.
String recipeAsText(Recipe r, L l, {double factor = 1}) {
  final out = StringBuffer()..writeln(r.name);
  final minutes = [
    if (r.prepMinutes != null) '${l.prep} ${formatMinutes(r.prepMinutes!, min: l.minutesShort, hour: l.hoursShort)}',
    if (r.cookMinutes != null)
      '${l.cookTime} ${formatMinutes(r.cookMinutes!, min: l.minutesShort, hour: l.hoursShort)}',
  ];
  if (minutes.isNotEmpty) out.writeln(minutes.join(' · '));

  out
    ..writeln()
    ..writeln('${l.ingredients} (${servingsText(r, l, factor)})');
  var section = '';
  for (final i in r.ingredients) {
    if (i.section != section) {
      section = i.section;
      if (section.isNotEmpty) out.writeln('$section:');
    }
    out.writeln('- ${'${amountText(i, factor, decimal: l.decimal)} ${foodText(i)}'.trim()}');
  }

  out
    ..writeln()
    ..writeln(l.preparation);
  for (final (n, s) in r.steps.indexed) {
    out.writeln('${n + 1}. ${s.text}');
  }
  if (r.notes.isNotEmpty) out.writeln('\n${l.notes}: ${r.notes}');
  if (r.nutrition != null) out.writeln('\n${l.nutritionPerServing}: ${nutritionText(r.nutrition, l)}');
  if (r.sourceUrl != null) out.writeln('\n${l.source}: ${r.sourceUrl}');
  return out.toString().trimRight();
}

/// „4 Portionen“, „1 Blech“
String servingsText(Recipe r, L l, double factor) =>
    '${formatAmount(r.servings * factor, '', decimal: l.decimal)} ${r.servingsUnit.isEmpty ? l.servings : r.servingsUnit}';
