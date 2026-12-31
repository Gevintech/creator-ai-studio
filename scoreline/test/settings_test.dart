import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:scoreline/models.dart';
import 'package:scoreline/remote_settings.dart';

void main() {
  test('missing settings use the defaults', () {
    final s = RemoteSettings.fromJson(null);
    expect(s.scoresUrl, defaultScoresUrl);
    expect(s.pollSeconds, 20);
    expect(s.adsEnabled, isTrue);
    expect(s.leagues, contains('eng.1'));
  });

  test('admin values are read and kept safe', () {
    final s = RemoteSettings.fromJson({
      'scoresUrl': 'http://insecure.example', // not https: ignored
      'pollSeconds': 5,
      'leagues': {'0': 'eng.1', '1': 'nope', '2': 'all'}, // database array as a map
      'defaultLeague': 'xxx',
      'interstitialEvery': 1,
      'adsEnabled': false,
      'maintenance': true,
      'announcement': {'active': true, 'id': 'a1', 'title': 'Hi'},
    });
    expect(s.scoresUrl, defaultScoresUrl);
    expect(s.safePollSeconds, 15);
    expect(s.leagues, ['eng.1']);
    expect(s.defaultLeague, 'all');
    expect(s.interstitialEvery, 2);
    expect(s.adsEnabled, isFalse);
    expect(s.maintenance, isTrue);
    expect(s.announcement.visible, isTrue);
  });

  test('settings round-trip through JSON', () {
    final a = RemoteSettings.fromJson({'featured': ['1', '2'], 'minVersionCode': 2005, 'bannerUnit': 'x/y'});
    final b = RemoteSettings.fromJson(a.toJson());
    expect(b.toJson(), a.toJson());
  });

  test('game parsing and labels', () {
    final g = Game.fromJson({'id': 401931826, 'state': 'in', 'clock': "45'", 'status': 'Halftime', 'home_score': '1'})!;
    expect(g.id, '401931826');
    expect(g.label, 'HT');
    expect(g.homeScore, 1);
    expect(Game.fromJson({'id': '1', 'state': 'post', 'status': 'Full Time'})!.label, 'FT');
    expect(Game.fromJson({'id': '1', 'state': 'post', 'status': 'AET'})!.label, 'AET');
    expect(Game.fromJson({'state': 'in'}), isNull);
    expect(Game.fromJson('junk'), isNull);
  });

  test('admin app uses the same settings file', () {
    final admin = File('../scoreline_admin/lib/remote_settings.dart');
    expect(admin.existsSync(), isTrue);
    expect(admin.readAsStringSync(), File('lib/remote_settings.dart').readAsStringSync(),
        reason: 'Copy scoreline/lib/remote_settings.dart to scoreline_admin/lib/');
  });
}
