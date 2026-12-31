import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'config.dart';
import 'screens/shell.dart';
import 'services/ads.dart';
import 'services/notifications.dart';
import 'state.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.light,
    systemNavigationBarColor: C.bg,
    systemNavigationBarIconBrightness: Brightness.light,
  ));
  final state = AppState();
  await Future.wait([state.load(), Reminders.init()]);
  runApp(ScoreLineApp(state: state));
  // Consent form and ad SDK start after the first frame so launch stays fast.
  Ads.init();
}

class ScoreLineApp extends StatelessWidget {
  const ScoreLineApp({super.key, required this.state});
  final AppState state;
  @override
  Widget build(BuildContext context) {
    return AppScope(
      notifier: state,
      child: MaterialApp(
        title: AppConfig.appName,
        debugShowCheckedModeBanner: false,
        theme: buildTheme(),
        home: const Shell(),
      ),
    );
  }
}
