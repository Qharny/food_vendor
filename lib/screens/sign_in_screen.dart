import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../services/vendor_api.dart';
import '../state/connection.dart';
import '../theme.dart';
import '../utils/error_message.dart';
import '../utils/phone.dart';

/// Phone and SMS code. There is no sign-up: Mo Tsɔmi adds the shop's number
/// from the admin dashboard, and the first sign-in links it.
class SignInScreen extends StatefulWidget {
  const SignInScreen({super.key});

  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends State<SignInScreen> {
  final _phone = TextEditingController();
  final _code = TextEditingController();
  String? _sentTo;
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _phone.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final phone = toGhanaPhone(_sentTo ?? _phone.text);
    if (phone == null) {
      setState(() => _error = 'Enter a Ghana mobile number, like 024 123 4567.');
      return;
    }
    final api = context.read<VendorApi>();
    await _run(() async {
      await api.sendCode(phone);
      _code.clear();
      _sentTo = phone;
    });
  }

  Future<void> _verify() async {
    final code = _code.text.trim();
    if (code.length != 6) {
      setState(() => _error = 'Enter the 6-digit code from the text message.');
      return;
    }
    final api = context.read<VendorApi>();
    // On success the session moves on and this screen goes away.
    await _run(() => api.verifyCode(_sentTo!, code));
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } catch (e) {
      _error = friendlyError(e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final online = context.watch<Connection>().online;
    final codeStep = _sentTo != null;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('Mo Tsɔmi Shop', style: text.titleMedium?.copyWith(color: AppColors.brandInk)),
                  const SizedBox(height: 4),
                  Text(codeStep ? 'Enter the code' : 'Sign in to your store', style: text.headlineMedium),
                  const SizedBox(height: 8),
                  Text(
                    codeStep
                        ? 'We texted a 6-digit code to ${formatGhanaPhone(_sentTo)}.'
                        : 'Use the phone number you gave Mo Tsɔmi for your shop.',
                    style: text.bodyLarge?.copyWith(color: AppColors.inkSoft),
                  ),
                  const SizedBox(height: 28),
                  if (!codeStep)
                    TextField(
                      key: const Key('phone-field'),
                      controller: _phone,
                      keyboardType: TextInputType.phone,
                      autofillHints: const [AutofillHints.telephoneNumber],
                      style: text.titleLarge,
                      decoration: const InputDecoration(labelText: 'Phone number', hintText: '024 123 4567'),
                      onSubmitted: (_) => _send(),
                    )
                  else
                    TextField(
                      key: const Key('code-field'),
                      controller: _code,
                      keyboardType: TextInputType.number,
                      autofillHints: const [AutofillHints.oneTimeCode],
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
                      style: text.headlineMedium?.copyWith(letterSpacing: 8),
                      decoration: const InputDecoration(labelText: 'Code'),
                      autofocus: true,
                      onSubmitted: (_) => _verify(),
                    ),
                  if (_error != null) ...[
                    const SizedBox(height: 12),
                    Text(_error!, style: text.bodyMedium?.copyWith(color: AppColors.brandInk)),
                  ],
                  if (!online) ...[
                    const SizedBox(height: 12),
                    Text('No internet connection.', style: text.bodyMedium?.copyWith(color: AppColors.caution)),
                  ],
                  const SizedBox(height: 24),
                  FilledButton(
                    onPressed: _busy || !online ? null : (codeStep ? _verify : _send),
                    child: _busy
                        ? const SizedBox(
                            width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
                        : Text(codeStep ? 'Sign in' : 'Text me a code'),
                  ),
                  if (codeStep) ...[
                    const SizedBox(height: 8),
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      children: [
                        TextButton(
                          onPressed: _busy ? null : () => setState(() => _sentTo = null),
                          child: const Text('Change number'),
                        ),
                        TextButton(onPressed: _busy || !online ? null : _send, child: const Text('Send again')),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
