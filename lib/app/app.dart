import 'package:flutter/material.dart';

import 'router/app_router.dart';
import 'theme/app_colors.dart';
import 'theme/app_theme.dart';

class MatchdayApp extends StatelessWidget {
  const MatchdayApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp.router(
    title: 'MATCHDAY_ID',
    debugShowCheckedModeBanner: false,
    theme: buildAppTheme(),
    routerConfig: appRouter,
    builder: (context, child) => LayoutBuilder(
      builder: (context, constraints) {
        final app = child ?? const SizedBox.shrink();
        // Keep desktop/browser previews in a phone-sized portrait viewport.
        // On phones, use the full device width with no extra outer frame.
        if (constraints.maxWidth <= 600 || !constraints.hasBoundedHeight) {
          return app;
        }
        return ColoredBox(
          color: AppColors.secondaryBackground,
          child: Center(
            child: SizedBox(
              width: 480,
              height: constraints.maxHeight,
              child: Material(color: AppColors.background, child: app),
            ),
          ),
        );
      },
    ),
  );
}
