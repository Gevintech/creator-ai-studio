import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/assistant.dart';
import '../data/models.dart';
import '../services/notification_service.dart';

/// Single source of truth for the app. Everything is stored on the device.
class AppState extends ChangeNotifier {
  static const _kOnboarded = 'onboarded';
  static const _kName = 'user_name';
  static const _kCreations = 'creations';
  static const _kChat = 'chat_messages';
  static const _kCredits = 'credits';
  static const _kHd = 'setting_hd';
  static const _kGallery = 'setting_gallery';
  static const _kNotify = 'setting_notify';
  static const _kInbox = 'inbox';
  static const _kPro = 'pro_plan';

  SharedPreferences? _prefs;

  bool onboarded = false;
  String userName = 'Creator';
  int credits = 120;
  bool hdExports = true;
  bool saveToGallery = false;
  bool notifications = true;
  bool isPro = false;
  final List<InboxItem> inbox = <InboxItem>[];
  int get unreadCount => inbox.where((i) => !i.read).length;

  final List<Creation> creations = <Creation>[];
  final List<ChatMessage> messages = <ChatMessage>[];
  bool assistantTyping = false;

  int tabIndex = 0;
  String? pendingVideoPrompt;
  String? pendingImagePrompt;

  Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    _prefs = p;
    onboarded = p.getBool(_kOnboarded) ?? false;
    userName = p.getString(_kName) ?? 'Creator';
    credits = p.getInt(_kCredits) ?? 120;
    hdExports = p.getBool(_kHd) ?? true;
    saveToGallery = p.getBool(_kGallery) ?? false;
    notifications = p.getBool(_kNotify) ?? true;
    isPro = p.getBool(_kPro) ?? false;
    try {
      final raw = p.getString(_kInbox);
      if (raw != null) {
        inbox.addAll((jsonDecode(raw) as List).map((e) => InboxItem.fromJson(Map<String, dynamic>.from(e as Map))));
      }
    } catch (_) {}

    try {
      final raw = p.getString(_kCreations);
      if (raw != null) {
        creations.addAll((jsonDecode(raw) as List)
            .map((e) => Creation.fromJson(Map<String, dynamic>.from(e as Map))));
      }
    } catch (_) {}
    try {
      final raw = p.getString(_kChat);
      if (raw != null) {
        messages.addAll((jsonDecode(raw) as List)
            .map((e) => ChatMessage.fromJson(Map<String, dynamic>.from(e as Map))));
      }
    } catch (_) {}
  }

  // ---------------- Navigation ----------------
  void setTab(int index) {
    if (tabIndex == index) return;
    tabIndex = index;
    notifyListeners();
  }

  void openVideoStudio({String? prompt}) {
    pendingVideoPrompt = prompt;
    tabIndex = 2;
    notifyListeners();
  }

  void openImageStudio({String? prompt}) {
    pendingImagePrompt = prompt;
    tabIndex = 1;
    notifyListeners();
  }

  String? takeVideoPrompt() {
    final p = pendingVideoPrompt;
    pendingVideoPrompt = null;
    return p;
  }

  String? takeImagePrompt() {
    final p = pendingImagePrompt;
    pendingImagePrompt = null;
    return p;
  }

  // ---------------- Profile & settings ----------------
  Future<void> completeOnboarding() async {
    onboarded = true;
    await _prefs?.setBool(_kOnboarded, true);
    notifyListeners();
  }

  Future<void> resetOnboarding() async {
    onboarded = false;
    await _prefs?.setBool(_kOnboarded, false);
    notifyListeners();
  }

  Future<void> setName(String name) async {
    final value = name.trim();
    if (value.isEmpty) return;
    userName = value;
    await _prefs?.setString(_kName, value);
    notifyListeners();
  }

  Future<void> setHdExports(bool v) async {
    hdExports = v;
    await _prefs?.setBool(_kHd, v);
    notifyListeners();
  }

  Future<void> setSaveToGallery(bool v) async {
    saveToGallery = v;
    await _prefs?.setBool(_kGallery, v);
    notifyListeners();
  }

  Future<void> setNotifications(bool v) async {
    notifications = v;
    await _prefs?.setBool(_kNotify, v);
    notifyListeners();
    if (v) {
      await NotificationService.requestPermission();
      await NotificationService.scheduleDaily();
    } else {
      await NotificationService.cancelDaily();
    }
  }

  // ---------------- Inbox & notifications ----------------
  Future<void> notify(String title, String body, String kind, {bool push = true}) async {
    inbox.insert(0, InboxItem(title: title, body: body, kind: kind, time: DateTime.now()));
    if (inbox.length > 60) inbox.removeRange(60, inbox.length);
    notifyListeners();
    await _saveInbox();
    if (push && notifications) await NotificationService.show(title, body);
  }

  Future<void> markAllRead() async {
    for (final i in inbox) {
      i.read = true;
    }
    notifyListeners();
    await _saveInbox();
  }

  Future<void> clearInbox() async {
    inbox.clear();
    notifyListeners();
    await _saveInbox();
  }

  Future<void> _saveInbox() async {
    await _prefs?.setString(_kInbox, jsonEncode(inbox.map((i) => i.toJson()).toList()));
  }

  // ---------------- Purchases ----------------
  Future<void> addCredits(int amount) async {
    credits += amount;
    await _prefs?.setInt(_kCredits, credits);
    notifyListeners();
  }

  Future<void> setPro(bool v) async {
    isPro = v;
    await _prefs?.setBool(_kPro, v);
    notifyListeners();
  }

  // ---------------- Creations ----------------
  bool spendCredits(int amount) {
    if (credits < amount) return false;
    credits -= amount;
    _prefs?.setInt(_kCredits, credits);
    notifyListeners();
    return true;
  }

  Future<void> addCreations(List<Creation> items) async {
    creations.insertAll(0, items);
    notifyListeners();
    await _saveCreations();
  }

  Future<void> deleteCreation(String id) async {
    creations.removeWhere((c) => c.id == id);
    notifyListeners();
    await _saveCreations();
  }

  Future<void> _saveCreations() async {
    await _prefs?.setString(_kCreations, jsonEncode(creations.map((c) => c.toJson()).toList()));
  }

  // ---------------- Chat ----------------
  Future<void> sendChat(String text) async {
    final value = text.trim();
    if (value.isEmpty || assistantTyping) return;
    messages.add(ChatMessage(fromUser: true, text: value, time: DateTime.now()));
    assistantTyping = true;
    notifyListeners();
    await _saveChat();

    await Future<void>.delayed(const Duration(milliseconds: 1400));
    messages.add(ChatMessage(fromUser: false, text: CreativeAssistant.reply(value), time: DateTime.now()));
    assistantTyping = false;
    notifyListeners();
    await _saveChat();
  }

  Future<void> clearChat() async {
    messages.clear();
    assistantTyping = false;
    notifyListeners();
    await _prefs?.remove(_kChat);
  }

  Future<void> _saveChat() async {
    await _prefs?.setString(_kChat, jsonEncode(messages.map((m) => m.toJson()).toList()));
  }
}

/// Makes [AppState] available to the whole widget tree.
class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState super.notifier, required super.child});

  /// Subscribes the caller to changes.
  static AppState of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;

  /// Reads without subscribing (use inside callbacks).
  static AppState read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<AppScope>()!.notifier!;
}
