import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app_theme.dart';
import 'auth_header.dart';
import 'glass_card.dart';
import 'glass_text_field.dart';
import 'login_screen.dart';
import 'mountain_backdrop.dart';
import 'primary_button.dart';

class ResetPasswordScreen extends StatefulWidget {
  const ResetPasswordScreen({super.key});

  @override
  State<ResetPasswordScreen> createState() => _ResetPasswordScreenState();
}

class _ResetPasswordScreenState extends State<ResetPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _loading = false;

  @override
  void dispose() {
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    FocusScope.of(context).unfocus();
    setState(() => _loading = true);
    try {
      await Supabase.instance.client.auth
          .updateUser(UserAttributes(password: _password.text));
      if (!mounted) return;
      _toast('Password updated! Please log in with your new password.');
      Navigator.of(context).pushAndRemoveUntil(
        SmoothPageRoute<void>(builder: (_) => const LoginScreen()),
        (route) => false,
      );
    } on AuthException catch (e) {
      if (mounted) _toast(e.message);
    } catch (_) {
      if (mounted) _toast('Something went wrong. Please try again.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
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
                  child: const AuthHeader(
                    eyebrow: 'Password reset',
                    title: 'Set new password',
                    subtitle:
                        'Choose a strong password. You will be signed in automatically after updating.',
                  ),
                ),
                const SizedBox(height: 24),
                GlassCard(
                  padding: const EdgeInsets.all(20),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        GlassTextField(
                          label: 'New password',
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
                          label: 'Confirm new password',
                          icon: Icons.lock_reset_rounded,
                          hint: 'Re-enter your new password',
                          controller: _confirm,
                          obscure: true,
                          textInputAction: TextInputAction.done,
                          validator: (v) => Validate.confirm(v, _password.text),
                          onFieldSubmitted: (_) => _submit(),
                        ),
                        const SizedBox(height: 24),
                        PrimaryButton(
                          label: _loading ? 'Updating…' : 'Update password',
                          onPressed: _loading ? null : _submit,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
