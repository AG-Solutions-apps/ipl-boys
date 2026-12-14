import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../services/auth_service.dart';
import '../theme/app_theme.dart';
import 'home_screen.dart';
import 'login_screen.dart';

class PendingApprovalScreen extends StatelessWidget {
  const PendingApprovalScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final rejected =
        context.watch<AuthService>().currentUser?['league_request_status'] == 'rejected';
    return Scaffold(
      backgroundColor: AppTheme.background,
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.hourglass_top, size: 42, color: AppTheme.accentGold),
              const SizedBox(height: 18),
              Text(
                rejected ? 'League request rejected' : 'Account awaiting approval',
                style: const TextStyle(color: AppTheme.textPrimary, fontSize: 21, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              Text(
                rejected
                    ? 'Contact the App Admin about your league request.'
                    : 'An administrator must approve your account before you can enter a league.',
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppTheme.textSecondary),
              ),
              const SizedBox(height: 22),
              ElevatedButton(
                onPressed: () async {
                  final auth = context.read<AuthService>();
                  try {
                    await auth.refreshSession();
                    if (!context.mounted || !auth.isApproved) return;
                    Navigator.of(context).pushAndRemoveUntil(
                      MaterialPageRoute<void>(builder: (_) => const HomeScreen()),
                      (_) => false,
                    );
                  } catch (_) {
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Unable to check approval. Try again.')),
                    );
                  }
                },
                child: const Text('CHECK APPROVAL'),
              ),
              TextButton(
                onPressed: () async {
                  await context.read<AuthService>().logout();
                  if (!context.mounted) return;
                  Navigator.of(context).pushAndRemoveUntil(
                    MaterialPageRoute<void>(builder: (_) => const LoginScreen()),
                    (_) => false,
                  );
                },
                child: const Text('SIGN OUT'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
