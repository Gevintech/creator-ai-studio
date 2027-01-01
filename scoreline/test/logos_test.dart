import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:scoreline/services/logos.dart';

void main() {
  test('name variants drop club-type words', () {
    expect(Logos.variants('Arsenal'), ['Arsenal']);
    expect(Logos.variants('Adelaide United FC'), ['Adelaide United FC', 'Adelaide United']);
    expect(Logos.variants('FC Porto'), ['FC Porto', 'Porto']);
  });

  test('picks a football club, preferring the exact name', () {
    final j = {
      'teams': [
        {'strTeam': 'Arsenal Tula', 'strSport': 'Soccer', 'strBadge': 'https://x/tula.png'},
        {'strTeam': 'Arsenal', 'strSport': 'Soccer', 'strBadge': 'https://x/arsenal.png'},
        {'strTeam': 'Arsenal', 'strSport': 'Basketball', 'strBadge': 'https://x/bb.png'},
      ]
    };
    expect(Logos.pick(j, 'Arsenal'), 'https://x/arsenal.png');
    expect(Logos.pick({'teams': null}, 'Arsenal'), '');
    expect(Logos.pick({'teams': [{'strTeam': 'X', 'strSport': 'Soccer', 'strBadge': 'http://insecure'}]}, 'X'), '');
  });

  test('looks a team up once, remembers it and sizes images', () async {
    var calls = 0;
    Logos.reset(client: MockClient((r) async {
      calls++;
      expect(r.url.host, 'www.thesportsdb.com');
      return http.Response(jsonEncode({'teams': [{'strTeam': 'Chelsea', 'strSport': 'Soccer', 'strBadge': 'https://r2.thesportsdb.com/b/chelsea.png'}]}), 200);
    }));
    Logos.enabled = true;
    addTearDown(() => Logos.enabled = false);
    expect(Logos.urlFor('Chelsea'), isNull); // starts a look-up
    expect(Logos.urlFor('Chelsea'), isNull); // not twice
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(Logos.urlFor('chelsea '), 'https://r2.thesportsdb.com/b/chelsea.png');
    expect(calls, 1);
    expect(Logos.sized('https://r2.thesportsdb.com/b/chelsea.png', 24), endsWith('/tiny'));
    expect(Logos.sized('https://r2.thesportsdb.com/b/chelsea.png', 66), endsWith('/small'));
    Logos.on = false;
    expect(Logos.urlFor('Chelsea'), isNull); // admin switched logos off
    Logos.on = true;
  });
}
