import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'models.dart';
import 'services/notifications.dart';

/// A followed match with a kick-off reminder.
class Reminder {
  final int matchId;
  final DateTime kickoff;
  final String home;
  final String away;
  final String league;
  const Reminder(this.matchId, this.kickoff, this.home, this.away, this.league);
  Map<String, dynamic> toJson() =>
      {'id': matchId, 'k': kickoff.toUtc().toIso8601String(), 'h': home, 'a': away, 'l': league};
  static Reminder? fromJson(Map<String, dynamic> j) {
    final k = DateTime.tryParse('${j['k']}');
    if (k == null) return null;
    return Reminder(j['id'] as int, k.toLocal(), '${j['h']}', '${j['a']}', '${j['l']}');
  }
}

/// The app's only state: followed teams, reminders and settings, kept on the phone.
class AppState extends ChangeNotifier {
  final Map<int, Team> followedTeams = {};
  final Map<int, Reminder> reminders = {};
  bool remindersOn = true;
  int tab = 0;
  SharedPreferences? _prefs;

  Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    _prefs = p;
    remindersOn = p.getBool('reminders_on') ?? true;
    try {
      for (final t in jsonDecode(p.getString('teams') ?? '[]') as List) {
        final team = Team.fromJson((t as Map).cast<String, dynamic>());
        if (team.id != 0) followedTeams[team.id] = team;
      }
      for (final r in jsonDecode(p.getString('reminders') ?? '[]') as List) {
        final rem = Reminder.fromJson((r as Map).cast<String, dynamic>());
        // Drop reminders for matches that started more than a day ago.
        if (rem != null && rem.kickoff.isAfter(DateTime.now().subtract(const Duration(days: 1)))) {
          reminders[rem.matchId] = rem;
        }
      }
    } catch (_) {}
    notifyListeners();
  }

  void _save() {
    final p = _prefs;
    if (p == null) return;
    p.setString('teams', jsonEncode(followedTeams.values.map((t) => t.toJson()).toList()));
    p.setString('reminders', jsonEncode(reminders.values.map((r) => r.toJson()).toList()));
    p.setBool('reminders_on', remindersOn);
  }

  void setTab(int i) {
    tab = i;
    notifyListeners();
  }

  bool follows(int teamId) => followedTeams.containsKey(teamId);
  bool isFavorite(Match m) => follows(m.home.id) || follows(m.away.id) || reminders.containsKey(m.id);

  void toggleTeam(Team t) {
    if (followedTeams.remove(t.id) == null) followedTeams[t.id] = t;
    _save();
    notifyListeners();
  }

  bool hasReminder(int matchId) => reminders.containsKey(matchId);

  /// Returns a message for the snackbar.
  Future<String> toggleReminder(Match m) async {
    if (reminders.remove(m.id) != null) {
      await Reminders.cancel(m.id);
      _save();
      notifyListeners();
      return 'Reminder removed';
    }
    final k = m.kickoff;
    if (k == null || m.state != MatchState.upcoming) return 'Reminders are for matches that have not started';
    if (remindersOn) await Reminders.requestPermission();
    final ok = !remindersOn ||
        await Reminders.schedule(matchId: m.id, kickoff: k, home: m.home.name, away: m.away.name);
    if (!ok) return 'This match starts too soon for a reminder';
    reminders[m.id] = Reminder(m.id, k, m.home.name, m.away.name, m.league.name);
    _save();
    notifyListeners();
    return remindersOn
        ? "We'll remind you ${Reminders.lead.inMinutes} minutes before kick-off"
        : 'Match saved. Turn on reminders in More to get notified';
  }

  Future<void> setRemindersOn(bool on) async {
    remindersOn = on;
    if (on) {
      await Reminders.requestPermission();
      for (final r in reminders.values) {
        await Reminders.schedule(matchId: r.matchId, kickoff: r.kickoff, home: r.home, away: r.away);
      }
    } else {
      for (final r in reminders.values) {
        await Reminders.cancel(r.matchId);
      }
    }
    _save();
    notifyListeners();
  }
}

class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState super.notifier, required super.child});
  static AppState of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;
  static AppState read(BuildContext context) => context.getInheritedWidgetOfExactType<AppScope>()!.notifier!;
}
