import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/app_colors.dart';
import '../cubit/auth_cubit.dart';
import '../cubit/profile_cubit.dart';
import '../data/auth_repository.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<ProfileCubit>().load();
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Profil')),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: BlocBuilder<ProfileCubit, ProfileState>(
          builder: (context, state) => RefreshIndicator(
            onRefresh: context.read<ProfileCubit>().load,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 20, 16, 28),
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Row(
                      children: [
                        CircleAvatar(
                          radius: 28,
                          backgroundColor: AppColors.softSage,
                          foregroundColor: AppColors.green,
                          child: Text(
                            state.fullName.isEmpty
                                ? '?'
                                : state.fullName[0].toUpperCase(),
                            style: const TextStyle(
                              fontSize: 21,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                state.loading && state.fullName.isEmpty
                                    ? 'Memuat profil…'
                                    : state.fullName.isEmpty
                                    ? 'Profil MATCHDAY_ID'
                                    : state.fullName,
                                style: Theme.of(context).textTheme.titleMedium
                                    ?.copyWith(fontWeight: FontWeight.w700),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                context
                                        .read<AuthRepository>()
                                        .currentUser
                                        ?.email ??
                                    '',
                                style: const TextStyle(
                                  color: AppColors.secondaryText,
                                ),
                              ),
                              const SizedBox(height: 7),
                              _AccountTypeLabel(type: state.accountType),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (state.error != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Text(
                      state.error!,
                      style: const TextStyle(color: AppColors.error),
                    ),
                  ),
                const SizedBox(height: 12),
                Card(
                  child: Column(
                    children: [
                      ListTile(
                        leading: const Icon(Icons.manage_accounts_outlined),
                        title: const Text('Pengaturan akun'),
                        subtitle: const Text('Ubah nama dan nomor telepon'),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => context.push('/account-settings'),
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading: const Icon(Icons.lock_outline),
                        title: const Text('Keamanan akun'),
                        subtitle: const Text('Atur ulang kata sandi'),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => context.push('/forgot-password'),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                const Card(
                  child: Padding(
                    padding: EdgeInsets.all(16),
                    child: Text(
                      'Data pemain dan dokumen identitas hanya digunakan untuk verifikasi turnamen. Dokumen hanya dapat dilihat oleh pihak turnamen yang berwenang.',
                      style: TextStyle(color: AppColors.secondaryText),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                OutlinedButton.icon(
                  onPressed: _confirmSignOut,
                  icon: const Icon(Icons.logout),
                  label: const Text('Keluar dari akun'),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );

  Future<void> _confirmSignOut() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Keluar dari akun?'),
        content: const Text('Anda perlu login kembali untuk melanjutkan.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Keluar'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await context.read<AuthCubit>().signOut();
    if (mounted) context.go('/login');
  }
}

class _AccountTypeLabel extends StatelessWidget {
  const _AccountTypeLabel({required this.type});
  final String? type;

  @override
  Widget build(BuildContext context) {
    final label = switch (type) {
      'organizer' => 'Akun Panitia',
      'team_manager' => 'Akun Manager Tim',
      _ => 'Jenis akun belum ditetapkan',
    };
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.softSage,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        child: Text(
          label,
          style: const TextStyle(
            color: AppColors.green,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}

class AccountSettingsScreen extends StatefulWidget {
  const AccountSettingsScreen({super.key});

  @override
  State<AccountSettingsScreen> createState() => _AccountSettingsScreenState();
}

class _AccountSettingsScreenState extends State<AccountSettingsScreen> {
  final _name = TextEditingController();
  final _phone = TextEditingController();
  bool _profileLoaded = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<ProfileCubit>().load();
    });
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Pengaturan akun')),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: BlocConsumer<ProfileCubit, ProfileState>(
          listener: (context, state) {
            if (!state.loading && state.error == null && !state.saved) {
              _name.text = state.fullName;
              _phone.text = state.phone;
              _profileLoaded = true;
            }
            if (state.saved) context.pop(true);
            if (state.error != null && _profileLoaded) {
              ScaffoldMessenger.of(context)
                  .showSnackBar(SnackBar(content: Text(state.error!)));
            }
          },
          builder: (context, state) {
            if (!_profileLoaded && state.loading) {
              return const Center(child: CircularProgressIndicator());
            }
            if (!_profileLoaded && state.error != null) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(state.error!, textAlign: TextAlign.center),
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        onPressed: () => context.read<ProfileCubit>().load(),
                        icon: const Icon(Icons.refresh),
                        label: const Text('Coba lagi'),
                      ),
                    ],
                  ),
                ),
              );
            }
            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 20, 16, 28),
              children: [
                Text(
                  'Informasi pribadi',
                  style: Theme.of(context).textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _name,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(labelText: 'Nama lengkap'),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  initialValue:
                      context.read<AuthRepository>().currentUser?.email ?? '',
                  readOnly: true,
                  decoration: const InputDecoration(
                    labelText: 'Email pengguna',
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _phone,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(
                    labelText: 'Nomor telepon (opsional)',
                  ),
                ),
                const SizedBox(height: 22),
                FilledButton.icon(
                  onPressed: state.loading
                      ? null
                      : () => context.read<ProfileCubit>().save(
                          _name.text,
                          _phone.text,
                        ),
                  icon: state.loading
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.save_outlined),
                  label: Text(
                    state.loading ? 'Menyimpan…' : 'Simpan perubahan',
                  ),
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () => context.push('/forgot-password'),
                  icon: const Icon(Icons.lock_reset_outlined),
                  label: const Text('Atur ulang kata sandi'),
                ),
              ],
            );
          },
        ),
      ),
    ),
  );
}
