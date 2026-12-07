import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'account_session.dart';
import 'admin_dashboard_screen.dart';
import 'app_session.dart';
import 'google_auth_service.dart';
import 'google_sign_in_button.dart';
import 'mock_data.dart';
import 'app_theme.dart';
import 'auth_header.dart';
import 'glass_card.dart';
import 'glass_text_field.dart';
import 'mountain_backdrop.dart';
import 'primary_button.dart';
import 'role_select_screen.dart';
import 'traveler_home_screen.dart';

/// One login form for everybody. The account's role is resolved by the
/// backend after authentication, so travelers, providers and admins all
/// sign in through this same screen.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, this.isAdmin = false});

  /// Only changes the copy, so an admin arriving from the separate link knows
  /// they are in the right place. The credentials check is identical.
  final bool isAdmin;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();

  bool _remember = true;
  bool _loading = false;
  bool _googleLoading = false;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    FocusScope.of(context).unfocus();
    setState(() => _loading = true);

    // This screen navigates itself; tell main.dart not to treat the
    // `signedIn` event as a deep link (which pushed a second home screen).
    AppSession.inAppSignIn = true;
    try {
      final response = await Supabase.instance.client.auth.signInWithPassword(
        email: _email.text.trim(),
        password: _password.text,
      );

      if (!mounted) return;

      final user = response.user;
      if (user == null) {
        AppSession.inAppSignIn = false;
        _toast('Login failed. Please try again.');
        return;
      }

      // Bind real Supabase user ID so provider listings use the correct owner.
      MockStore.currentProviderId = user.id;

      // Restore this user's itineraries now that their ID is known.
      await MockStore.loadSavedItineraries();

      // Determine role from the profiles table (falls back to metadata).
      final role = user.userMetadata?['role'] as String? ?? 'traveler';
      final name = user.userMetadata?['name'] as String?
          ?? _email.text.trim().split('@').first;

      final isAdmin = role == 'admin';

      if (_remember) {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setBool('session_logged_in', true);
        await prefs.setBool('session_is_admin', isAdmin);
        await prefs.setString('session_name', isAdmin ? 'Admin' : name);
      }

      if (isAdmin) {
        MockStore.isAdminSession = true;
        if (!mounted) return;
        Navigator.of(context).pushAndRemoveUntil(
          SmoothPageRoute<void>(builder: (_) => const AdminDashboardScreen()),
          (route) => false,
        );
      } else {
        if (!mounted) return;
        Navigator.of(context).pushAndRemoveUntil(
          SmoothPageRoute<void>(builder: (_) => TravelerHomeScreen(name: name)),
          (route) => false,
        );
      }
    } on AuthException catch (e) {
      AppSession.inAppSignIn = false;
      if (mounted) _toast(e.message);
    } catch (_) {
      AppSession.inAppSignIn = false;
      if (mounted) _toast('Something went wrong. Please try again.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _continueWithGoogle() async {
    if (_loading || _googleLoading) return;
    FocusScope.of(context).unfocus();
    setState(() => _googleLoading = true);
    AppSession.inAppSignIn = true;
    var redirecting = false;
    try {
      final outcome = await GoogleAuthService.signIn();
      if (!mounted) return;
      switch (outcome) {
        case GoogleSignInSuccess(:final user):
          final decision =
              await AccountSession.establish(user, remember: _remember);
          await MockStore.loadSavedItineraries();
          if (!mounted) return;
          Navigator.of(context).pushAndRemoveUntil(
            SmoothPageRoute<void>(
              builder: (_) => decision.isAdmin
                  ? const AdminDashboardScreen()
                  : TravelerHomeScreen(name: decision.name),
            ),
            (route) => false,
          );
        case GoogleSignInRedirecting():
          redirecting = true; // page is leaving; main.dart finishes on return
        case GoogleSignInCancelled():
          AppSession.inAppSignIn = false;
          _toast('Google sign-in cancelled.');
        case GoogleSignInFailure(:final message):
          AppSession.inAppSignIn = false;
          _toast(message);
      }
    } catch (_) {
      AppSession.inAppSignIn = false;
      if (mounted) _toast('Google sign-in failed. Please try again.');
    } finally {
      if (mounted && !redirecting) setState(() => _googleLoading = false);
    }
  }

  void _showForgotPassword() {
    final emailCtrl = TextEditingController(text: _email.text.trim());
    showDialog<void>(
      context: context,
      builder: (ctx) {
        bool sending = false;
        return StatefulBuilder(
          builder: (ctx, setLocal) => AlertDialog(
            backgroundColor: AppColors.midnight,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            title: const Row(
              children: [
                Icon(Icons.lock_reset_rounded, color: AppColors.summitGold),
                SizedBox(width: 10),
                Text('Reset password', style: TextStyle(color: AppColors.textOnDark, fontSize: 18)),
              ],
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Enter your email and we will send you a reset link.',
                  style: TextStyle(color: AppColors.textMuted, height: 1.5),
                ),
                const SizedBox(height: 14),
                GlassTextField(
                  label: 'Email',
                  icon: Icons.mail_outline_rounded,
                  hint: 'you@example.com',
                  controller: emailCtrl,
                  keyboardType: TextInputType.emailAddress,
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('Cancel', style: TextStyle(color: AppColors.textMuted)),
              ),
              TextButton(
                onPressed: sending
                    ? null
                    : () async {
                        final email = emailCtrl.text.trim();
                        if (email.isEmpty || !email.contains('@')) {
                          return;
                        }
                        setLocal(() => sending = true);
                        try {
                          await Supabase.instance.client.auth
                              .resetPasswordForEmail(
                            email,
                            redirectTo: 'travelplanner://reset-password',
                          );
                          if (ctx.mounted) Navigator.of(ctx).pop();
                          if (mounted) {
                            _toast('Reset link sent to $email — check your inbox.');
                          }
                        } on AuthException catch (e) {
                          if (mounted) _toast(e.message);
                        } catch (_) {
                          if (mounted) _toast('Could not send reset link. Try again.');
                        } finally {
                          if (ctx.mounted) setLocal(() => sending = false);
                        }
                      },
                child: Text(
                  sending ? 'Sending…' : 'Send link',
                  style: const TextStyle(
                    color: AppColors.summitGold,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  void _toast(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(backgroundColor: AppColors.midnight, content: Text(message)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return MountainBackdrop(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              24,
              16,
              24,
              24 + MediaQuery.of(context).viewInsets.bottom,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                GlassCard(
                  strong: true,
                  padding: const EdgeInsets.all(20),
                  child: AuthHeader(
                    eyebrow: widget.isAdmin ? 'Admin portal' : 'Welcome back',
                    title: widget.isAdmin ? 'Admin sign in' : 'Log in',
                    subtitle: widget.isAdmin
                        ? 'Use the credentials issued to you by the Travel '
                            'Planner team.'
                        : 'Your saved itineraries and listings are waiting.',
                  ),
                ),
                const SizedBox(height: 30),
                GlassCard(
                  padding: const EdgeInsets.all(20),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        GlassTextField(
                          label: 'Email',
                          icon: Icons.mail_outline_rounded,
                          hint: 'you@example.com',
                          controller: _email,
                          keyboardType: TextInputType.emailAddress,
                          textInputAction: TextInputAction.next,
                          autofillHints: const [AutofillHints.email],
                          validator: Validate.email,
                        ),
                        const SizedBox(height: 18),
                        GlassTextField(
                          label: 'Password',
                          icon: Icons.lock_outline_rounded,
                          hint: 'Enter your password',
                          controller: _password,
                          obscure: true,
                          textInputAction: TextInputAction.done,
                          autofillHints: const [AutofillHints.password],
                          validator: Validate.password,
                          onFieldSubmitted: (_) => _submit(),
                        ),
                        const SizedBox(height: 6),
                        Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            _RememberMe(
                              value: _remember,
                              onChanged: (v) => setState(() => _remember = v),
                            ),
                            TextButton(
                              onPressed: () => _showForgotPassword(),
                              style: TextButton.styleFrom(
                                foregroundColor: AppColors.summitGold,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                ),
                              ),
                              child: const Text(
                                'Forgot password?',
                                style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        PrimaryButton(
                          label: _loading
                              ? 'Signing in…'
                              : (widget.isAdmin ? 'Sign in' : 'Log in'),
                          onPressed:
                              (_loading || _googleLoading) ? null : _submit,
                        ),
                        const SizedBox(height: 16),
                        const AuthOrDivider(),
                        const SizedBox(height: 16),
                        GoogleSignInButton(
                          loading: _googleLoading,
                          onPressed: _loading ? null : _continueWithGoogle,
                        ),
                      ],
                    ),
                  ),
                ),
                if (!widget.isAdmin) ...[
                  const SizedBox(height: 22),
                  Center(
                    child: Wrap(
                      alignment: WrapAlignment.center,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        const Text(
                          "Don't have an account? ",
                          style: TextStyle(
                            color: AppColors.textMuted,
                            fontSize: 14,
                          ),
                        ),
                        GestureDetector(
                          onTap: () => Navigator.of(context).pushReplacement(
                            SmoothPageRoute<void>(
                              builder: (_) => const RoleSelectScreen(),
                            ),
                          ),
                          child: const Text(
                            'Sign up',
                            style: TextStyle(
                              color: AppColors.summitGold,
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 10),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RememberMe extends StatelessWidget {
  const _RememberMe({required this.value, required this.onChanged});

  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => onChanged(!value),
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
        child: Row(
          children: [
            SizedBox(
              height: 22,
              width: 22,
              child: Checkbox(
                value: value,
                onChanged: (v) => onChanged(v ?? false),
                activeColor: AppColors.summitGold,
                checkColor: AppColors.deepNight,
                side: const BorderSide(
                  color: AppColors.glassBorderBright,
                  width: 1.4,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(5),
                ),
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                visualDensity: VisualDensity.compact,
              ),
            ),
            const SizedBox(width: 9),
            const Text(
              'Keep me signed in',
              style: TextStyle(color: AppColors.textMuted, fontSize: 13.5),
            ),
          ],
        ),
      ),
    );
  }
}
