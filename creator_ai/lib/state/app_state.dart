import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:gal/gal.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/models.dart';
import '../data/sample_data.dart';
import '../services/api.dart';
import '../services/notification_service.dart';
import '../services/photo.dart';
import '../services/watermark.dart';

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
  static const _kPaid = 'paid_user';
  static const _kProUntil = 'pro_until';
  static const _kSubToken = 'sub_token';
  static const _kSubProduct = 'sub_product';
  static const _kReported = 'reported_ids';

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
  int dailyStreak = 0;

  /// True once the user bought credits or a plan: no watermark.
  bool paid = false;
  DateTime? proUntil;
  String? inviteCode;

  /// Free users' images get a small watermark when saved or shared.
  bool get watermark => !paid && !isPro;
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
    paid = p.getBool(_kPaid) ?? false;
    proUntil = DateTime.tryParse(p.getString(_kProUntil) ?? '');
    if (isPro && proUntil != null && proUntil!.isBefore(DateTime.now())) isPro = false;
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
    // Adds a renewed plan's credits and keeps Pro status current.
    syncSubscription();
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
      if (r['paid'] == true && !paid) {
        paid = true;
        await _prefs?.setBool(_kPaid, true);
      }
      if (r['inviteCode'] is String) inviteCode = r['inviteCode'] as String;
      final trial = r['trialMessage'];
      if (trial is String) await notify('Welcome to Creator Ai', trial, 'credits');
    } on ApiError catch (e) {
      accountError = e.message;
    } catch (_) {}
    notifyListeners();
  }

  /// What a server job kind produces.
  static MediaType mediaFor(String kind) => switch (kind) {
        'video' || 'talking' => MediaType.video,
        'music' || 'voice' => MediaType.audio,
        _ => MediaType.image,
      };

  /// Results of the last successful job (several for multi-image).
  List<Creation> lastResults = const [];

  /// Runs a real AI job on the server (any kind). Returns null on success,
  /// 'insufficient_credits', or a message to show. Results go to [lastResults].
  Future<String?> create({
    required String kind,
    required String prompt,
    Map<String, dynamic> options = const {},
    required String style,
    String aspect = '',
    PickedPhoto? photo,
    String? sourceUrl,
  }) async {
    final type = mediaFor(kind);
    String id;
    try {
      final r = await Api.generate({
        'kind': kind,
        'prompt': prompt,
        ...options,
        if (photo != null) 'image': photo.dataUri,
        if (sourceUrl != null) 'source': sourceUrl,
      });
      id = r['id'] as String;
      setBalance((r['credits'] as num).toInt());
    } on ApiError catch (e) {
      if (e.credits != null) setBalance(e.credits!);
      return e.code == 'insufficient_credits' ? 'insufficient_credits' : e.message;
    }

    final deadline = DateTime.now().add(const Duration(minutes: 25));
    List<String> urls = const [];
    while (DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(Duration(seconds: type == MediaType.video ? 6 : 3));
      try {
        final s = await Api.generation(id);
        if (s['credits'] is num) setBalance((s['credits'] as num).toInt());
        if (s['status'] == 'completed') {
          urls = ((s['urls'] as List?) ?? [s['url']]).whereType<String>().toList();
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
    if (urls.isEmpty) return 'Still working. Check Credits later; failed jobs are refunded automatically.';

    final now = DateTime.now();
    final items = [
      for (var i = 0; i < urls.length; i++)
        Creation(
          id: i == 0 ? id : '$id-$i',
          type: type,
          prompt: prompt,
          style: style,
          asset: type == MediaType.image ? urls[i] : Assets.all[(creations.length + i) % Assets.all.length],
          aspect: aspect,
          createdAt: now,
          mediaUrl: urls[i],
        ),
    ];
    lastResults = items;
    await addCreations(items);
    if (saveToGallery && type != MediaType.audio) {
      for (final c in items) {
        await saveToDevice(c.mediaUrl!, type);
      }
    }
    final short = prompt.length > 50 ? '${prompt.substring(0, 50)}…' : prompt;
    final what = switch (kind) {
      'music' => 'song',
      'voice' => 'voice-over',
      'talking' => 'talking photo',
      'upscale' || 'removebg' => 'image',
      _ => kind,
    };
    await notify('Your $what is ready', '"$short" · $credits credits left', type == MediaType.video ? 'video' : 'image');
    refreshAccount();
    return null;
  }

  /// Older callers (image and video studios).
  Future<String?> generate({
    required MediaType type,
    required String prompt,
    required Map<String, dynamic> options,
    required String style,
    required String aspect,
    PickedPhoto? photo,
  }) =>
      create(
        kind: type == MediaType.video ? 'video' : 'image',
        prompt: prompt,
        options: options,
        style: style,
        aspect: aspect,
        photo: photo,
      );

  /// Rewrites a short idea into a detailed prompt. Free. Returns the new prompt,
  /// or throws [ApiError] with a message to show.
  Future<String> enhancePrompt(String text, {required MediaType type, bool photo = false, String? kind}) async {
    final r = await Api.enhance(text, kind: kind ?? (type == MediaType.video ? 'video' : 'image'), photo: photo);
    return (r['prompt'] as String).trim();
  }

  /// Writes song lyrics from an idea. Free.
  Future<String> writeLyrics(String idea) async {
    final r = await Api.enhance(idea, kind: 'lyrics', photo: false);
    return (r['prompt'] as String).trim();
  }

  // ---------------- Subscriptions & invites ----------------
  bool get hasSubscriptionToken => _prefs?.getString(_kSubToken) != null;

  /// Verifies a subscription with the server, adds this period's credits, and updates Pro.
  Future<String?> syncSubscription({String? productId, String? token}) async {
    final pid = productId ?? _prefs?.getString(_kSubProduct);
    final tok = token ?? _prefs?.getString(_kSubToken);
    if (pid == null || tok == null) return null;
    try {
      final r = await Api.subscription(pid, tok);
      await _prefs?.setString(_kSubProduct, pid);
      await _prefs?.setString(_kSubToken, tok);
      if (r['credits'] is num) setBalance((r['credits'] as num).toInt());
      final active = r['active'] == true;
      proUntil = active ? DateTime.tryParse(r['expiry']?.toString() ?? '') : null;
      await _prefs?.setString(_kProUntil, proUntil?.toIso8601String() ?? '');
      await setPro(active);
      if (active) {
        paid = true;
        await _prefs?.setBool(_kPaid, true);
      }
      final added = (r['added'] as num?)?.toInt() ?? 0;
      if (added > 0) await notify('Pro credits added', '+$added credits from your plan', 'pro');
      return active ? null : 'Your plan is not active.';
    } on ApiError catch (e) {
      return e.message;
    }
  }

  void markPaid() {
    paid = true;
    _prefs?.setBool(_kPaid, true);
    notifyListeners();
  }

  /// Redeems a friend's invite code. Returns a message to show.
  Future<String> redeemInvite(String code) async {
    try {
      final r = await Api.referral(code.trim());
      if (r['credits'] is num) setBalance((r['credits'] as num).toInt());
      return r['message']?.toString() ?? 'Invite code applied.';
    } on ApiError catch (e) {
      return e.message;
    }
  }

  // ---------------- Reporting ----------------
  /// Hides a reported creation on this phone. The report itself is emailed to support.
  Future<void> reportCreation(String id) async {
    final list = _prefs?.getStringList(_kReported) ?? <String>[];
    await _prefs?.setStringList(_kReported, [...list, id]);
    await deleteCreation(id);
  }

  // ---------------- Save & share ----------------
  Future<Uint8List?> _download(String url) async {
    try {
      final res = await http.get(Uri.parse(url)).timeout(const Duration(seconds: 90));
      return res.statusCode == 200 ? res.bodyBytes : null;
    } catch (_) {
      return null;
    }
  }

  static String _ext(MediaType type, Uint8List bytes) => switch (type) {
        MediaType.video => 'mp4',
        MediaType.audio => 'mp3',
        MediaType.image => sniffImageMime(bytes) == 'image/png' ? 'png' : 'jpg',
      };

  /// Saves to the phone's gallery (images/videos). Audio is offered through the share sheet.
  Future<bool> saveToDevice(String url, MediaType type) async {
    if (type == MediaType.audio) return shareMedia(url, type, text: 'Made with Creator Ai');
    try {
      if (!await Gal.hasAccess(toAlbum: true) && !await Gal.requestAccess(toAlbum: true)) return false;
      var bytes = await _download(url);
      if (bytes == null) return false;
      if (type == MediaType.image) {
        if (watermark) bytes = await addWatermark(bytes);
        await Gal.putImageBytes(bytes, album: 'Creator Ai');
      } else {
        final dir = await getTemporaryDirectory();
        final file = File('${dir.path}/creator_${DateTime.now().millisecondsSinceEpoch}.mp4');
        await file.writeAsBytes(bytes);
        await Gal.putVideo(file.path, album: 'Creator Ai');
        await file.delete();
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Shares the actual file (Instagram, WhatsApp, TikTok...).
  Future<bool> shareMedia(String url, MediaType type, {String? text}) async {
    var bytes = await _download(url);
    if (bytes == null) return false;
    if (type == MediaType.image && watermark) bytes = await addWatermark(bytes);
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/creator_ai_${DateTime.now().millisecondsSinceEpoch}.${_ext(type, bytes)}');
    await file.writeAsBytes(bytes);
    await SharePlus.instance.share(ShareParams(
      files: [XFile(file.path)],
      text: text ?? 'Made with Creator Ai · https://play.google.com/store/apps/details?id=com.creatorai.pro',
    ));
    return true;
  }

  /// Claims today's free credits. Returns a message to show.
  Future<String> claimDailyCredits() async {
    try {
      final r = await Api.claimDaily();
      if (r['credits'] is num) setBalance((r['credits'] as num).toInt());
      if (r['streak'] is num) dailyStreak = (r['streak'] as num).toInt();
      dailyClaimedOn = _today();
      await _prefs?.setString(_kDaily, dailyClaimedOn!);
      notifyListeners();
      return r['message']?.toString() ?? 'Free credits added.';
    } on ApiError catch (e) {
      return e.message;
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
      if (r['credits'] is num) setBalance((r['credits'] as num).toInt());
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
