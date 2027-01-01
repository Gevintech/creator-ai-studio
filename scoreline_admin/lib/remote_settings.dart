/// Settings the admin app writes to Firebase (Realtime Database, path /config) and
/// ScoreMate reads on launch. The same file is in scoreline/ and scoreline_admin/:
/// keep both copies identical.
library;

/// Main football API (live, match details, tables, teams, players, news).
const defaultApiUrl = 'https://apifootball.gevintechsolutions.workers.dev';

/// Backup live-scores feed, used when the main API fails, and for today's
/// upcoming and finished games (the main /live only lists games in play).
const defaultScoresUrl = 'https://live-scores.gevintechsolutions.workers.dev';

/// A competition with a standings table on the main API.
class LeagueRef {
  final String key; // e.g. EnglandPremierLeague
  final String name;
  final String country;
  const LeagueRef(this.key, this.name, this.country);

  static LeagueRef? fromJson(Object? v) {
    if (v is! Map) return null;
    final key = '${v['key'] ?? ''}'.trim();
    if (!RegExp(r'^[A-Za-z0-9]{3,80}$').hasMatch(key)) return null;
    final name = '${v['name'] ?? ''}'.trim();
    return LeagueRef(key, name.isEmpty ? key : name, '${v['country'] ?? ''}'.trim());
  }

  Map<String, dynamic> toJson() => {'key': key, 'name': name, 'country': country};
}

const defaultLeagues = <LeagueRef>[
  LeagueRef('EnglandPremierLeague', 'Premier League', 'England'),
  LeagueRef('EurocupsUEFAChampionsLeague', 'Champions League', 'Europe'),
  LeagueRef('SpainPrimeraDivision', 'La Liga', 'Spain'),
  LeagueRef('ItalySerieA', 'Serie A', 'Italy'),
  LeagueRef('GermanyBundesliga', 'Bundesliga', 'Germany'),
  LeagueRef('FranceLigue1', 'Ligue 1', 'France'),
  LeagueRef('EurocupsUEFAEuropaLeague', 'Europa League', 'Europe'),
  LeagueRef('EnglandChampionship', 'Championship', 'England'),
  LeagueRef('NetherlandsEredivisie', 'Eredivisie', 'Netherlands'),
  LeagueRef('PortugalPrimeiraLiga', 'Primeira Liga', 'Portugal'),
  LeagueRef('TurkeySuperLig', 'Süper Lig', 'Turkey'),
  LeagueRef('SaudiArabiaProLeague', 'Saudi Pro League', 'Saudi Arabia'),
  LeagueRef('BrazilSerieA', 'Brasileirão', 'Brazil'),
  LeagueRef('MexicoLigaMX', 'Liga MX', 'Mexico'),
  LeagueRef('EgyptPremierLeague', 'Egyptian Premier League', 'Egypt'),
  LeagueRef('TanzaniaLigikuuBara', 'Ligi Kuu Bara', 'Tanzania'),
];

/// Competitions whose match alerts go to every phone with featured alerts on.
const defaultBigLeagues = <String>[
  'EnglandPremierLeague',
  'EurocupsUEFAChampionsLeague',
  'SpainPrimeraDivision',
  'ItalySerieA',
  'GermanyBundesliga',
  'FranceLigue1',
  'EurocupsUEFAEuropaLeague',
];

bool _b(Object? v, bool d) => v is bool ? v : d;
int _i(Object? v, int d) => v is num ? v.toInt() : int.tryParse('$v') ?? d;
String _s(Object? v, String d) => v is String ? v : d;
List<Object?> _raw(Object? v) {
  if (v is List) return v;
  // Realtime Database turns some arrays into maps keyed "0", "1", ...
  if (v is Map) {
    final keys = v.keys.map((k) => '$k').toList()..sort((a, b) => (int.tryParse(a) ?? 0).compareTo(int.tryParse(b) ?? 0));
    return [for (final k in keys) v[k] ?? v[int.tryParse(k)]];
  }
  return const [];
}

List<String> _l(Object? v, List<String> d) => v == null ? d : _raw(v).whereType<String>().toList();
String _url(Object? v, String d) {
  final s = _s(v, d).trim();
  final clean = s.endsWith('/') ? s.substring(0, s.length - 1) : s;
  return clean.startsWith('https://') ? clean : d;
}

