import 'package:flutter/widgets.dart';

import '../data/kitchen.dart';
import 'app_settings.dart';
import 'cook_timers.dart';
import 'repository.dart';
import 'session.dart';

/// Gibt Sitzung, Einstellungen und Rezeptbestand an alle Seiten weiter.
class AppScope extends InheritedWidget {
  const AppScope({
    super.key,
    required this.session,
    required this.settings,
    required this.kitchen,
    required this.timers,
    required super.child,
  });

  final Session session;
  final AppSettings settings;
  final Kitchen kitchen;
  final CookTimers timers;

  static AppScope of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<AppScope>()!;

  @override
  bool updateShouldNotify(AppScope old) => session != old.session || settings != old.settings || kitchen != old.kitchen || timers != old.timers;
}

extension ScopeX on BuildContext {
  Session get session => AppScope.of(this).session;
  AppSettings get settings => AppScope.of(this).settings;
  Kitchen get kitchen => AppScope.of(this).kitchen;
  CookTimers get timers => AppScope.of(this).timers;

  /// Nur für Verwaltung am Server (Benutzer, Sicherungen …)
  Repository get repo => AppScope.of(this).session.repo;

  /// Rezepte anlegen und ändern: ohne Server immer, mit Server je nach Recht
  bool get canEdit => AppScope.of(this).session.user?.editor ?? true;
}
