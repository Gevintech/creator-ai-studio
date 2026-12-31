/// Settings the admin app writes to Firebase (Realtime Database, path /config) and
/// ScoreLine reads on launch. The same file is in scoreline/ and scoreline_admin/:
/// keep both copies identical.
library;

const defaultScoresUrl = 'https://live-scores.gevintechsolutions.workers.dev';

/// Leagues the scores endpoint accepts, with display names.
const allLeagues = <String, String>{
  'all': 'All leagues',
  'eng.1': 'Premier League',
  'eng.2': 'Championship',
  'esp.1': 'La Liga',
  'ita.1': 'Serie A',
  'ger.1': 'Bundesliga',
  'fra.1': 'Ligue 1',
  'ned.1': 'Eredivisie',
  'por.1': 'Primeira Liga',
  'tur.1': 'Süper Lig',
  'ksa.1': 'Saudi Pro League',
  'usa.1': 'MLS',
  'mex.1': 'Liga MX',
  'bra.1': 'Brasileirão',
  'arg.1': 'Liga Profesional',
  'uefa.champions': 'Champions League',
  'uefa.europa': 'Europa League',
};

const leagueCountry = <String, String>{
  'eng.1': 'England',
  'eng.2': 'England',
  'esp.1': 'Spain',
  'ita.1': 'Italy',
  'ger.1': 'Germany',
  'fra.1': 'France',
  'ned.1': 'Netherlands',
  'por.1': 'Portugal',
  'tur.1': 'Turkey',
  'ksa.1': 'Saudi Arabia',
  'usa.1': 'USA',
  'mex.1': 'Mexico',
  'bra.1': 'Brazil',
  'arg.1': 'Argentina',
  'uefa.champions': 'Europe',
  'uefa.europa': 'Europe',
};

bool _b(Object? v, bool d) => v is bool ? v : d;
int _i(Object? v, int d) => v is num ? v.toInt() : int.tryParse('$v') ?? d;
String _s(Object? v, String d) => v is String ? v : d;
List<String> _l(Object? v, List<String> d) {
  if (v is List) return v.whereType<String>().toList();
  // Realtime Database turns some arrays into maps keyed "0", "1", ...
  if (v is Map) return v.values.whereType<String>().toList();
  return d;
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

class RemoteSettings {
  // Scores
  final String scoresUrl;
  final int pollSeconds;
  final List<String> leagues; // slugs shown on the Leagues tab
  final String defaultLeague;
  final List<String> featured; // game ids pinned to the top
  final List<String> hidden; // game ids never shown

  // Ads
  final bool adsEnabled;
  final bool bannersEnabled;
  final bool interstitialEnabled;
  final int interstitialEvery;
  final int interstitialGapMinutes;
  final int bannerEveryGroups;
  final String bannerUnit;
  final String interstitialUnit;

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
    this.scoresUrl = defaultScoresUrl,
    this.pollSeconds = 20,
    this.leagues = const [
      'eng.1', 'esp.1', 'ita.1', 'ger.1', 'fra.1', 'uefa.champions', 'uefa.europa', 'eng.2', 'ned.1', 'por.1',
      'tur.1', 'ksa.1', 'usa.1', 'mex.1', 'bra.1', 'arg.1',
    ],
    this.defaultLeague = 'all',
    this.featured = const [],
    this.hidden = const [],
    this.adsEnabled = true,
    this.bannersEnabled = true,
    this.interstitialEnabled = true,
    this.interstitialEvery = 4,
    this.interstitialGapMinutes = 3,
    this.bannerEveryGroups = 6,
    this.bannerUnit = 'ca-app-pub-3940256099942544/6300978111',
    this.interstitialUnit = 'ca-app-pub-3940256099942544/1033173712',
    this.maintenance = false,
    this.maintenanceMessage = "We're updating ScoreLine. Please check back shortly.",
    this.minVersionCode = 0,
    this.updateMessage = 'A new version of ScoreLine is available. Please update to continue.',
    this.announcement = const Announcement(),
    this.supportEmail = 'Gevintechsolutions@gmail.com',
    this.privacyUrl = '',
    this.shareText = 'Follow live football scores with ScoreLine',
  });

  static const defaults = RemoteSettings();

  /// The endpoint refuses nothing faster than 15 s; never poll quicker than that.
  int get safePollSeconds => pollSeconds < 15 ? 15 : pollSeconds;

  factory RemoteSettings.fromJson(Object? raw) {
    final j = _m(raw);
    const d = defaults;
    final url = _s(j['scoresUrl'], d.scoresUrl).trim();
    final league = _s(j['defaultLeague'], d.defaultLeague);
    return RemoteSettings(
      scoresUrl: url.startsWith('https://') ? url : d.scoresUrl,
      pollSeconds: _i(j['pollSeconds'], d.pollSeconds),
      leagues: _l(j['leagues'], d.leagues).where(allLeagues.containsKey).where((s) => s != 'all').toList(),
      defaultLeague: allLeagues.containsKey(league) ? league : 'all',
      featured: _l(j['featured'], d.featured),
      hidden: _l(j['hidden'], d.hidden),
      adsEnabled: _b(j['adsEnabled'], d.adsEnabled),
      bannersEnabled: _b(j['bannersEnabled'], d.bannersEnabled),
      interstitialEnabled: _b(j['interstitialEnabled'], d.interstitialEnabled),
      interstitialEvery: _i(j['interstitialEvery'], d.interstitialEvery).clamp(2, 50),
      interstitialGapMinutes: _i(j['interstitialGapMinutes'], d.interstitialGapMinutes).clamp(1, 120),
      bannerEveryGroups: _i(j['bannerEveryGroups'], d.bannerEveryGroups).clamp(2, 50),
      bannerUnit: _s(j['bannerUnit'], d.bannerUnit).trim().isEmpty ? d.bannerUnit : _s(j['bannerUnit'], d.bannerUnit).trim(),
      interstitialUnit: _s(j['interstitialUnit'], d.interstitialUnit).trim().isEmpty
          ? d.interstitialUnit
          : _s(j['interstitialUnit'], d.interstitialUnit).trim(),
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
        'scoresUrl': scoresUrl,
        'pollSeconds': pollSeconds,
        'leagues': leagues,
        'defaultLeague': defaultLeague,
        'featured': featured,
        'hidden': hidden,
        'adsEnabled': adsEnabled,
        'bannersEnabled': bannersEnabled,
        'interstitialEnabled': interstitialEnabled,
        'interstitialEvery': interstitialEvery,
        'interstitialGapMinutes': interstitialGapMinutes,
        'bannerEveryGroups': bannerEveryGroups,
        'bannerUnit': bannerUnit,
        'interstitialUnit': interstitialUnit,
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
