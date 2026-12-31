import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:scoreline/models.dart';
import 'package:scoreline/remote_settings.dart';

import 'helpers.dart';

void main() {
  test('missing settings use the defaults', () {
    final s = RemoteSettings.fromJson(null);
    expect(s.apiUrl, defaultApiUrl);
    expect(s.scoresUrl, defaultScoresUrl);
    expect(s.backupEnabled, isTrue);
    expect(s.pollSeconds, 20);
    expect(s.adsEnabled, isTrue);
    expect(s.alertsEnabled, isTrue);
    expect(s.leagues.first.key, 'EnglandPremierLeague');
  });

  test('admin values are read and kept safe', () {
    final s = RemoteSettings.fromJson({
      'apiUrl': 'http://insecure.example', // not https: ignored
      'scoresUrl': 'https://backup.example/',
      'pollSeconds': 5,
      'leagues': {
        '0': {'key': 'ItalySerieA', 'name': 'Serie A', 'country': 'Italy'},
        '1': {'key': 'bad key!', 'name': 'x'},
        '2': 'junk',
      }, // database array as a map
      'interstitialEvery': 1,
      'adsEnabled': false,
      'newsEnabled': false,
      'maintenance': true,
      'announcement': {'active': true, 'id': 'a1', 'title': 'Hi'},
    });
    expect(s.apiUrl, defaultApiUrl);
    expect(s.scoresUrl, 'https://backup.example');
    expect(s.safePollSeconds, 15);
    expect(s.leagues.map((l) => l.key), ['ItalySerieA']);
    expect(s.interstitialEvery, 2);
    expect(s.adsEnabled, isFalse);
    expect(s.newsEnabled, isFalse);
    expect(s.maintenance, isTrue);
    expect(s.announcement.visible, isTrue);
  });

  test('settings round-trip through JSON', () {
    final a = RemoteSettings.fromJson({'featured': ['1', '2'], 'minVersionCode': 2005, 'bannerUnit': 'x/y', 'backupEnabled': false});
    final b = RemoteSettings.fromJson(jsonDecode(jsonEncode(a.toJson())));
    expect(b.toJson(), a.toJson());
  });

  test('backup game parsing and labels', () {
    final g = Game.fromJson({'id': 401931826, 'state': 'in', 'clock': "45'", 'status': 'Halftime', 'home_score': '1'})!;
    expect(g.id, '401931826');
    expect(g.label, 'HT');
    expect(g.homeScore, 1);
    expect(g.isPrimary, isFalse);
    expect(Game.fromJson({'id': '1', 'state': 'post', 'status': 'Full Time'})!.label, 'FT');
    expect(Game.fromJson({'id': '1', 'state': 'post', 'status': 'AET'})!.label, 'AET');
    expect(Game.fromJson({'state': 'in'}), isNull);
    expect(Game.fromJson('junk'), isNull);
  });

  group('main API samples', () {
    test('/live', () {
      final games = parsePrimaryLive(jsonDecode(fixture('live.json')));
      expect(games, isNotEmpty);
      final g = games.firstWhere((g) => g.id == '3907978');
      expect(g.home, 'Team FC');
      expect(g.homeScore, 2);
      expect(g.awayScore, 1);
      expect(g.label, "67'");
      expect(g.league, 'Egypt · Second League');
      expect(g.leagueKey, 'EgyptSecondLeague');
      expect(parsePrimaryLive({'error': 'x'}), isEmpty);
    });

    test('/match with events, line-ups, head-to-head and form', () {
      final d = MatchDetail.fromJson(jsonDecode(fixture('match.json')))!;
      expect(d.game.home, 'Felgueiras');
      expect(d.game.label, 'FT');
      expect(d.game.homeScore, 2);
      expect(d.events.where((e) => e.isGoal).length, 2);
      final varCheck = d.events.firstWhere((e) => e.type == 'var');
      expect(varCheck.side, Side.away);
      expect(varCheck.assist, contains('Disallowed'));
      expect(d.events.map((e) => e.sortMinute).toList(), [...d.events.map((e) => e.sortMinute)]..sort());
      expect(d.lineups.home.length, 11);
      expect(d.lineups.homeFormation, '4-4-2');
      expect(d.lineups.home.first.y, 0.05);
      expect(d.hasH2H, isTrue);
      expect(d.h2hHomeWins, 1);
      expect(d.homeForm, isNotEmpty);
      expect(d.stats, isEmpty, reason: 'all-empty stats are hidden');
    });

    test('/commentary', () {
      final c = Commentary.fromJson(jsonDecode(fixture('commentary.json')));
      expect(c.lineups.away.length, 11);
      expect(c.lineups.awayFormation, '4-2-3-1');
      expect(c.lineups.homeBench, isNotEmpty);
      final ticker = Commentary.fromJson({
        'liveticker': [
          {'minute': '12', 'comment': 'Great save!', 'important': true},
          {'minute': '13', 'text': 'Corner'},
          {'minute': '14'},
        ],
      }).ticker;
      expect(ticker.length, 2);
      expect(ticker.first.important, isTrue);
      final stats = parseStats({
        'localteam': {'possestiontime': '61', 'corners': '7', 'fouls': ''},
        'visitorteam': {'possestiontime': '39%', 'corners': '3', 'fouls': ''},
      });
      expect(stats.map((s) => s.label), ['Possession', 'Corners']);
      expect(stats.first.home, '61%');
      expect(stats[1].homeShare, closeTo(0.7, 0.001));
    });

    test('/table', () {
      final t = LeagueTable.fromJson(jsonDecode(fixture('table.json')));
      expect(t.isEmpty, isFalse);
      final rows = t.groups.first.rows;
      expect(rows.first.position, 1);
      expect(rows.length, 20);
      expect(rows.first.points, greaterThanOrEqualTo(rows.last.points));
      expect(rows.first.teamId, isNotEmpty);
      expect(LeagueTable.fromJson({'groups': []}).isEmpty, isTrue);
    });

    test('/team', () {
      final t = TeamInfo.fromJson(jsonDecode(fixture('team.json')), '9259')!;
      expect(t.name, isNotEmpty);
      expect(t.squad, isNotEmpty);
      expect(t.venue, isNotEmpty);
      expect(t.fixtures, isNotEmpty);
      expect(t.trophies.every((x) => x.count > 0), isTrue);
      expect(TeamInfo.fromJson({}, '1'), isNull);
    });

    test('/players and /news', () {
      final p = TopPlayer.listFromJson(jsonDecode(fixture('players.json')));
      expect(p.first.rank, 1);
      expect(p.first.value, startsWith('€'));
      expect(const TopPlayer(rank: 1, id: '', name: 'x', marketValue: 180000000).value, '€180m');
      expect(const TopPlayer(rank: 1, id: '', name: 'x', marketValue: 2500000).value, '€2.5m');
      final n = NewsItem.listFromJson(jsonDecode(fixture('news.json')));
      expect(n, isNotEmpty);
      expect(n.first.link, startsWith('http'));
      expect(n.first.source, isNotEmpty);
    });
  });

  test('admin app uses the same settings file', () {
    final admin = File('../scoreline_admin/lib/remote_settings.dart');
    expect(admin.existsSync(), isTrue);
    expect(admin.readAsStringSync(), File('lib/remote_settings.dart').readAsStringSync(),
        reason: 'Copy scoreline/lib/remote_settings.dart to scoreline_admin/lib/');
  });

  group('ads', () {
    test('real ScoreMate ad units by default; saved Google test ids are replaced', () {
      const d = RemoteSettings.defaults;
      for (final u in [d.bannerUnit, d.interstitialUnit, d.rewardedUnit, d.rewardedInterstitialUnit, d.appOpenUnit]) {
        expect(u, startsWith('ca-app-pub-2384663235959498/'));
      }
      final s = RemoteSettings.fromJson({
        'bannerUnit': 'ca-app-pub-3940256099942544/6300978111',
        'rewardedUnit': 'ca-app-pub-1111111111111111/22',
        'appOpenUnit': 'nonsense',
        'adFreeMinutes': 99999,
        'appOpenGapMinutes': 0,
        'rewardedEnabled': false,
      });
      expect(s.bannerUnit, d.bannerUnit);
      expect(s.rewardedUnit, 'ca-app-pub-1111111111111111/22');
      expect(s.appOpenUnit, d.appOpenUnit);
      expect(s.adFreeMinutes, 1440);
      expect(s.appOpenGapMinutes, 1);
      expect(s.rewardedEnabled, isFalse);
      expect(RemoteSettings.fromJson(s.toJson()).rewardedUnit, s.rewardedUnit);
    });
  });
}
