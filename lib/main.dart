import 'package:flutter/material.dart';

import 'screens/restaurant_hub.dart';
import 'theme/swivt_theme.dart';

void main() {
  runApp(const SwivtDesktopApp());
}

class SwivtDesktopApp extends StatelessWidget {
  const SwivtDesktopApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'SWIVT Restaurant Hub',
      debugShowCheckedModeBanner: false,
      theme: buildSwivtTheme(),
      home: const RestaurantHub(),
    );
  }
}
