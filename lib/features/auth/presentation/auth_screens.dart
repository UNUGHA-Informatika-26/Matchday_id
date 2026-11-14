import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../core/config/supabase_config.dart';
import '../../../app/theme/app_colors.dart';
import '../cubit/account_type_cubit.dart';
import '../domain/account_type.dart';
import '../cubit/auth_cubit.dart';
import '../data/auth_repository.dart';

class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key, this.loading = false});
  final bool loading;
  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 76,
              height: 76,
              decoration: BoxDecoration(
                color: AppColors.green,
                borderRadius: BorderRadius.circular(24),
              ),
              child: const Icon(
                Icons.sports_soccer,
                color: AppColors.gold,
                size: 42,
              ),
            ),
            const SizedBox(height: 18),
            const Text(
              'MATCHDAY_ID',
              style: TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.w900,
                letterSpacing: 1,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Kompetisi komunitas, lebih terorganisir.',
              style: TextStyle(color: AppColors.secondaryText),
            ),
            const SizedBox(height: 30),
            if (!SupabaseConfig.isConfigured) ...[
              const Text(
                'Supabase belum terhubung',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              Text(
                SupabaseConfig.configurationError,
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.secondaryText),
              ),
              const SizedBox(height: 18),
            ],
            if (loading)
              const CircularProgressIndicator()
            else
              FilledButton(
                onPressed: () => context.go('/login'),
                child: const Text('Mulai'),
              ),
          ],
        ),
      ),
    ),
  );
}

class AccountRoleStatusScreen extends StatefulWidget {
  const AccountRoleStatusScreen({
    super.key,
    this.loading = false,
    this.accountTypeError = false,
    this.onRetry,
    this.onRoleSaved,
  });
  final bool loading, accountTypeError;
  final Future<void> Function()? onRetry, onRoleSaved;

  @override
  State<AccountRoleStatusScreen> createState() =>
      _AccountRoleStatusScreenState();
}

class _AccountRoleStatusScreenState extends State<AccountRoleStatusScreen> {
  final AccountType _selected = AccountType.teamManager;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                widget.loading
                    ? Icons.verified_user_outlined
                    : widget.accountTypeError
                    ? Icons.cloud_off_outlined
                    : Icons.lock_outline,
                size: 48,
                color: AppColors.green,
              ),
              const SizedBox(height: 16),
              Text(
                widget.loading
                    ? 'Memeriksa jenis akun'
                    : widget.accountTypeError
                    ? 'Jenis akun belum dapat dimuat'
                    : 'Akun Manager Tim',
                style: Theme.of(context).textTheme.titleLarge,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                widget.loading
                    ? 'Akses hanya dibuka setelah akun berhasil diverifikasi.'
                    : widget.accountTypeError
                    ? 'Periksa koneksi lalu coba lagi. Jika masalah berlanjut, hubungi pemilik project.'
                    : 'Akun baru dan akun yang belum memiliki jenis akun menggunakan akses Manager Tim. Akses Panitia hanya tersedia pada akun panitia yang sudah ditetapkan.',
                textAlign: TextAlign.center,
              ),
              if (widget.loading) ...[
                const SizedBox(height: 22),
                const CircularProgressIndicator(),
              ] else if (widget.accountTypeError) ...[
                const SizedBox(height: 18),
                OutlinedButton.icon(
                  onPressed: widget.onRetry,
                  icon: const Icon(Icons.refresh),
                  label: const Text('Coba lagi'),
                ),
                _logoutButton(context),
              ] else ...[
                const Card(
                  child: ListTile(
                    leading: Icon(Icons.groups_outlined),
                    title: Text('Manager Tim'),
                    subtitle: Text('Kelola tim dan pendaftaran turnamen.'),
                  ),
                ),
                BlocConsumer<AccountTypeCubit, AccountTypeState>(
                  listener: (context, state) {
                    if (state.status == AccountTypeStatus.saved) {
                      widget.onRoleSaved?.call();
                    }
                  },
                  builder: (context, state) => Column(
                    children: [
                      if (state.message != null)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Text(
                            state.message!,
                            style: const TextStyle(color: AppColors.error),
                          ),
                        ),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton(
                          onPressed:
                              state.status == AccountTypeStatus.saving
                              ? null
                              : () => context
                                    .read<AccountTypeCubit>()
                                    .setInitial(_selected),
                          child: state.status == AccountTypeStatus.saving
                              ? const SizedBox.square(
                                  dimension: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Text('Lanjut sebagai Manager Tim'),
                        ),
                      ),
                    ],
                  ),
                ),
                _logoutButton(context),
              ],
            ],
          ),
        ),
      ),
    ),
  );

  Widget _logoutButton(BuildContext context) => TextButton.icon(
    onPressed: () async {
      await context.read<AuthCubit>().signOut();
      if (context.mounted) context.go('/login');
    },
    icon: const Icon(Icons.logout),
    label: const Text('Keluar'),
  );
}

