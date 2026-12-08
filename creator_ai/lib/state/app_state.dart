import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:gal/gal.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/models.dart';
import '../data/sample_data.dart';
import '../services/api.dart';
import '../services/notification_service.dart';
import '../services/photo.dart';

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
  static const _kDaily = 'daily_claimed_on';

  SharedPreferences? _prefs;

  bool onboarded = false;
  String userName = 'Creator';
  int credits = 0;
  List<Map<String, dynamic>> ledger = [];
  List<Map<String, dynamic>> generationHistory = [];
  String? accountError;
  String? _loadedUid;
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
  PickedPhoto? pendingVideoPhoto;
  PickedPhoto? pendingImagePhoto;

  /// Local date (yyyy-mm-dd) the daily free credits were last claimed.
  String? dailyClaimedOn;
  bool get dailyAvailable => dailyClaimedOn != _today();
  static String _today() => DateTime.now().toIso8601String().substring(0, 10);

  Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    _prefs = p;
    onboarded = p.getBool(_kOnboarded) ?? false;
    userName = p.getString(_kName) ?? 'Creator';
    credits = p.getInt(_kCredits) ?? 0;
    hdExports = p.getBool(_kHd) ?? true;
    saveToGallery = p.getBool(_kGallery) ?? false;
    notifications = p.getBool(_kNotify) ?? true;
    isPro = p.getBool(_kPro) ?? false;
    dailyClaimedOn = p.getString(_kDaily);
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

  void openVideoStudio({String? prompt, PickedPhoto? photo}) {
    pendingVideoPrompt = prompt;
    pendingVideoPhoto = photo;
    tabIndex = 2;
    notifyListeners();
  }

  void openImageStudio({String? prompt, PickedPhoto? photo}) {
    pendingImagePrompt = prompt;
    pendingImagePhoto = photo;
    tabIndex = 1;
    notifyListeners();
  }

  String? takeVideoPrompt() {
    final p = pendingVideoPrompt;
    pendingVideoPrompt = null;
    return p;
  }

  PickedPhoto? takeVideoPhoto() {
    final p = pendingVideoPhoto;
    pendingVideoPhoto = null;
    return p;
  }

  PickedPhoto? takeImagePhoto() {
    final p = pendingImagePhoto;
    pendingImagePhoto = null;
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
  void setBalance(int v) {
    credits = v < 0 ? 0 : v;
    _prefs?.setInt(_kCredits, credits);
    notifyListeners();
  }

  /// Loads balance and history once per signed-in user.
  void ensureAccountLoaded(String uid) {
    if (_loadedUid == uid) return;
    _loadedUid = uid;
    refreshAccount();
  }

  Future<void> refreshAccount() async {
    try {
      final r = await Api.me();
      credits = (r['credits'] as num).toInt();
      await _prefs?.setInt(_kCredits, credits);
      ledger = List<Map<String, dynamic>>.from((r['ledger'] as List).map((e) => Map<String, dynamic>.from(e as Map)));
      generationHistory =
          List<Map<String, dynamic>>.from((r['generations'] as List).map((e) => Map<String, dynamic>.from(e as Map)));
      accountError = null;
      final trial = r['trialMessage'];
      if (trial is String) await notify('Welcome to Creator Ai', trial, 'credits');
    } on ApiError catch (e) {
      accountError = e.message;
    } catch (_) {}
    notifyListeners();
  }

  /// Runs a real AI generation on the server. Returns null on success,
  /// 'insufficient_credits', or a message to show.
  Future<String?> generate({
    required MediaType type,
    required String prompt,
    required Map<String, dynamic> options,
    required String style,
    required String aspect,
    PickedPhoto? photo,
  }) async {
    final kind = type == MediaType.video ? 'video' : 'image';
    String id;
    try {
      final r = await Api.generate({'kind': kind, 'prompt': prompt, ...options, if (photo != null) 'image': photo.dataUri});
      id = r['id'] as String;
      setBalance((r['credits'] as num).toInt());
    } on ApiError catch (e) {
      if (e.credits != null) setBalance(e.credits!);
      return e.code == 'insufficient_credits' ? 'insufficient_credits' : e.message;
    }

    final deadline = DateTime.now().add(const Duration(minutes: 20));
    String? url;
    while (DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(Duration(seconds: type == MediaType.video ? 6 : 3));
      try {
        final s = await Api.generation(id);
        setBalance((s['credits'] as num).toInt());
        if (s['status'] == 'completed') {
          url = s['url'] as String?;
          break;
        }
        if (s['status'] == 'failed') {
          refreshAccount();
          return 'Generation failed. Your credits were refunded.';
        }
      } on ApiError catch (e) {
        if (e.message.contains('sign in')) return e.message;
      }
    }
    if (url == null) return 'Still working. Check Credits later; failed jobs are refunded automatically.';

    await addCreations([
      Creation(
        id: id,
        type: type,
        prompt: prompt,
        style: style,
        asset: type == MediaType.image ? url : Assets.all[creations.length % Assets.all.length],
        aspect: aspect,
        createdAt: DateTime.now(),
        mediaUrl: url,
      ),
    ]);
    if (saveToGallery) await _saveToGallery(url, type);
    final short = prompt.length > 50 ? '${prompt.substring(0, 50)}…' : prompt;
    await notify('Your $kind is ready', '"$short" · $credits credits left', kind);
    refreshAccount();
    return null;
  }

  /// Rewrites a short idea into a detailed prompt. Free. Returns the new prompt,
  /// or throws [ApiError] with a message to show.
  Future<String> enhancePrompt(String text, {required MediaType type, bool photo = false}) async {
    final r = await Api.enhance(text, kind: type == MediaType.video ? 'video' : 'image', photo: photo);
    return (r['prompt'] as String).trim();
  }

  /// Claims today's free credits. Returns a message to show.
  Future<String> claimDailyCredits() async {
    try {
      final r = await Api.claimDaily();
      if (r['credits'] is num) setBalance((r['credits'] as num).toInt());
      dailyClaimedOn = _today();
      await _prefs?.setString(_kDaily, dailyClaimedOn!);
      notifyListeners();
      return r['message']?.toString() ?? 'Free credits added.';
    } on ApiError catch (e) {
      return e.message;
    }
  }

  /// Downloads a finished creation into the phone's gallery (Creator Ai album).
  Future<bool> _saveToGallery(String url, MediaType type) async {
    try {
      if (!await Gal.hasAccess(toAlbum: true) && !await Gal.requestAccess(toAlbum: true)) return false;
      final res = await http.get(Uri.parse(url));
      if (res.statusCode != 200) return false;
      if (type == MediaType.image) {
        await Gal.putImageBytes(res.bodyBytes, album: 'Creator Ai');
      } else {
        final dir = await getTemporaryDirectory();
        final file = File('${dir.path}/creator_${DateTime.now().millisecondsSinceEpoch}.mp4');
        await file.writeAsBytes(res.bodyBytes);
        await Gal.putVideo(file.path, album: 'Creator Ai');
        await file.delete();
      }
      return true;
    } catch (_) {
      return false;
    }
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

    String reply;
    try {
      final recent = messages.length > 12 ? messages.sublist(messages.length - 12) : messages;
      final r = await Api.chat(recent.map((m) => {'fromUser': m.fromUser, 'text': m.text}).toList());
      reply = r['reply'] as String;
      setBalance((r['credits'] as num).toInt());
    } on ApiError catch (e) {
      if (e.credits != null) setBalance(e.credits!);
      if (e.code == 'insufficient_credits') {
        chatNeedsCredits = true;
        reply = 'You are out of credits. Each message costs 1 credit - tap Buy credits to keep chatting.';
      } else {
        reply = e.message;
      }
    }
    messages.add(ChatMessage(fromUser: false, text: reply, time: DateTime.now()));
    assistantTyping = false;
    notifyListeners();
    await _saveChat();
  }

  /// Set when a chat message failed for lack of credits; the chat page opens Buy credits.
  bool chatNeedsCredits = false;

  // ---------------- Upgrade reminder ----------------
  /// True at most once per day, so the upgrade popup never nags.
  bool shouldShowUpgrade() {
    final today = DateTime.now().toIso8601String().substring(0, 10);
    if (_prefs?.getString('upgrade_shown') == today) return false;
    _prefs?.setString('upgrade_shown', today);
    return true;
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
