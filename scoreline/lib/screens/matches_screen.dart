import 'dart:async';

import 'package:flutter/material.dart';

import '../config.dart';
import '../models.dart';
import '../services/ads.dart';
import '../services/api.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'league_screen.dart';
import 'match_screen.dart';
import 'shell.dart';

enum MatchFilter { all, live, favorites, upcoming, finished }

DateTime dayOf(DateTime d) => DateTime(d.year, d.month, d.day);

void openMatch(BuildContext context, Match m) {
  Ads.onMatchOpened();
  Navigator.of(context).push(MaterialPageRoute(builder: (_) => MatchScreen(match: m)));
}

void openLeague(BuildContext context, League l) {
  Navigator.of(context).push(MaterialPageRoute(builder: (_) => LeagueScreen(league: l)));
}

class MatchesScreen extends StatefulWidget {
  const MatchesScreen({super.key});
  @override
  State<MatchesScreen> createState() => _MatchesScreenState();
}

class _MatchesScreenState extends State<MatchesScreen> with WidgetsBindingObserver {
  DateTime _day = dayOf(DateTime.now());
  MatchFilter _filter = MatchFilter.all;
  final Map<DateTime, List<LeagueGroup>> _cache = {};
  bool _loading = true;
  ApiException? _error;
  Timer? _timer;
  bool _searching = false;
  final _search = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
    _timer = Timer.periodic(AppConfig.liveRefresh, (_) => _autoRefresh());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _search.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) _load(silent: true);
  }

  bool get _isToday => _day == dayOf(DateTime.now());

  void _autoRefresh() {
    if (!mounted || !_isToday || AppScope.read(context).tab != 0) return;
    final now = DateTime.now();
    final groups = _cache[_day] ?? const [];
    final active = groups.any((g) => g.matches.any((m) =>
        m.isLive ||
        (m.state == MatchState.upcoming &&
            m.kickoff != null &&
            m.kickoff!.isBefore(now.add(const Duration(minutes: 5))))));
    if (active) _load(silent: true);
  }

  Future<void> _load({bool silent = false}) async {
    final day = _day;
    if (!silent) {
      setState(() {
        _loading = !_cache.containsKey(day);
        _error = null;
      });
    }
    try {
      final groups = await FootballApi.instance.matches(day);
      if (!mounted) return;
      setState(() {
        _cache[day] = groups;
        if (day == _day) {
          _loading = false;
          _error = null;
        }
      });
    } on ApiException catch (e) {
      if (!mounted || day != _day) return;
      setState(() {
        _loading = false;
        if (!_cache.containsKey(day)) _error = e;
      });
      if (silent == false && _cache.containsKey(day)) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.friendly)));
      }
    }
  }

  void _pickDay(DateTime d) {
    setState(() {
      _day = dayOf(d);
      if (_filter == MatchFilter.live && !_isToday) _filter = MatchFilter.all;
    });
    _load();
  }

  Future<void> _calendar() async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: _day,
      firstDate: now.subtract(const Duration(days: 365)),
      lastDate: now.add(const Duration(days: 365)),
      builder: (ctx, child) => Theme(
        data: Theme.of(ctx).copyWith(
          colorScheme: const ColorScheme.dark(primary: C.lime, onPrimary: C.bg, surface: C.card, onSurface: C.text),
        ),
        child: child!,
      ),
    );
    if (d != null) _pickDay(d);
  }

  List<LeagueGroup> _visible(AppState s) {
    final q = _search.text.trim().toLowerCase();
    final out = <LeagueGroup>[];
    for (final g in _cache[_day] ?? const <LeagueGroup>[]) {
      final leagueHit = q.isNotEmpty && g.league.name.toLowerCase().contains(q);
      final list = g.matches.where((m) {
        final ok = switch (_filter) {
          MatchFilter.all => true,
          MatchFilter.live => m.isLive,
          MatchFilter.favorites => s.isFavorite(m),
          MatchFilter.upcoming => m.state == MatchState.upcoming,
          MatchFilter.finished => m.state == MatchState.finished,
        };
        if (!ok) return false;
        if (q.isEmpty || leagueHit) return true;
        return m.home.name.toLowerCase().contains(q) || m.away.name.toLowerCase().contains(q);
      }).toList();
      if (list.isNotEmpty) out.add(LeagueGroup(g.league, list));
    }
    // Followed teams' matches first.
    if (_filter == MatchFilter.all && s.followedTeams.isNotEmpty) {
      final fav = out.where((g) => g.matches.any(s.isFavorite)).toList();
      out.removeWhere(fav.contains);
      out.insertAll(0, fav);
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final all = _cache[_day] ?? const <LeagueGroup>[];
    final liveCount = all.fold<int>(0, (n, g) => n + g.matches.where((m) => m.isLive).length);
    final groups = _visible(s);

    final items = <Widget>[
      _header(),
      if (_searching) _searchField(),
      _DateStrip(selected: _day, onPick: _pickDay),
      _chips(liveCount),
    ];
    if (_loading) {
      items.add(const LoadingView());
    } else if (_error != null) {
      items.add(MessageView(
        icon: Icons.wifi_off_rounded,
        title: "Couldn't load matches",
        body: _error!.friendly,
        action: 'Try again',
        onAction: _load,
      ));
    } else if (groups.isEmpty) {
      items.add(_empty(all.isEmpty));
    } else {
      for (var i = 0; i < groups.length; i++) {
        final g = groups[i];
        items.add(LeagueHeader(league: g.league, onTable: () => openLeague(context, g.league)));
        for (final m in g.matches) {
          items.add(MatchCard(match: m, favorite: s.isFavorite(m), onTap: () => openMatch(context, m)));
        }
        if (i == 0 || (i > 0 && i % 6 == 0)) items.add(BannerSlot(key: ValueKey('ad-$i')));
      }
    }
    items.add(const SizedBox(height: navClearance));

    return SafeArea(
      bottom: false,
      child: RefreshIndicator(
        color: C.lime,
        backgroundColor: C.card2,
        onRefresh: () => _load(silent: true),
        child: ListView(physics: const AlwaysScrollableScrollPhysics(), children: items),
      ),
    );
  }

  Widget _header() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 14),
      child: Row(children: [
        const Expanded(child: AppTitle()),
        SquareIcon(
          icon: _searching ? Icons.close_rounded : Icons.search_rounded,
          tooltip: 'Search',
          onTap: () => setState(() {
            _searching = !_searching;
            if (!_searching) _search.clear();
          }),
        ),
        const SizedBox(width: 8),
        SquareIcon(icon: Icons.calendar_month_rounded, tooltip: 'Pick a date', onTap: _calendar),
      ]),
    );
  }

  Widget _searchField() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
      child: TextField(
        controller: _search,
        autofocus: true,
        onChanged: (_) => setState(() {}),
        decoration: InputDecoration(
          hintText: 'Search teams or leagues',
          hintStyle: const TextStyle(color: C.muted),
          prefixIcon: const Icon(Icons.search_rounded, color: C.muted),
          filled: true,
          fillColor: C.card,
          contentPadding: const EdgeInsets.symmetric(vertical: 12),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
        ),
      ),
    );
  }

  Widget _chips(int liveCount) {
    Widget chip(MatchFilter f, String label, {Widget? leading}) => Padding(
          padding: const EdgeInsets.only(right: 8),
          child: PillButton(
            label: label,
            leading: leading,
            outlined: true,
            selected: _filter == f,
            onTap: () => setState(() => _filter = f),
          ),
        );
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(20, 0, 12, 14),
      child: Row(children: [
        chip(MatchFilter.all, 'All'),
        if (_isToday) chip(MatchFilter.live, 'Live $liveCount', leading: const LiveDot()),
        chip(MatchFilter.favorites, '★ Following'),
        chip(MatchFilter.upcoming, 'Upcoming'),
        chip(MatchFilter.finished, 'Finished'),
      ]),
    );
  }

  Widget _empty(bool noMatchesAtAll) {
    if (_search.text.trim().isNotEmpty) {
      return const MessageView(icon: Icons.search_off_rounded, title: 'No matches found', body: 'Try another team or league name.');
    }
    return switch (_filter) {
      MatchFilter.live => const MessageView(
          icon: Icons.sports_soccer_rounded, title: 'No live matches right now', body: 'Check All for later kick-offs.'),
      MatchFilter.favorites => const MessageView(
          icon: Icons.star_outline_rounded,
          title: 'Nothing followed on this day',
          body: 'Open a match and tap the star to follow a team or set a kick-off reminder.',
        ),
      _ => MessageView(
          icon: Icons.event_busy_rounded,
          title: noMatchesAtAll ? 'No matches on this day' : 'No matches here',
          body: 'Pick another date from the strip above.',
        ),
    };
  }
}

