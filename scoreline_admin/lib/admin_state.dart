import 'dart:convert';

import 'package:flutter/widgets.dart';

import 'backend.dart';
import 'remote_settings.dart';

/// The saved settings and the unsaved draft being edited.
class AdminState extends ChangeNotifier {
  AdminState(this.backend);
  final AdminBackend backend;

  SavedConfig? saved;
  Map<String, dynamic> draft = RemoteSettings.defaults.toJson();
  bool loading = false;
  bool saving = false;
  String? error;
  FeedCheck? feed; // backup feed
  bool checkingFeed = false;
  PrimaryCheck? primary; // main API
  bool checkingPrimary = false;
  NotifierStatus? notifier;

  /// Why the notifier status could not be read (empty when it was read).
  String notifierError = '';
  List<PushItem> history = [];
  List<LogEntry> log = [];
  bool loadingPush = false;
  List<String> adminList = [];

  RemoteSettings get current => RemoteSettings.fromJson(draft);
  bool get dirty => jsonEncode(RemoteSettings.fromJson(draft).toJson()) != jsonEncode((saved?.settings ?? RemoteSettings.defaults).toJson());

  Future<void> load() async {
    loading = true;
    error = null;
    notifyListeners();
    try {
      saved = await backend.load();
      draft = saved!.settings.toJson();
      adminList = await backend.admins();
    } catch (e) {
      error = '$e';
    }
    loading = false;
    notifyListeners();
    checkFeed();
    checkPrimary();
    refreshPush();
  }

  Future<void> checkPrimary() async {
    checkingPrimary = true;
    notifyListeners();
    primary = await backend.checkPrimary(current.apiUrl);
    checkingPrimary = false;
    notifyListeners();
  }

  /// Notifier status, push history and today's alert log.
  Future<void> refreshPush() async {
    loadingPush = true;
    notifyListeners();
    // Each part loads on its own, so one failing read doesn't hide the others.
    notifierError = '';
    await Future.wait([
      backend.notifierStatus().then((v) => notifier = v).catchError((Object e) {
        notifierError = '$e';
        return null;
      }),
      backend.pushHistory().then((v) => history = v).catchError((Object _) => history),
      backend.alertLog(DateTime.now()).then((v) => log = v).catchError((Object _) => log),
    ]);
    loadingPush = false;
    notifyListeners();
  }

  /// Queues a push for the notifier. Returns an error message, or null.
  Future<String?> queuePush({required String title, required String body, required String target, String targetId = '', String link = '', DateTime? sendAt}) async {
    try {
      await backend.queuePush({
        'title': title.trim(),
        'body': body.trim(),
        'target': target,
        if (targetId.trim().isNotEmpty) 'targetId': targetId.trim(),
        if (target == 'match' && targetId.trim().isNotEmpty) 'matchId': targetId.trim(),
        if (link.trim().startsWith('https://')) 'link': link.trim(),
        if (sendAt != null) 'sendAt': sendAt.millisecondsSinceEpoch,
      });
      await refreshPush();
      return null;
    } catch (e) {
      return '$e';
    }
  }

  Future<String?> cancelPush(String id) async {
    try {
      await backend.cancelPush(id);
      await refreshPush();
      return null;
    } catch (e) {
      return '$e';
    }
  }

  /// Leagues are a list of maps in the draft; these keep it tidy.
  List<Map<String, dynamic>> get _leagues => [for (final l in current.leagues) l.toJson()];

  void addLeague(String key, String name, String country) {
    if (_leagues.any((l) => l['key'] == key)) return;
    set('leagues', [..._leagues, LeagueRef(key, name, country).toJson()]);
  }

  void removeLeague(String key) => set('leagues', _leagues.where((l) => l['key'] != key).toList());

  void moveLeague(int from, int to) {
    final l = _leagues;
    final item = l.removeAt(from);
    l.insert(to > from ? to - 1 : to, item);
    set('leagues', l);
  }

  void set(String key, Object? value) {
    draft = {...draft, key: value};
    notifyListeners();
  }

  void setAnnouncement(String key, Object? value) {
    final a = Map<String, dynamic>.from(draft['announcement'] as Map? ?? const {});
    a[key] = value;
    set('announcement', a);
  }

  void toggleInList(String key, String value) {
    final list = List<String>.from(current.toJson()[key] as List);
    list.contains(value) ? list.remove(value) : list.add(value);
    set(key, list);
  }

  void discard() {
    draft = (saved?.settings ?? RemoteSettings.defaults).toJson();
    notifyListeners();
  }

  /// Saves the cleaned-up draft. Returns an error message, or null on success.
  Future<String?> save() async {
    saving = true;
    notifyListeners();
    try {
      final clean = RemoteSettings.fromJson(draft);
      await backend.save(clean);
      saved = SavedConfig(clean, updatedAt: DateTime.now(), updatedBy: backend.email ?? '');
      draft = clean.toJson();
      return null;
    } catch (e) {
      return '$e';
    } finally {
      saving = false;
      notifyListeners();
    }
  }

  Future<void> checkFeed([String league = 'all']) async {
    checkingFeed = true;
    notifyListeners();
    feed = await backend.checkFeed(current.scoresUrl, league);
    checkingFeed = false;
    notifyListeners();
  }

  Future<String?> setAdmin(String uid, bool admin) async {
    try {
      await backend.setAdmin(uid.trim(), admin);
      adminList = await backend.admins();
      notifyListeners();
      return null;
    } catch (e) {
      return '$e';
    }
  }
}

class AdminScope extends InheritedNotifier<AdminState> {
  const AdminScope({super.key, required AdminState super.notifier, required super.child});
  static AdminState of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<AdminScope>()!.notifier!;
}
