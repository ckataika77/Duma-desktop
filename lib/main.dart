import 'package:flutter/material.dart';

import 'data/session.dart';
import 'screens/restaurant_hub.dart';
import 'screens/sign_in.dart';
import 'theme/swivt_theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(SwivtDesktopApp(session: Session()..restore()));
}

class SwivtDesktopApp extends StatefulWidget {
  const SwivtDesktopApp({super.key, required this.session});
  final Session session;

  @override
  State<SwivtDesktopApp> createState() => _SwivtDesktopAppState();
}

class _SwivtDesktopAppState extends State<SwivtDesktopApp> {
  final _navigator = GlobalKey<NavigatorState>();

  @override
  void initState() {
    super.initState();
    widget.session.addListener(_closeDialogsWhenSignedOut);
  }

  @override
  void dispose() {
    widget.session.removeListener(_closeDialogsWhenSignedOut);
    super.dispose();
  }

  /// The API can end a session while a dialog is open over the hub.
  void _closeDialogsWhenSignedOut() {
    if (!widget.session.signedIn) {
      _navigator.currentState?.popUntil((r) => r.isFirst);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SessionScope(
      session: widget.session,
      child: MaterialApp(
        title: 'DumaBuy Restaurant Hub',
        debugShowCheckedModeBanner: false,
        theme: buildSwivtTheme(),
        navigatorKey: _navigator,
        home: Builder(builder: (context) {
          final session = SessionScope.of(context);
          if (!session.ready) return const Scaffold();
          return session.signedIn
              ? const RestaurantHub()
              : const SignInScreen();
        }),
      ),
    );
  }
}
