import 'package:flutter/widgets.dart';

enum MediaType { image, video, audio }

/// Anything that can be opened in the detail viewer.
class MediaRef {
  const MediaRef({
    required this.id,
    required this.title,
    required this.prompt,
    required this.asset,
    required this.type,
    this.subtitle = '',
    this.mediaUrl,
  });

  final String id;
  final String title;
  final String prompt;
  final String asset;
  final MediaType type;
  final String subtitle;

  /// Remote file from the AI service (image or video), when available.
  final String? mediaUrl;
}

class FeedItem {
  const FeedItem({
    required this.id,
    required this.title,
    required this.category,
    required this.asset,
    required this.type,
    required this.author,
    required this.prompt,
    this.duration = '',
  });

  final String id;
  final String title;
  final String category;
  final String asset;
  final MediaType type;
  final String author;
  final String prompt;
  final String duration;

  MediaRef toRef() => MediaRef(
        id: id,
        title: title,
        prompt: prompt,
        asset: asset,
        type: type,
        subtitle: 'by $author',
      );
}

class Creation {
  const Creation({
    required this.id,
    required this.type,
    required this.prompt,
    required this.style,
    required this.asset,
    required this.aspect,
    required this.createdAt,
    this.mediaUrl,
  });

  final String? mediaUrl;
  final String id;
  final MediaType type;
  final String prompt;
  final String style;
  final String asset;
  final String aspect;
  final DateTime createdAt;

  MediaRef toRef() => MediaRef(
        id: id,
        title: prompt.isEmpty ? style : prompt,
        prompt: prompt,
        asset: asset,
        type: type,
        subtitle: '$style  ·  $aspect',
        mediaUrl: mediaUrl,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'type': type.name,
        'prompt': prompt,
        'style': style,
        'asset': asset,
        'aspect': aspect,
        'createdAt': createdAt.toIso8601String(),
        if (mediaUrl != null) 'mediaUrl': mediaUrl,
      };

  factory Creation.fromJson(Map<String, dynamic> json) => Creation(
        id: json['id'] as String,
        type: MediaType.values.firstWhere((t) => t.name == json['type'], orElse: () => MediaType.image),
        prompt: (json['prompt'] ?? '') as String,
        style: (json['style'] ?? '') as String,
        asset: json['asset'] as String,
        aspect: (json['aspect'] ?? '1:1') as String,
        createdAt: DateTime.tryParse((json['createdAt'] ?? '') as String) ?? DateTime.now(),
        mediaUrl: json['mediaUrl'] as String?,
      );
}

class ChatMessage {
  const ChatMessage({required this.fromUser, required this.text, required this.time});

  final bool fromUser;
  final String text;
  final DateTime time;

  /// Extracts a ready-to-use prompt from assistant replies ("Prompt: ...").
  String? get suggestedPrompt {
    if (fromUser) return null;
    for (final line in text.split('\n')) {
      final trimmed = line.trim();
      if (trimmed.toLowerCase().startsWith('prompt:')) {
        final value = trimmed.substring(7).trim();
        if (value.isNotEmpty) return value;
      }
    }
    return null;
  }

  Map<String, dynamic> toJson() => {
        'fromUser': fromUser,
        'text': text,
        'time': time.toIso8601String(),
      };

  factory ChatMessage.fromJson(Map<String, dynamic> json) => ChatMessage(
        fromUser: json['fromUser'] == true,
        text: (json['text'] ?? '') as String,
        time: DateTime.tryParse((json['time'] ?? '') as String) ?? DateTime.now(),
      );
}

class AppNotification {
  const AppNotification({required this.title, required this.body, required this.ago, required this.icon});

  final String title;
  final String body;
  final String ago;
  final IconData icon;
}

/// A message in the in-app notification inbox (stored on the device).
class InboxItem {
  InboxItem({required this.title, required this.body, required this.kind, required this.time, this.read = false});

  final String title;
  final String body;

  /// 'video', 'image', 'credits', 'pro' or 'daily'.
  final String kind;
  final DateTime time;
  bool read;

  Map<String, dynamic> toJson() => {'title': title, 'body': body, 'kind': kind, 'time': time.toIso8601String(), 'read': read};

  factory InboxItem.fromJson(Map<String, dynamic> j) => InboxItem(
        title: j['title'] as String? ?? '',
        body: j['body'] as String? ?? '',
        kind: j['kind'] as String? ?? 'daily',
        time: DateTime.tryParse(j['time'] as String? ?? '') ?? DateTime.now(),
        read: j['read'] as bool? ?? false,
      );
}

/// A one-tap effect: the user picks a photo and lands in a studio with this prompt ready.
class AiEffect {
  const AiEffect({required this.name, required this.icon, required this.prompt, required this.type, required this.colors, this.tool});
  final String name;
  final IconData icon;
  final String prompt;

  /// image = edit the photo, video = animate the photo.
  final MediaType type;
  final List<Color> colors;

  /// Set for tools that run straight away: 'removebg', 'upscale', or 'talk' (opens the voice studio).
  final String? tool;
}
