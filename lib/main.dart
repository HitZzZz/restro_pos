import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import 'data/firestore_backend.dart';
import 'firebase_options.dart';
import 'screens/home_shell.dart';
import 'screens/public_bill_screen.dart';
import 'screens/login_screen.dart';
import 'state/pos_store.dart';
import 'state/session.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);

  // A customer opening a bill link (/b/<id>) gets just their bill: no
  // sign-in and no offline cache on their device.
  final segments = Uri.base.pathSegments.where((s) => s.isNotEmpty).toList();
  if (kIsWeb && segments.length == 2 && segments.first == 'b') {
    runApp(PublicBillApp(
      load: () => FirestoreBackend.loadPublicBill(
          FirebaseFirestore.instance, segments[1]),
    ));
    return;
  }

  // Keep working without internet: reads come from the local cache and
  // writes sync when the connection returns (also on web).
  FirebaseFirestore.instance.settings = const Settings(
    persistenceEnabled: true,
    cacheSizeBytes: Settings.CACHE_SIZE_UNLIMITED,
  );
  final theme = await ThemeController.load();
  runApp(RestroPosApp(session: FirebaseSession(), theme: theme));
}

class RestroPosApp extends StatelessWidget {
  RestroPosApp({super.key, required this.session, ThemeController? theme})
      : theme = theme ?? ThemeController();

  final AppSession session;
  final ThemeController theme;

  @override
  Widget build(BuildContext context) {
    return ThemeScope(
      controller: theme,
      child: SessionScope(
        session: session,
        child: ListenableBuilder(
          listenable: Listenable.merge([session, theme]),
          builder: (context, _) {
            final store = session.store;
            return MaterialApp(
              title: 'RestroPOS',
              debugShowCheckedModeBanner: false,
              theme: AppTheme.light(),
              darkTheme: AppTheme.dark(),
              themeMode: theme.mode,
              // The store wraps the Navigator so dialogs and sheets can use it.
              builder: (context, child) => store == null
                  ? child!
                  : PosScope(store: store, child: child!),
              home: const AuthGate(),
            );
          },
        ),
      ),
    );
  }
}

/// Picks the first screen from the sign-in state.
class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    return switch (session.status) {
      SessionStatus.loading =>
        const Scaffold(body: Center(child: CircularProgressIndicator())),
      SessionStatus.signedOut => const LoginScreen(),
      SessionStatus.needsRestaurant => const CreateRestaurantScreen(),
      SessionStatus.ready => HomeShell(key: ObjectKey(session.store)),
    };
  }
}
