import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../models.dart';
import '../services/ads.dart';
import '../theme.dart';
import '../widgets/common.dart';

/// A bigger copy of a feed picture where the publisher offers one (BBC serves any width).
String largeImage(String url) => url.replaceFirst(RegExp(r'/ace/standard/\d+/'), '/ace/standard/976/');

void openArticle(BuildContext context, NewsItem item) {
  Navigator.of(context).push(MaterialPageRoute(builder: (_) => ArticleScreen(item: item)));
  Ads.onArticleOpened();
}

/// One story inside ScoreMate: picture, headline and summary, then the full story
/// in an in-app browser page (it never jumps out to Chrome).
class ArticleScreen extends StatelessWidget {
  const ArticleScreen({super.key, required this.item});
  final NewsItem item;

  @override
  Widget build(BuildContext context) {
    final img = largeImage(item.image);
    return Scaffold(
      body: CustomScrollView(slivers: [
        SliverAppBar(
          pinned: true,
          expandedHeight: img.isEmpty ? 0 : 260,
          backgroundColor: C.bg,
          foregroundColor: C.text,
          surfaceTintColor: Colors.transparent,
          actions: [
            IconButton(
              tooltip: 'Share',
              icon: const Icon(Icons.share_rounded),
              onPressed: () {
                Ads.skipNextAppOpen();
                SharePlus.instance.share(ShareParams(text: '${item.title}\n${item.link}'));
              },
            ),
          ],
          flexibleSpace: img.isEmpty
              ? null
              : FlexibleSpaceBar(
                  background: Stack(fit: StackFit.expand, children: [
                    CachedNetworkImage(
                      imageUrl: img,
                      fit: BoxFit.cover,
                      placeholder: (_, _) => Container(color: C.card2),
                      errorWidget: (_, _, _) => CachedNetworkImage(imageUrl: item.image, fit: BoxFit.cover),
                    ),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Colors.black.withValues(alpha: 0.35), Colors.transparent, C.bg],
                          stops: const [0, 0.45, 1],
                        ),
                      ),
                    ),
                  ]),
                ),
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 30),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (item.source.isNotEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                  decoration: BoxDecoration(color: C.lime, borderRadius: BorderRadius.circular(8)),
                  child: Text(item.source.toUpperCase(),
                      style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w900, color: C.onLime, letterSpacing: 0.6)),
                ),
              const SizedBox(height: 12),
              Text(item.title, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900, height: 1.2, letterSpacing: -0.6)),
              if (item.time != null) ...[
                const SizedBox(height: 8),
                Text(ago(item.time!), style: TextStyle(fontSize: 12.5, color: C.muted, fontWeight: FontWeight.w600)),
              ],
              if (item.description.isNotEmpty) ...[
                const SizedBox(height: 16),
                Text(item.description, style: TextStyle(fontSize: 16.5, height: 1.55, color: C.text.withValues(alpha: 0.88))),
              ],
              const SizedBox(height: 24),
              if (item.link.startsWith('http'))
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: () => openWebPage(context, item.link, title: item.source.isEmpty ? 'Story' : item.source),
                    style: FilledButton.styleFrom(
                      backgroundColor: C.lime,
                      foregroundColor: C.onLime,
                      padding: const EdgeInsets.symmetric(vertical: 15),
                      shape: const StadiumBorder(),
                    ),
                    icon: const Icon(Icons.article_rounded),
                    label: const Text('Read the full story', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                  ),
                ),
              const SizedBox(height: 18),
              const BannerSlot(large: true),
            ]),
          ),
        ),
      ]),
    );
  }
}

void openWebPage(BuildContext context, String url, {String title = ''}) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => WebPageScreen(url: url, title: title)));

/// A web page shown inside the app, with a progress bar and "open in browser" as a fallback.
class WebPageScreen extends StatefulWidget {
  const WebPageScreen({super.key, required this.url, this.title = ''});
  final String url;
  final String title;
  @override
  State<WebPageScreen> createState() => _WebPageScreenState();
}

class _WebPageScreenState extends State<WebPageScreen> {
  late final WebViewController _web;
  int _progress = 0;
  String _pageTitle = '';

  @override
  void initState() {
    super.initState();
    _web = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.white)
      ..setNavigationDelegate(NavigationDelegate(
        onProgress: (p) => mounted ? setState(() => _progress = p) : null,
        onPageFinished: (_) async {
          final t = await _web.getTitle();
          if (mounted && t != null) setState(() => _pageTitle = t);
        },
        // Links to apps (intent:, mailto:, market:) are not opened inside the page.
        onNavigationRequest: (r) => r.url.startsWith('http') ? NavigationDecision.navigate : NavigationDecision.prevent,
      ))
      ..loadRequest(Uri.parse(widget.url));
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (await _web.canGoBack()) {
          await _web.goBack();
        } else if (context.mounted) {
          Navigator.of(context).pop();
        }
      },
      child: Scaffold(
        appBar: AppBar(
          backgroundColor: C.bg,
          foregroundColor: C.text,
          surfaceTintColor: Colors.transparent,
          leading: IconButton(icon: const Icon(Icons.close_rounded), tooltip: 'Close', onPressed: () => Navigator.of(context).pop()),
          titleSpacing: 0,
          title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(_pageTitle.isNotEmpty ? _pageTitle : widget.title,
                maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
            Text(Uri.tryParse(widget.url)?.host ?? '', maxLines: 1, style: TextStyle(fontSize: 11.5, color: C.muted)),
          ]),
          actions: [
            IconButton(tooltip: 'Reload', icon: const Icon(Icons.refresh_rounded), onPressed: () => _web.reload()),
            PopupMenuButton<String>(
              onSelected: (v) async {
                final current = await _web.currentUrl() ?? widget.url;
                if (v == 'share') {
                  Ads.skipNextAppOpen();
                  SharePlus.instance.share(ShareParams(text: current));
                } else {
                  openLink(current);
                }
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'share', child: Text('Share link')),
                PopupMenuItem(value: 'browser', child: Text('Open in browser')),
              ],
            ),
          ],
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(2),
            child: _progress < 100
                ? LinearProgressIndicator(value: _progress / 100, minHeight: 2, color: C.lime, backgroundColor: Colors.transparent)
                : const SizedBox(height: 2),
          ),
        ),
        body: WebViewWidget(controller: _web),
      ),
    );
  }
}
