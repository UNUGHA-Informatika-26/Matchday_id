import 'package:flutter/material.dart';

import 'router/app_router.dart';
import '../core/offline/local_database.dart';
import 'theme/app_colors.dart';
import 'theme/app_theme.dart';

class MatchdayApp extends StatelessWidget {
  const MatchdayApp({super.key, this.offlineDatabase});
  final LocalDatabase? offlineDatabase;

  Widget _withOfflineStatus(Widget child) {
    final database = offlineDatabase;
    if (database == null) return child;
    return ValueListenableBuilder<OfflineDatabaseStatus>(
      valueListenable: database.status,
      builder: (context, status, _) {
        final show = status.isOffline || status.pendingChanges > 0;
        if (!show) return child;
        final message = status.isOffline
            ? status.pendingChanges > 0
                  ? 'Offline • ${status.pendingChanges} perubahan menunggu sinkronisasi'
                  : 'Offline • menampilkan data tersimpan di perangkat'
            : '${status.pendingChanges} perubahan menunggu sinkronisasi';
        return Column(
          children: [
            SafeArea(
              bottom: false,
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 7,
                ),
                color: AppColors.navy,
                child: Text(
                  message,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
            Expanded(child: child),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) => MaterialApp.router(
    title: 'MATCHDAY_ID',
    debugShowCheckedModeBanner: false,
    theme: buildAppTheme(),
    routerConfig: appRouter,
    builder: (context, child) => LayoutBuilder(
      builder: (context, constraints) {
        final app = _withOfflineStatus(child ?? const SizedBox.shrink());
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
