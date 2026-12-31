import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'config.dart';
import 'screens/shell.dart';
import 'services/ads.dart';
import 'services/billing_play.dart';
import 'services/push_firebase.dart';
import 'state.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final state = AppState(push: FirebasePush(), billing: PlayBilling());
  await state.load();
  runApp(ScoreMateApp(state: state));
  // Consent form and ad SDK start after the first frame so launch stays fast.
  Ads.init();
}

class ScoreMateApp extends StatelessWidget {
  const ScoreMateApp({super.key, required this.state});
  final AppState state;
  @override
  Widget build(BuildContext context) {
    return AppScope(
      notifier: state,
      child: ListenableBuilder(
        listenable: state,
        builder: (context, _) {
          final light = state.isLight;
          final icons = light ? Brightness.dark : Brightness.light;
          SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle(
            statusBarColor: Colors.transparent,
            statusBarIconBrightness: icons,
            statusBarBrightness: light ? Brightness.light : Brightness.dark,
            systemNavigationBarColor: C.bg,
            systemNavigationBarIconBrightness: icons,
          ));
          // Colours are read while building, so a theme change rebuilds the whole app.
          return MaterialApp(
            key: ValueKey(light),
            title: AppConfig.appName,
            debugShowCheckedModeBanner: false,
            theme: buildTheme(),
            home: const Shell(),
          );
        },
      ),
    );
  }
}
