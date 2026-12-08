import 'package:flutter/material.dart';

import 'app_theme.dart';
import 'glass_card.dart';
import 'glass_text_field.dart';
import 'primary_button.dart';
import 'supabase_service.dart';

/// What a traveler sends to support.
class SupportQuery {
  const SupportQuery({
    required this.name,
    required this.email,
    required this.message,
    this.userId,
  });

  final String name;
  final String email;
  final String message;
  final String? userId;

  Map<String, dynamic> toJson() => {
        'name': name.trim(),
        'email': email.trim(),
        'message': message.trim(),
        if (userId != null) 'userId': userId,
      };
}

/// Form rules for the support form (pure, so they are easy to test).
class SupportValidate {
  SupportValidate._();

  static const int maxMessageLength = 5000;

  static String? name(String? v) => Validate.notEmpty(v, field: 'Name');

  static String? email(String? v) => Validate.email(v);

  static String? message(String? v) {
    if (v == null || v.trim().isEmpty) return 'Please describe your query';
    if (v.trim().length > maxMessageLength) {
      return 'Keep it under $maxMessageLength characters';
    }
    return null;
  }
}

/// Sends support queries. Goes through [SupabaseDB.submitSupportQuery], so
/// tests swap in [SupabaseDB.invokeOverride].
class SupportService {
  SupportService._();

  static String? get signedInEmail => SupabaseDB.userEmail;

  static Future<void> submit(SupportQuery query) async {
    String? uid;
    try {
      uid = SupabaseDB.userId;
    } catch (_) {
      uid = null; // Supabase not initialised (tests).
    }
    final q = SupportQuery(
      name: query.name,
      email: query.email,
      message: query.message,
      userId: query.userId ?? uid,
    );
    await SupabaseDB.submitSupportQuery(q.toJson());
  }
}

enum _SendState { idle, sending, sent, failed }

/// 4th bottom-nav tab: send a question to the admin team.
class CustomerSupportTab extends StatefulWidget {
  const CustomerSupportTab({
    super.key,
    this.initialName = '',
    this.initialEmail = '',
  });

  final String initialName;
  final String initialEmail;

  @override
  State<CustomerSupportTab> createState() => _CustomerSupportTabState();
}

class _CustomerSupportTabState extends State<CustomerSupportTab> {
  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.initialName);
  late final _email = TextEditingController(text: widget.initialEmail);
  final _message = TextEditingController();

  _SendState _state = _SendState.idle;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _message.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _state = _SendState.sending;
      _error = null;
    });
    try {
      await SupportService.submit(SupportQuery(
        name: _name.text,
        email: _email.text,
        message: _message.text,
      ));
      if (!mounted) return;
      setState(() => _state = _SendState.sent);
      _message.clear();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _state = _SendState.failed;
        _error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final sending = _state == _SendState.sending;
    return SafeArea(
      bottom: false,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 24),
            children: [
              const Row(
                children: [
                  Icon(Icons.support_agent_rounded,
                      color: AppColors.summitGold, size: 30),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text('Customer Support',
                        style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                            color: AppColors.textOnDark)),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              const Text(
                'Questions about a trip, a booking or a listing? Send us a '
                'message and our team will reply by email.',
                style: AppTheme.body,
              ),
              const SizedBox(height: 18),
              if (_state == _SendState.sent) ...[
                _Banner(
                  key: const ValueKey('support_success'),
                  icon: Icons.check_circle_rounded,
                  color: const Color(0xFF7BD389),
                  text: 'Thanks! Your query was sent. '
                      'We will reply to ${_email.text.trim()}.',
                ),
                const SizedBox(height: 14),
              ],
              if (_state == _SendState.failed) ...[
                _Banner(
                  key: const ValueKey('support_error'),
                  icon: Icons.error_outline_rounded,
                  color: AppColors.danger,
                  text: 'Could not send your query. ${_error ?? ''}\n'
                      'Check your connection and try again.',
                ),
                const SizedBox(height: 14),
              ],
              GlassCard(
                strong: true,
                padding: const EdgeInsets.all(18),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      GlassTextField(
                        key: const ValueKey('support_name'),
                        label: 'Name',
                        icon: Icons.person_outline_rounded,
                        controller: _name,
                        enabled: !sending,
                        textInputAction: TextInputAction.next,
                        validator: SupportValidate.name,
                        autofillHints: const [AutofillHints.name],
                      ),
                      const SizedBox(height: 14),
                      GlassTextField(
                        key: const ValueKey('support_email'),
                        label: 'Email',
                        icon: Icons.alternate_email_rounded,
                        controller: _email,
                        enabled: !sending,
                        keyboardType: TextInputType.emailAddress,
                        textInputAction: TextInputAction.next,
                        validator: SupportValidate.email,
                        autofillHints: const [AutofillHints.email],
                      ),
                      const SizedBox(height: 14),
                      GlassTextField(
                        key: const ValueKey('support_message'),
                        label: 'Your query',
                        icon: Icons.chat_bubble_outline_rounded,
                        controller: _message,
                        enabled: !sending,
                        hint: 'Tell us what you need help with…',
                        keyboardType: TextInputType.multiline,
                        minLines: 5,
                        maxLines: 10,
                        validator: SupportValidate.message,
                      ),
                      const SizedBox(height: 20),
                      PrimaryButton(
                        key: const ValueKey('support_submit'),
                        label: _state == _SendState.failed
                            ? 'Try again'
                            : 'Send query',
                        icon: Icons.send_rounded,
                        loading: sending,
                        onPressed: _submit,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner({
    super.key,
    required this.icon,
    required this.color,
    required this.text,
  });

  final IconData icon;
  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withAlpha(30),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withAlpha(150)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(text,
                style: TextStyle(color: color, fontSize: 13, height: 1.4)),
          ),
        ],
      ),
    );
  }
}