class EmailVerificationScreen extends StatelessWidget {
  const EmailVerificationScreen({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.mark_email_read_outlined,
                size: 48,
                color: AppColors.green,
              ),
              const SizedBox(height: 16),
              Text(
                'Periksa email Anda',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 8),
              const Text(
                'Buka tautan verifikasi dari MATCHDAY_ID, lalu masuk kembali.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 20),
              FilledButton(
                onPressed: () => context.go('/login'),
                child: const Text('Kembali ke login'),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _obscure = true;
  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _AuthLayout(
    title: 'Selamat datang',
    subtitle: 'Masuk untuk mengelola sepak bola komunitas.',
    child: Form(
      key: _form,
      child: Column(
        children: [
          TextFormField(
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            decoration: const InputDecoration(
              labelText: 'Email',
              prefixIcon: Icon(Icons.mail_outline),
            ),
            validator: _emailValidator,
          ),
          const SizedBox(height: 14),
          TextFormField(
            controller: _password,
            obscureText: _obscure,
            decoration: InputDecoration(
              labelText: 'Password',
              prefixIcon: const Icon(Icons.lock_outline),
              suffixIcon: IconButton(
                onPressed: () => setState(() => _obscure = !_obscure),
                icon: Icon(
                  _obscure
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                ),
              ),
            ),
            validator: (v) =>
                (v == null || v.isEmpty) ? 'Password wajib diisi' : null,
          ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: () => context.push('/forgot-password'),
              child: const Text('Lupa password?'),
            ),
          ),
          BlocConsumer<AuthCubit, AuthState>(
            listener: (context, state) {
              if (state.status == AuthStatus.authenticated) {
                context.go('/home');
              }
              if (state.status == AuthStatus.error) {
                _message(context, state.message);
              }
            },
            builder: (context, state) => ElevatedButton(
              onPressed: state.status == AuthStatus.loading
                  ? null
                  : () {
                      if (_form.currentState!.validate()) {
                        context.read<AuthCubit>().signIn(
                          _email.text,
                          _password.text,
                        );
                      }
                    },
              child: state.status == AuthStatus.loading
                  ? const SizedBox(
                      height: 22,
                      width: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Text('Masuk'),
            ),
          ),
          const SizedBox(height: 14),
          TextButton(
            onPressed: () => context.push('/register'),
            child: const Text('Belum punya akun? Buat akun'),
          ),
        ],
      ),
    ),
  );
}

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});
  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  @override
  void dispose() {
    for (final c in [_name, _email, _phone, _password, _confirm]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _AuthLayout(
    title: 'Buat akun',
    subtitle: 'Daftar sebagai manager tim untuk mengelola tim dan pemain.',
    child: Form(
      key: _form,
      child: Column(
        children: [
          TextFormField(
            controller: _name,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(
              labelText: 'Nama lengkap',
              prefixIcon: Icon(Icons.person_outline),
            ),
            validator: (v) => (v == null || v.trim().length < 2)
                ? 'Masukkan nama lengkap'
                : null,
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            decoration: const InputDecoration(
              labelText: 'Email',
              prefixIcon: Icon(Icons.mail_outline),
            ),
            validator: _emailValidator,
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _phone,
            keyboardType: TextInputType.phone,
            decoration: const InputDecoration(
              labelText: 'Nomor HP (opsional)',
              prefixIcon: Icon(Icons.phone_outlined),
            ),
          ),
          const SizedBox(height: 16),
          const Card(
            child: ListTile(
              leading: Icon(Icons.groups_outlined),
              title: Text('Akun Manager Tim'),
              subtitle: Text('Daftar tim, kelola pemain, dan ikuti turnamen.'),
            ),
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _password,
            obscureText: true,
            decoration: const InputDecoration(
              labelText: 'Password',
              prefixIcon: Icon(Icons.lock_outline),
            ),
            validator: (v) => (v == null || v.length < 8)
                ? 'Gunakan minimal 8 karakter'
                : null,
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _confirm,
            obscureText: true,
            decoration: const InputDecoration(
              labelText: 'Konfirmasi password',
              prefixIcon: Icon(Icons.lock_outline),
            ),
            validator: (v) =>
                v != _password.text ? 'Konfirmasi password tidak sama' : null,
          ),
          const SizedBox(height: 18),
          BlocConsumer<AuthCubit, AuthState>(
            listener: (context, state) {
              if (state.status == AuthStatus.needsEmailVerification) {
                _message(context, state.message);
                context.go('/verify-email');
              }
              if (state.status == AuthStatus.registrationComplete) {
                _message(context, state.message);
                context.go('/login');
              }
              if (state.status == AuthStatus.authenticated) {
                context.go('/login');
              }
              if (state.status == AuthStatus.error) {
                _message(context, state.message);
              }
            },
            builder: (context, state) => ElevatedButton(
              onPressed: state.status == AuthStatus.loading
                  ? null
                  : () {
                      if (_form.currentState!.validate()) {
                        context.read<AuthCubit>().signUp(
                          _name.text,
                          _email.text,
                          _password.text,
                          _phone.text,
                          AccountType.teamManager.databaseValue,
                        );
                      }
                    },
              child: state.status == AuthStatus.loading
                  ? const CircularProgressIndicator(color: Colors.white)
                  : const Text('Daftar'),
            ),
          ),
          TextButton(
            onPressed: () => context.go('/login'),
            child: const Text('Sudah punya akun? Masuk'),
          ),
        ],
      ),
    ),
  );
}

class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key});
  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _AuthLayout(
    title: 'Reset password',
    subtitle: 'Kami akan mengirim tautan pemulihan ke email Anda.',
    child: Form(
      key: _form,
      child: Column(
        children: [
          TextFormField(
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            decoration: const InputDecoration(
              labelText: 'Email',
              prefixIcon: Icon(Icons.mail_outline),
            ),
            validator: _emailValidator,
          ),
          const SizedBox(height: 18),
          BlocConsumer<AuthCubit, AuthState>(
            listener: (context, state) {
              if (state.status == AuthStatus.actionComplete) {
                _message(context, state.message);
              }
              if (state.status == AuthStatus.error) {
                _message(context, state.message);
              }
            },
            builder: (context, state) => ElevatedButton(
              onPressed: state.status == AuthStatus.loading
                  ? null
                  : () {
                      if (_form.currentState!.validate()) {
                        context.read<AuthCubit>().resetPassword(_email.text);
                      }
                    },
              child: const Text('Kirim tautan'),
            ),
          ),
          TextButton(
            onPressed: () => context.pop(),
            child: const Text('Kembali'),
          ),
        ],
      ),
    ),
  );
}

