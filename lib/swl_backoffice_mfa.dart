import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Verifies an existing TOTP factor; never enrolls or bypasses server checks.
Future<bool> swlVerifyBackofficeMfa(BuildContext context, SupabaseClient client) async {
  final account = client.auth.currentUser?.id;
  if (account == null) return false;
  try {
    final level = client.auth.mfa.getAuthenticatorAssuranceLevel();
    if (level.currentLevel == AuthenticatorAssuranceLevels.aal2) return true;
    final factors = await client.auth.mfa.listFactors();
    final verified = factors.totp.where((f) => f.status == FactorStatus.verified).toList();
    if (verified.isEmpty || !context.mounted || client.auth.currentUser?.id != account) return false;
    final code = await showDialog<String>(context: context, builder: (_) => const _SwlMfaDialog());
    if (code == null || client.auth.currentUser?.id != account) return false;
    final challenge = await client.auth.mfa.challenge(factorId: verified.first.id);
    if (client.auth.currentUser?.id != account) return false;
    await client.auth.mfa.verify(factorId: verified.first.id, challengeId: challenge.id, code: code);
    return client.auth.currentUser?.id == account &&
      client.auth.mfa.getAuthenticatorAssuranceLevel().currentLevel == AuthenticatorAssuranceLevels.aal2;
  } catch (_) { return false; }
}

class _SwlMfaDialog extends StatefulWidget {
  const _SwlMfaDialog();
  @override
  State<_SwlMfaDialog> createState() => _SwlMfaDialogState();
}
class _SwlMfaDialogState extends State<_SwlMfaDialog> {
  final _code = TextEditingController();
  @override
  void dispose() { _code.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Verificación administrativa'),
    content: TextField(controller: _code, obscureText: true, maxLength: 6,
      keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Código del autenticador')),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
      FilledButton(onPressed: () {
        final code = _code.text.trim();
        if (RegExp(r'^\d{6}$').hasMatch(code)) Navigator.pop(context, code);
      }, child: const Text('Verificar')),
    ],
  );
}
