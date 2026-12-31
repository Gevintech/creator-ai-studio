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
  FeedCheck? feed;
  bool checkingFeed = false;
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