/// "ScoreLine" with the lime second word.
class AppTitle extends StatelessWidget {
  const AppTitle({super.key});
  @override
  Widget build(BuildContext context) {
    const name = AppConfig.appName;
    final split = name.indexOf(RegExp(r'(?<=[a-z])[A-Z]'));
    return Text.rich(
      TextSpan(children: [
        TextSpan(text: split > 0 ? name.substring(0, split) : name),
        if (split > 0) TextSpan(text: name.substring(split), style: const TextStyle(color: C.lime)),
      ]),
      style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800, letterSpacing: -0.8),
    );
  }
}

class _DateStrip extends StatelessWidget {
  const _DateStrip({required this.selected, required this.onPick});
  final DateTime selected;
  final ValueChanged<DateTime> onPick;
  static const _wd = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

  @override
  Widget build(BuildContext context) {
    final today = dayOf(DateTime.now());
    // Keep today in view unless the user picked a far date from the calendar.
    final centre = (selected.difference(today).inDays.abs() <= 2) ? today : selected;
    final days = [for (var i = -2; i <= 2; i++) DateTime(centre.year, centre.month, centre.day + i)];
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
      child: Row(children: [
        for (final d in days)
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(right: d == days.last ? 0 : 8),
              child: Material(
                color: d == selected ? C.lime : C.card,
                borderRadius: BorderRadius.circular(16),
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () => onPick(d),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 9),
                    child: Column(children: [
                      Text(
                        d == today ? 'Today' : _wd[d.weekday - 1],
                        style: TextStyle(fontSize: 11, color: d == selected ? C.bg : C.muted),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${d.day}',
                        style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: d == selected ? C.bg : C.text),
                      ),
                    ]),
                  ),
                ),
              ),
            ),
          ),
      ]),
    );
  }
}
