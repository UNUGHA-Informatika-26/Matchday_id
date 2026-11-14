import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matchday_id/features/auth/cubit/profile_cubit.dart';
import 'package:matchday_id/features/auth/data/auth_repository.dart';
import 'package:matchday_id/features/auth/presentation/profile_screens.dart';

void main() {
  testWidgets('profile shows account settings entry instead of edit fields', (
    tester,
  ) async {
    final repository = AuthRepository(null);
    await tester.pumpWidget(
      RepositoryProvider<AuthRepository>.value(
        value: repository,
        child: BlocProvider(
          create: (_) => ProfileCubit(repository),
          child: const MaterialApp(home: ProfileScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Pengaturan akun'), findsOneWidget);
    expect(find.text('Keamanan akun'), findsOneWidget);
    expect(find.text('Simpan profil'), findsNothing);
    expect(find.text('Nama lengkap'), findsNothing);
    expect(find.text('Nomor HP (opsional)'), findsNothing);
  });
}
