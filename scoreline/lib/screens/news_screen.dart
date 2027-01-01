import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../models.dart';
import '../services/ads.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'article_screen.dart';
import 'shell.dart';

/// Football headlines. Each story opens inside the app.
class NewsScreen extends StatefulWidget {
  const NewsScreen({super.key});
  @override
  State<NewsScreen> createState() => _NewsScreenState();
}

class _NewsScreenState extends State<NewsScreen> {
  late Future<List<NewsItem>> _future = AppScope.read(context).api.news();

  Future<void> _refresh() async {
    final f = AppScope.read(context).api.news(force: true);
    setState(() => _future = f);
    await f.catchError((_) => <NewsItem>[]);
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: RefreshIndicator(
        color: C.accent,
        backgroundColor: C.card2,
        onRefresh: _refresh,
        child: FutureBuilder<List<NewsItem>>(
          future: _future,
          builder: (context, snap) {
            final items = snap.data;
            final children = <Widget>[
              const Padding(
                padding: EdgeInsets.fromLTRB(20, 14, 20, 14),
                child: Text('News', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, letterSpacing: -0.8)),
              ),
            ];
            if (snap.hasError) {
              children.add(ErrorRetry(error: snap.error!, onRetry: _refresh));
            } else if (items == null) {
              children.add(const LoadingView());
            } else if (items.isEmpty) {
              children.add(const MessageView(icon: Icons.newspaper_rounded, title: 'No news right now'));
            } else {
              for (var i = 0; i < items.length; i++) {
                children.add(i == 0 ? _TopStory(item: items[i]) : _NewsRow(item: items[i]));
                if (i == 3 || (i > 3 && i % 8 == 3)) children.add(BannerSlot(key: ValueKey('news-ad-$i'), large: i == 3));
              }
              final src = items.first.source;
              if (src.isNotEmpty) {
                children.add(Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                  child: Text('Headlines from $src.',
                      textAlign: TextAlign.center, style: TextStyle(color: C.muted, fontSize: 11.5)),
                ));
              }
            }
            children.add(const SizedBox(height: navClearance));
            return ListView(physics: const AlwaysScrollableScrollPhysics(), children: children);
          },
        ),
      ),
    );
  }
}

Widget _image(String url, {double? w, double? h}) => url.isEmpty
    ? Container(width: w, height: h, color: C.card2, child: Icon(Icons.newspaper_rounded, color: C.muted))
    : CachedNetworkImage(
        imageUrl: url,
        width: w,
        height: h,
        fit: BoxFit.cover,
        placeholder: (_, _) => Container(color: C.card2),
        errorWidget: (_, _, _) => Container(color: C.card2, child: Icon(Icons.newspaper_rounded, color: C.muted)),
      );

class _TopStory extends StatelessWidget {
  const _TopStory({required this.item});
  final NewsItem item;
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
      child: Material(
        color: C.card,
        borderRadius: BorderRadius.circular(22),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => openArticle(context, item),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            AspectRatio(aspectRatio: 16 / 9, child: _image(largeImage(item.image))),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(item.title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, height: 1.25, letterSpacing: -0.3)),
                if (item.description.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(item.description, maxLines: 3, overflow: TextOverflow.ellipsis, style: TextStyle(color: C.muted2, height: 1.4)),
                ],
                const SizedBox(height: 10),
                _Meta(item: item),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

class _NewsRow extends StatelessWidget {
  const _NewsRow({required this.item});
  final NewsItem item;
  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => openArticle(context, item),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(item.title, maxLines: 3, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5, height: 1.3)),
              const SizedBox(height: 6),
              _Meta(item: item),
            ]),
          ),
          const SizedBox(width: 12),
          ClipRRect(borderRadius: BorderRadius.circular(14), child: _image(item.image, w: 96, h: 72)),
        ]),
      ),
    );
  }
}

class _Meta extends StatelessWidget {
  const _Meta({required this.item});
  final NewsItem item;
  @override
  Widget build(BuildContext context) => Text(
        [item.source, if (item.time != null) ago(item.time!)].where((e) => e.isNotEmpty).join(' · '),
        style: TextStyle(fontSize: 11.5, color: C.muted, fontWeight: FontWeight.w600),
      );
}