Map<String, dynamic> _m(Object? v) => v is Map ? v.map((k, val) => MapEntry('$k', val)) : <String, dynamic>{};

class Announcement {
  final bool active;
  final String id;
  final String title;
  final String body;
  final String link;
  const Announcement({this.active = false, this.id = '', this.title = '', this.body = '', this.link = ''});
  factory Announcement.fromJson(Map<String, dynamic> j) => Announcement(
        active: _b(j['active'], false),
        id: _s(j['id'], ''),
        title: _s(j['title'], ''),
        body: _s(j['body'], ''),
        link: _s(j['link'], ''),
      );
  Map<String, dynamic> toJson() => {'active': active, 'id': id, 'title': title, 'body': body, 'link': link};
  bool get visible => active && (title.isNotEmpty || body.isNotEmpty);
}

/// Google's sample AdMob publisher (test ads only).
const testPublisher = 'ca-app-pub-3940256099942544';

class RemoteSettings {
  // Data sources
  final String apiUrl;
  final String scoresUrl; // backup feed
  final bool backupEnabled;
  final int pollSeconds;
  final List<LeagueRef> leagues; // tables on the Leagues tab, also shown first on Matches
  final List<String> featured; // game ids pinned to the top
  final List<String> hidden; // game ids never shown

  // Content
  final bool newsEnabled;

  /// Club crests from TheSportsDB (by team name); [logoApiKey] '123' is the free key.
  final bool teamLogos;
  final String logoApiKey;
  final bool playersEnabled;
  final bool alertsEnabled; // match alerts (push notifications)
  final bool bigLeagueAlerts; // alerts for every match of [bigLeagues] go to all phones
  final List<String> bigLeagues; // league keys, e.g. EnglandPremierLeague
  final bool dailyDigest; // a morning "today's big matches" notification
  final int digestHourUtc; // 0-23

  // Ads
  final bool adsEnabled;

  /// Offer ScoreMate Premium (subscription that removes ads). Existing subscribers keep it either way.
  final bool premiumEnabled;
  final bool bannersEnabled;

  /// Large 300x250 ads in the match summary, news and articles (pay more than small banners).
  final bool bigAdsEnabled;
  final bool interstitialEnabled;
  /// Rewarded interstitials now and then while moving between the footer tabs
  /// (5 s intro with Skip first; reward: every match's details for [unlockAllMinutes]).
  final bool navAdsEnabled;
  final int navAdEvery;
  final int navAdGapMinutes;
  final int unlockAllMinutes;

  final int interstitialEvery;
  final int interstitialGapMinutes;
  final int bannerEveryGroups;
  final String bannerUnit;
  final String interstitialUnit;

  /// Rewarded videos people choose to watch: unlock a match's details, or [adFreeMinutes] without ads.
  final bool rewardedEnabled;
  final int adFreeMinutes;
  final String rewardedUnit;
  final String rewardedInterstitialUnit;

  /// Full-screen ad when someone returns to the app, at most every [appOpenGapMinutes].
  final bool appOpenEnabled;
  final int appOpenGapMinutes;
  final String appOpenUnit;

  // App status
  final bool maintenance;
  final String maintenanceMessage;
  final int minVersionCode;
  final String updateMessage;
  final Announcement announcement;

  // Info
  final String supportEmail;
  final String privacyUrl;
  final String shareText;

