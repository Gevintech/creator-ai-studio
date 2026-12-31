import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'config.dart';
import 'screens/shell.dart';
import 'services/ads.dart';
import 'services/billing_play.dart';
import 'services/push_firebase.dart';
import 'state.dart';
import 'theme.dart';

void main() {
  // Nothing that goes wrong in settings, ads or alerts may stop the app from opening.
  runZonedGuarded(() async {
    WidgetsFlutterBinding.ensureInitialized();
    final state = AppState(push: FirebasePush(), billing: PlayBilling());
    try {
      await state.load();
    } catch (e) {
      debugPrint('ScoreMate: saved settings could not be read: $e');
    }
    runApp(ScoreMateApp(state: state));
    // Consent form and ad SDK start a moment after the first frame, once the screen is up.
    WidgetsBinding.instance.addPostFrameCallback((_) => Future.delayed(const Duration(seconds: 2), Ads.init));
  }, (e, s) => debugPrint('ScoreMate: $e\n$s'));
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
