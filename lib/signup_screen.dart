import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'account_resolver.dart';
import 'account_session.dart';
import 'admin_dashboard_screen.dart';
import 'app_session.dart';
import 'google_auth_service.dart';
import 'google_sign_in_button.dart';
import 'mock_data.dart';
import 'user_role.dart';
import 'app_theme.dart';
import 'auth_header.dart';
import 'glass_card.dart';
import 'glass_text_field.dart';
import 'mountain_backdrop.dart';
import 'primary_button.dart';
import 'login_screen.dart';
import 'provider_listing_screen.dart';
import 'traveler_home_screen.dart';

/// Step 2 of sign-up. The form grows by two fields when the chosen role is
/// Service Provider; everything else is shared.
class SignupScreen extends StatefulWidget {
  const SignupScreen({super.key, required this.role});

  final UserRole role;

  @override
  State<SignupScreen> createState() => _SignupScreenState();
}

class _SignupScreenState extends State<SignupScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  final _businessName = TextEditingController();
  String _serviceType = '';

  bool _acceptedTerms = false;
  bool _loading = false;
  bool _googleLoading = false;

  bool get _isProvider => widget.role == UserRole.serviceProvider;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _phone.dispose();
    _password.dispose();
    _confirm.dispose();
    _businessName.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final formValid = _formKey.currentState?.validate() ?? false;
    if (!formValid) return;
    if (!_acceptedTerms) {
      _toast('Please accept the terms to continue');
      return;
    }

    if (_isProvider) {
      if (_businessName.text.trim().isEmpty) {
        _toast('Please enter your business name');
        return;
      }
      if (_serviceType.isEmpty) {
        _toast('Please select your service type');
        return;
      }
    }

    FocusScope.of(context).unfocus();
    setState(() => _loading = true);

    // If sign-up returns a session this screen navigates itself, so main.dart
    // must not also react to the `signedIn` event.
    AppSession.inAppSignIn = true;
    try {
      final response = await Supabase.instance.client.auth.signUp(
        email: _email.text.trim(),
        password: _password.text,
        emailRedirectTo: 'travelplanner://login-callback',
        data: {
          'name': _name.text.trim(),
          'role': _isProvider ? 'provider' : 'traveler',
          'phone': _phone.text.trim(),
          if (_isProvider) 'business_name': _businessName.text.trim(),
          if (_isProvider) 'service_type': _serviceType,
        },
      );

      // No session: the user must confirm by email, and that deep link is
      // exactly what main.dart's signedIn handler is for.
      if (response.session == null) AppSession.inAppSignIn = false;

      if (!mounted) return;

      // Supabase uses two mechanisms to signal a duplicate email:
      // 1. AuthException with a message containing 'already registered'
      //    (when email enumeration protection is OFF)
      // 2. A user object with an empty identities list
      //    (when email enumeration protection is ON — the default)
      if (response.user?.identities?.isEmpty == true) {
        _showDuplicateEmailDialog();
        return;
      }

      // Supabase sends a confirmation email automatically.
      // If email confirmations are ON, the session is null until confirmed.
      if (response.session == null) {
        _showEmailSentDialog();
        return;
      }

      // Bind real Supabase user ID so provider listings use the correct owner.
      final uid = Supabase.instance.client.auth.currentUser?.id;
      if (uid != null) MockStore.currentProviderId = uid;

      // Email confirmations are OFF in project settings — navigate straight in.
      _navigateAfterSignUp();
    } on AuthException catch (e) {
      AppSession.inAppSignIn = false;
      if (!mounted) return;
      // Some Supabase configurations throw rather than returning empty identities.
      final msg = e.message.toLowerCase();
      if (msg.contains('already registered') ||
          msg.contains('user already registered') ||
          msg.contains('email address is already')) {
        _showDuplicateEmailDialog();
      } else {
        _toast(e.message);
      }
    } catch (_) {
      AppSession.inAppSignIn = false;
      if (mounted) _toast('Something went wrong. Please try again.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// Google sign-up. The role picked on step 1 applies only if this creates
  /// a new account; an existing account (same email) keeps its own role.
  Future<void> _continueWithGoogle() async {
    if (_loading || _googleLoading) return;
    if (!_acceptedTerms) {
      _toast('Please accept the terms to continue');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() => _googleLoading = true);
    AppSession.inAppSignIn = true;
    var redirecting = false;
    final role = _isProvider ? AccountRoles.provider : AccountRoles.traveler;
    try {
      final outcome = await GoogleAuthService.signIn(requestedRole: role);
      if (!mounted) return;
      switch (outcome) {
        case GoogleSignInSuccess(:final user):
          final decision =
              await AccountSession.establish(user, requestedRole: role);
          await MockStore.loadSavedItineraries();
          if (!mounted) return;
          if (decision.role != role) {
            _toast('You already have an account with this Google email — '
                'signed you in to it.');
          }
          final navigator = Navigator.of(context);
          if (decision.isAdmin) {
            navigator.pushAndRemoveUntil(
              SmoothPageRoute<void>(
                  builder: (_) => const AdminDashboardScreen()),
              (route) => false,
            );
          } else if (decision.isProvider && _isProvider) {
            navigator.pushReplacement(
              SmoothPageRoute<void>(
                  builder: (_) => const ProviderDashboardScreen()),
            );
          } else {
            navigator.pushAndRemoveUntil(
              SmoothPageRoute<void>(
                builder: (_) => TravelerHomeScreen(name: decision.name),
              ),
              (route) => false,
            );
          }
        case GoogleSignInRedirecting():
          redirecting = true; // page is leaving; main.dart finishes on return
        case GoogleSignInCancelled():
          AppSession.inAppSignIn = false;
          _toast('Google sign-up cancelled.');
        case GoogleSignInFailure(:final message):
          AppSession.inAppSignIn = false;
          _toast(message);
      }
    } catch (_) {
      AppSession.inAppSignIn = false;
      if (mounted) _toast('Google sign-up failed. Please try again.');
    } finally {
      if (mounted && !redirecting) setState(() => _googleLoading = false);
    }
  }

  void _navigateAfterSignUp() {
    if (_isProvider) {
      Navigator.of(context).pushReplacement(
        SmoothPageRoute<void>(
          builder: (_) => ProviderDashboardScreen(phone: _phone.text.trim()),
        ),
      );
    } else {
      Navigator.of(context).pushAndRemoveUntil(
        SmoothPageRoute<void>(
          builder: (_) => TravelerHomeScreen(name: _name.text.trim()),
        ),
        (route) => false,
      );
    }
  }

  void _showEmailSentDialog() {
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => AlertDialog(
        backgroundColor: AppColors.midnight,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Row(
          children: [
            Icon(Icons.mark_email_unread_outlined, color: AppColors.summitGold),
            SizedBox(width: 10),
            Text('Check your email',
                style: TextStyle(color: AppColors.textOnDark, fontSize: 18)),
          ],
        ),
        content: Text(
          'We sent a confirmation link to\n${_email.text.trim()}\n\n'
          'Open it to activate your account, then come back and log in.',
          style: const TextStyle(color: AppColors.textMuted, height: 1.5),
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.of(context).pop(); // close dialog
              Navigator.of(context).pushAndRemoveUntil(
                SmoothPageRoute<void>(builder: (_) => const LoginScreen()),
                (route) => false,
              );
            },
            child: const Text('Go to log in',
                style: TextStyle(color: AppColors.summitGold)),
          ),
        ],
      ),
    );
  }

  void _showDuplicateEmailDialog() {
    showDialog<void>(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: AppColors.midnight,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Row(
          children: [
            Icon(Icons.person_outline_rounded, color: AppColors.summitGold),
            SizedBox(width: 10),
            Text('Account already exists',
                style: TextStyle(color: AppColors.textOnDark, fontSize: 18)),
          ],
        ),
        content: Text(
          'An account with ${_email.text.trim()} already exists.\n\n'
          'Log in with your existing password. If you want to add '
          '${_isProvider ? 'provider' : 'traveler'} access to your existing '
          'account, you can do that from Account → Settings after signing in.',
          style: const TextStyle(color: AppColors.textMuted, height: 1.5),
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.of(context).pop();
              Navigator.of(context).pushAndRemoveUntil(
                SmoothPageRoute<void>(builder: (_) => const LoginScreen()),
                (route) => false,
              );
            },
            child: const Text('Go to log in',
                style: TextStyle(color: AppColors.summitGold)),
          ),
        ],
      ),
    );
  }

  void _toast(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: AppColors.midnight,
        content: Text(message),
      ),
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
                    eyebrow: 'Step 2 of 2',
                    title: 'Your details',
                    subtitle: _isProvider
                        ? 'Create your provider account first. You can add '
                            'guesthouses, jeeps or coach services from your '
                            'dashboard.'
                        : 'Just the basics — you can start planning right '
                            'after this.',
                  ),
                ),
                const SizedBox(height: 20),
                _RoleChip(role: widget.role),
                const SizedBox(height: 20),
                GlassCard(
                  padding: const EdgeInsets.all(20),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        GlassTextField(
                          label: 'Full name',
                          icon: Icons.person_outline_rounded,
                          hint: 'e.g. Mustafa Khan',
                          controller: _name,
                          textInputAction: TextInputAction.next,
                          autofillHints: const [AutofillHints.name],
                          validator: (v) =>
                              Validate.notEmpty(v, field: 'Full name'),
                        ),
                        const SizedBox(height: 18),
                        if (_isProvider) ...[
                          GlassTextField(
                            label: 'Business name',
                            icon: Icons.storefront_outlined,
                            hint: 'e.g. Hunza View Guesthouse',
                            controller: _businessName,
                            textInputAction: TextInputAction.next,
                            validator: (v) => _isProvider
                                ? Validate.notEmpty(v, field: 'Business name')
                                : null,
                          ),
                          const SizedBox(height: 18),
                          _ServiceTypePicker(
                            value: _serviceType,
                            onChanged: (v) => setState(() => _serviceType = v),
                          ),
                          const SizedBox(height: 18),
                        ],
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
                          label: 'Phone number',
                          icon: Icons.phone_outlined,
                          hint: '03xx xxx xxxx',
                          controller: _phone,
                          keyboardType: TextInputType.phone,
                          textInputAction: TextInputAction.next,
                          autofillHints: const [
                            AutofillHints.telephoneNumber,
                          ],
                          validator: Validate.phone,
                        ),
                        const SizedBox(height: 18),
                        GlassTextField(
                          label: 'Password',
                          icon: Icons.lock_outline_rounded,
                          hint: 'At least 8 characters',
                          controller: _password,
                          obscure: true,
                          textInputAction: TextInputAction.next,
                          autofillHints: const [AutofillHints.newPassword],
                          validator: Validate.password,
                        ),
                        const SizedBox(height: 18),
                        GlassTextField(
                          label: 'Confirm password',
                          icon: Icons.lock_reset_rounded,
                          hint: 'Re-enter your password',
                          controller: _confirm,
                          obscure: true,
                          textInputAction: TextInputAction.done,
                          validator: (v) => Validate.confirm(v, _password.text),
                          onFieldSubmitted: (_) => _submit(),
                        ),
                        const SizedBox(height: 16),
                        _TermsCheck(
                          value: _acceptedTerms,
                          onChanged: (v) => setState(() => _acceptedTerms = v),
                        ),
                        const SizedBox(height: 18),
                        PrimaryButton(
                          label: _loading ? 'Creating account…' : 'Create account',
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
                const SizedBox(height: 18),
                Center(
                  child: Wrap(
                    alignment: WrapAlignment.center,
                    children: [
                      const Text(
                        'Already registered? ',
                        style: TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 14,
                        ),
                      ),
                      GestureDetector(
                        onTap: () {
                          final navigator = Navigator.of(context);
                          navigator.popUntil((route) => route.isFirst);
                          navigator.push(
                            SmoothPageRoute<void>(
                              builder: (_) => const LoginScreen(),
                            ),
                          );
                        },
                        child: const Text(
                          'Log in',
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
                const SizedBox(height: 10),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Reminder of the role chosen on the previous screen, with a way back.
class _RoleChip extends StatelessWidget {
  const _RoleChip({required this.role});

  final UserRole role;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: BoxDecoration(
        color: AppColors.glassFill,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.glassBorder),
      ),
      child: Row(
        children: [
          Icon(role.icon, size: 19, color: AppColors.summitGold),
          const SizedBox(width: 11),
          Expanded(
            child: Text(
              'Signing up as ${role.label}',
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: AppColors.textOnDark,
              ),
            ),
          ),
          GestureDetector(
            onTap: () => Navigator.of(context).maybePop(),
            child: const Text(
              'Change',
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: AppColors.summitGold,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ServiceTypePicker extends StatelessWidget {
  const _ServiceTypePicker({required this.value, required this.onChanged});
  final String value;
  final ValueChanged<String> onChanged;

  static const _options = ['Guesthouse / Hotel', 'Transport', 'Restaurant'];

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('SERVICE TYPE', style: AppTheme.label),
        const SizedBox(height: 7),
        InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => showModalBottomSheet<void>(
            context: context,
            backgroundColor: Colors.transparent,
            builder: (ctx) => Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
              child: Container(
                decoration: BoxDecoration(
                  color: AppColors.midnight,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: AppColors.glassBorder),
                ),
                padding: const EdgeInsets.all(16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('What service do you provide?', style: AppTheme.title),
                    const SizedBox(height: 8),
                    for (final opt in _options)
                      ListTile(
                        title: Text(opt, style: const TextStyle(color: AppColors.textOnDark)),
                        trailing: value == opt
                            ? const Icon(Icons.check_rounded, color: AppColors.summitGold)
                            : null,
                        onTap: () {
                          onChanged(opt);
                          Navigator.pop(ctx);
                        },
                      ),
                  ],
                ),
              ),
            ),
          ),
          child: InputDecorator(
            decoration: InputDecoration(
              filled: true,
              fillColor: AppColors.glassFill,
              prefixIcon: const Icon(Icons.business_center_outlined, color: AppColors.textFaint),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: const BorderSide(color: AppColors.glassBorder),
              ),
            ),
            child: Text(
              value.isEmpty ? 'Choose a service type' : value,
              style: TextStyle(
                color: value.isEmpty ? AppColors.textFaint : AppColors.textOnDark,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _TermsCheck extends StatelessWidget {
  const _TermsCheck({required this.value, required this.onChanged});

  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => onChanged(!value),
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              height: 24,
              width: 24,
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
            const SizedBox(width: 11),
            const Expanded(
              child: Text(
                'I agree to the Terms of Use and the Privacy Policy.',
                style: TextStyle(
                  color: AppColors.textMuted,
                  fontSize: 13.5,
                  height: 1.4,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