  const RemoteSettings({
    this.apiUrl = defaultApiUrl,
    this.scoresUrl = defaultScoresUrl,
    this.backupEnabled = true,
    this.pollSeconds = 20,
    this.leagues = defaultLeagues,
    this.featured = const [],
    this.hidden = const [],
    this.newsEnabled = true,
    this.teamLogos = true,
    this.logoApiKey = '123',
    this.playersEnabled = true,
    this.alertsEnabled = true,
    this.bigLeagueAlerts = true,
    this.bigLeagues = defaultBigLeagues,
    this.dailyDigest = true,
    this.digestHourUtc = 8,
    this.adsEnabled = true,
    this.premiumEnabled = true,
    this.bannersEnabled = true,
    this.bigAdsEnabled = true,
    this.interstitialEnabled = true,
    this.navAdsEnabled = true,
    this.navAdEvery = 4,
    this.navAdGapMinutes = 3,
    this.unlockAllMinutes = 120,
    this.interstitialEvery = 2,
    this.interstitialGapMinutes = 1,
    this.bannerEveryGroups = 4,
    this.bannerUnit = 'ca-app-pub-2384663235959498/5118103760',
    this.interstitialUnit = 'ca-app-pub-2384663235959498/7416964040',
    this.rewardedEnabled = true,
    this.adFreeMinutes = 60,
    this.rewardedUnit = 'ca-app-pub-2384663235959498/9988743333',
    this.rewardedInterstitialUnit = 'ca-app-pub-2384663235959498/5397305360',
    this.appOpenEnabled = true,
    this.appOpenGapMinutes = 4,
    this.appOpenUnit = 'ca-app-pub-2384663235959498/6109208078',
    this.maintenance = false,
    this.maintenanceMessage = "We're updating ScoreMate. Please check back shortly.",
    this.minVersionCode = 0,
    this.updateMessage = 'A new version of ScoreMate is available. Please update to continue.',
    this.announcement = const Announcement(),
    this.supportEmail = 'Gevintechsolutions@gmail.com',
    this.privacyUrl = '',
    this.shareText = 'Follow live football scores with ScoreMate',
  });

  static const defaults = RemoteSettings();

  /// Never poll faster than every 15 s.
  int get safePollSeconds => pollSeconds < 15 ? 15 : pollSeconds;

  factory RemoteSettings.fromJson(Object? raw) {
    final j = _m(raw);
    const d = defaults;
    final leagues = j.containsKey('leagues')
        ? _raw(j['leagues']).map(LeagueRef.fromJson).whereType<LeagueRef>().toList()
        : d.leagues;
    String unit(String k, String def) {
      final v = _s(j[k], def).trim();
      // Google's sample ids earn nothing: an old saved test id falls back to ScoreMate's own.
      if (v.isEmpty || v.startsWith(testPublisher) || !v.startsWith('ca-app-pub-')) return def;
      return v;
    }

    return RemoteSettings(
      apiUrl: _url(j['apiUrl'], d.apiUrl),
      scoresUrl: _url(j['scoresUrl'], d.scoresUrl),
      backupEnabled: _b(j['backupEnabled'], d.backupEnabled),
      pollSeconds: _i(j['pollSeconds'], d.pollSeconds).clamp(15, 300),
      leagues: leagues,
      featured: _l(j['featured'], d.featured),
      hidden: _l(j['hidden'], d.hidden),
      newsEnabled: _b(j['newsEnabled'], d.newsEnabled),
      teamLogos: _b(j['teamLogos'], d.teamLogos),
      logoApiKey: () {
        final k = _s(j['logoApiKey'], d.logoApiKey).trim();
        return RegExp(r'^[A-Za-z0-9]{1,64}$').hasMatch(k) ? k : d.logoApiKey;
      }(),
      playersEnabled: _b(j['playersEnabled'], d.playersEnabled),
      alertsEnabled: _b(j['alertsEnabled'], d.alertsEnabled),
      bigLeagueAlerts: _b(j['bigLeagueAlerts'], d.bigLeagueAlerts),
      bigLeagues: _l(j['bigLeagues'], d.bigLeagues).where((k) => RegExp(r'^[A-Za-z0-9]{3,80}$').hasMatch(k)).toList(),
      dailyDigest: _b(j['dailyDigest'], d.dailyDigest),
      digestHourUtc: _i(j['digestHourUtc'], d.digestHourUtc).clamp(0, 23),
      adsEnabled: _b(j['adsEnabled'], d.adsEnabled),
      premiumEnabled: _b(j['premiumEnabled'], d.premiumEnabled),
      bannersEnabled: _b(j['bannersEnabled'], d.bannersEnabled),
      bigAdsEnabled: _b(j['bigAdsEnabled'], d.bigAdsEnabled),
      interstitialEnabled: _b(j['interstitialEnabled'], d.interstitialEnabled),
      navAdsEnabled: _b(j['navAdsEnabled'], d.navAdsEnabled),
      navAdEvery: _i(j['navAdEvery'], d.navAdEvery).clamp(2, 30),
      navAdGapMinutes: _i(j['navAdGapMinutes'], d.navAdGapMinutes).clamp(1, 120),
      unlockAllMinutes: _i(j['unlockAllMinutes'], d.unlockAllMinutes).clamp(15, 1440),
      interstitialEvery: _i(j['interstitialEvery'], d.interstitialEvery).clamp(2, 50),
      interstitialGapMinutes: _i(j['interstitialGapMinutes'], d.interstitialGapMinutes).clamp(1, 120),
      bannerEveryGroups: _i(j['bannerEveryGroups'], d.bannerEveryGroups).clamp(1, 50),
      bannerUnit: unit('bannerUnit', d.bannerUnit),
      interstitialUnit: unit('interstitialUnit', d.interstitialUnit),
      rewardedEnabled: _b(j['rewardedEnabled'], d.rewardedEnabled),
      adFreeMinutes: _i(j['adFreeMinutes'], d.adFreeMinutes).clamp(0, 1440),
      rewardedUnit: unit('rewardedUnit', d.rewardedUnit),
      rewardedInterstitialUnit: unit('rewardedInterstitialUnit', d.rewardedInterstitialUnit),
      appOpenEnabled: _b(j['appOpenEnabled'], d.appOpenEnabled),
      appOpenGapMinutes: _i(j['appOpenGapMinutes'], d.appOpenGapMinutes).clamp(1, 240),
      appOpenUnit: unit('appOpenUnit', d.appOpenUnit),
      maintenance: _b(j['maintenance'], d.maintenance),
      maintenanceMessage: _s(j['maintenanceMessage'], d.maintenanceMessage),
      minVersionCode: _i(j['minVersionCode'], d.minVersionCode),
      updateMessage: _s(j['updateMessage'], d.updateMessage),
      announcement: Announcement.fromJson(_m(j['announcement'])),
      supportEmail: _s(j['supportEmail'], d.supportEmail),
      privacyUrl: _s(j['privacyUrl'], d.privacyUrl),
      shareText: _s(j['shareText'], d.shareText),
    );
  }

