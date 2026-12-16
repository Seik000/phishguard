import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';

import 'providers/auth_provider.dart';
import 'providers/cases_provider.dart';
import 'providers/scan_provider.dart';
import 'screens/auth_screen.dart';
import 'screens/queue_screen.dart';
import 'theme/app_theme.dart';

/// Root widget: one provider per concern, and a gate that decides between the
/// sign-in screen and the queue.
class PhishGuardApp extends StatelessWidget {
  const PhishGuardApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: <SingleChildWidget>[
        ChangeNotifierProvider<AuthProvider>(create: (_) => AuthProvider()),
        ChangeNotifierProvider<CasesProvider>(create: (_) => CasesProvider()),
        ChangeNotifierProvider<ScanProvider>(create: (_) => ScanProvider()),
      ],
      child: MaterialApp(
        title: 'PhishGuard',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.dark(),
        home: const _Gate(),
      ),
    );
  }
}

class _Gate extends StatelessWidget {
  const _Gate();

  @override
  Widget build(BuildContext context) {
    final AuthProvider auth = context.watch<AuthProvider>();
    switch (auth.status) {
      case AuthStatus.unknown:
        return const _Splash();
      case AuthStatus.signedOut:
        return const AuthScreen();
      case AuthStatus.signedIn:
        final String? uid = auth.user?.uid;
        if (uid != null) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            context.read<CasesProvider>().watch(uid);
          });
        }
        return const QueueScreen();
    }
  }
}

class _Splash extends StatelessWidget {
  const _Splash();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(Icons.phishing_rounded, size: 40, color: AppTheme.accent),
            SizedBox(height: 16),
            SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(strokeWidth: 2.2),
            ),
          ],
        ),
      ),
    );
  }
}