class UpdatePasswordScreen extends StatefulWidget {
  const UpdatePasswordScreen({super.key});
  @override
  State<UpdatePasswordScreen> createState() => _UpdatePasswordScreenState();
}

class _UpdatePasswordScreenState extends State<UpdatePasswordScreen> {
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  @override
  void dispose() {
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _AuthLayout(
    title: 'Buat password baru',
    subtitle: 'Tautan pemulihan berhasil dibuka. Simpan password baru Anda.',
    child: Column(
      children: [
        TextField(
          controller: _password,
          obscureText: true,
          decoration: const InputDecoration(labelText: 'Password baru'),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _confirm,
          obscureText: true,
          decoration: const InputDecoration(labelText: 'Ulangi password baru'),
        ),
        const SizedBox(height: 18),
        BlocConsumer<AuthCubit, AuthState>(
          listener: (context, state) {
            if (state.status == AuthStatus.authenticated) {
              _message(context, 'Password berhasil diperbarui.');
              context.go('/home');
            } else if (state.status == AuthStatus.error) {
              _message(context, state.message);
            }
          },
          builder: (context, state) => ElevatedButton(
            onPressed: state.status == AuthStatus.loading
                ? null
                : () {
                    if (_password.text.length < 8) {
                      _message(context, 'Password minimal 8 karakter.');
                      return;
                    }
                    if (_password.text != _confirm.text) {
                      _message(context, 'Konfirmasi password tidak sama.');
                      return;
                    }
                    context.read<AuthCubit>().updatePassword(_password.text);
                  },
            child: const Text('Simpan password'),
          ),
        ),
      ],
    ),
  );
}

class HomePlaceholderScreen extends StatelessWidget {
  const HomePlaceholderScreen({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('MATCHDAY_ID'),
      actions: [
        IconButton(
          tooltip: 'Keluar',
          onPressed: () async {
            await context.read<AuthCubit>().signOut();
            if (context.mounted) context.go('/login');
          },
          icon: const Icon(Icons.logout),
        ),
      ],
    ),
    body: Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.sports_soccer, size: 54, color: AppColors.green),
            const SizedBox(height: 16),
            const Text(
              'Fondasi MATCHDAY_ID siap',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            const Text(
              'Dashboard dan modul kompetisi akan dibangun pada tahap berikutnya.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.secondaryText),
            ),
            if (!context.read<AuthRepository>().isConfigured)
              const Padding(
                padding: EdgeInsets.only(top: 16),
                child: Text(
                  'Mode pratinjau: Supabase belum dikonfigurasi.',
                  style: TextStyle(color: Colors.orange),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

class _AuthLayout extends StatelessWidget {
  const _AuthLayout({
    required this.title,
    required this.subtitle,
    required this.child,
  });
  final String title, subtitle;
  final Widget child;
  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: AppColors.primaryBlue,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.sports_soccer_rounded,
                        color: Colors.white,
                        size: 21,
                      ),
                    ),
                    const SizedBox(width: 10),
                    const Text(
                      'MATCHDAY',
                      style: TextStyle(
                        color: AppColors.primaryText,
                        fontWeight: FontWeight.w800,
                        letterSpacing: .5,
                      ),
                    ),
                    const SizedBox(width: 4),
                    const Text(
                      'ID',
                      style: TextStyle(
                        color: AppColors.primaryBlue,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 25),
                IconButton(
                  onPressed: () => context.pop(),
                  icon: const Icon(Icons.arrow_back),
                ),
                const SizedBox(height: 12),
                Text(title, style: Theme.of(context).textTheme.headlineLarge),
                const SizedBox(height: 8),
                Text(
                  subtitle,
                  style: const TextStyle(color: AppColors.secondaryText),
                ),
                const SizedBox(height: 23),
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: AppColors.background,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: child,
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

String? _emailValidator(String? value) =>
    value == null ||
        !RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(value.trim())
    ? 'Masukkan alamat email yang valid'
    : null;
void _message(BuildContext context, String? message) {
  if (message == null || message.isEmpty) return;
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
}