  Map<String, dynamic> toJson() => {
        'apiUrl': apiUrl,
        'scoresUrl': scoresUrl,
        'backupEnabled': backupEnabled,
        'pollSeconds': pollSeconds,
        'leagues': [for (final l in leagues) l.toJson()],
        'featured': featured,
        'hidden': hidden,
        'newsEnabled': newsEnabled,
        'teamLogos': teamLogos,
        'logoApiKey': logoApiKey,
        'playersEnabled': playersEnabled,
        'alertsEnabled': alertsEnabled,
        'bigLeagueAlerts': bigLeagueAlerts,
        'bigLeagues': bigLeagues,
        'dailyDigest': dailyDigest,
        'digestHourUtc': digestHourUtc,
        'adsEnabled': adsEnabled,
        'premiumEnabled': premiumEnabled,
        'bannersEnabled': bannersEnabled,
        'bigAdsEnabled': bigAdsEnabled,
        'interstitialEnabled': interstitialEnabled,
        'navAdsEnabled': navAdsEnabled,
        'navAdEvery': navAdEvery,
        'navAdGapMinutes': navAdGapMinutes,
        'unlockAllMinutes': unlockAllMinutes,
        'interstitialEvery': interstitialEvery,
        'interstitialGapMinutes': interstitialGapMinutes,
        'bannerEveryGroups': bannerEveryGroups,
        'bannerUnit': bannerUnit,
        'interstitialUnit': interstitialUnit,
        'rewardedEnabled': rewardedEnabled,
        'adFreeMinutes': adFreeMinutes,
        'rewardedUnit': rewardedUnit,
        'rewardedInterstitialUnit': rewardedInterstitialUnit,
        'appOpenEnabled': appOpenEnabled,
        'appOpenGapMinutes': appOpenGapMinutes,
        'appOpenUnit': appOpenUnit,
        'maintenance': maintenance,
        'maintenanceMessage': maintenanceMessage,
        'minVersionCode': minVersionCode,
        'updateMessage': updateMessage,
        'announcement': announcement.toJson(),
        'supportEmail': supportEmail,
        'privacyUrl': privacyUrl,
        'shareText': shareText,
      };
}
