import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';

import 'backend.dart';
import 'firebase_options.dart';
import 'screens/gate.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.android);
  runApp(AdminApp(backend: FirebaseBackend()));
}

class AdminApp extends StatelessWidget {
  const AdminApp({super.key, required this.backend});
  final AdminBackend backend;
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'ScoreMate Admin',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      home: Gate(backend: backend),
    );
  }
}
