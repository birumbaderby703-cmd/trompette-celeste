import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/app_session.dart';
import '../../core/theme/app_theme.dart';
import '../../core/ui.dart';
import '../legal/privacy_screen.dart';
import '../../widgets/animated_background.dart';

class AuthHeader extends StatelessWidget {
  const AuthHeader({super.key});
  @override
  Widget build(BuildContext context) => Column(children: [
        Image.asset('assets/images/logo.png',
            width: 96, height: 96, errorBuilder: (_, __, ___) => const Icon(Icons.music_note_rounded, size: 80, color: AppColors.navy)),
        const SizedBox(height: 12),
        const Text('TROMPETTE CÉLESTE APP', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
        const SizedBox(height: 4),
        const Text('Une voix, une foi, une mission.', style: TextStyle(fontStyle: FontStyle.italic)),
        const SizedBox(height: 24),
      ]);
}

Widget _authPage(List<Widget> children) => Scaffold(
      body: AnimatedBackground( child: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 420), child: Column(children: children)),
          ),
        ),
      ),
    ));

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginState();
}

class _LoginState extends State<LoginScreen> {
  final _email = TextEditingController();
  final _pass = TextEditingController();
  bool _busy = false;

  Future<void> _login() async {
    setState(() => _busy = true);
    try {
      await sb.auth.signInWithPassword(email: _email.text.trim(), password: _pass.text);
    } on AuthException catch (e) {
      if (!mounted) return;
      final m = e.message.toLowerCase();
      snack(
          context,
          m.contains('confirm')
              ? 'Adresse e-mail non vérifiée. Ouvrez le lien reçu par e-mail.'
              : m.contains('invalid')
                  ? 'E-mail ou mot de passe incorrect.'
                  : e.message,
          error: true);
    } catch (e) {
      if (mounted) snack(context, errText(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _forgot() async {
    final c = TextEditingController(text: _email.text);
    final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
              title: const Text('Mot de passe oublié'),
              content: field(c, 'Adresse e-mail', type: TextInputType.emailAddress),
              actions: [
                TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
                FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Envoyer')),
              ],
            ));
    if (ok != true) return;
    try {
      await sb.auth.resetPasswordForEmail(c.text.trim());
      if (mounted) snack(context, 'Si ce compte existe, un e-mail de réinitialisation a été envoyé.');
    } catch (e) {
      if (mounted) snack(context, errText(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) => _authPage([
        const AuthHeader(),
        field(_email, 'Adresse e-mail', type: TextInputType.emailAddress),
        field(_pass, 'Mot de passe', obscure: true),
        SizedBox(
            width: double.infinity,
            child: FilledButton(
                onPressed: _busy ? null : _login,
                child: _busy ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)) : const Text('Se connecter'))),
        TextButton(onPressed: _forgot, child: const Text('Mot de passe oublié ?')),
        TextButton(onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const RegisterScreen())), child: const Text('Créer un compte choriste')),
      ]);
}

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});
  @override
  State<RegisterScreen> createState() => _RegisterState();
}

class _RegisterState extends State<RegisterScreen> {
  final _first = TextEditingController(), _last = TextEditingController(), _phone = TextEditingController();
  final _email = TextEditingController(), _pass = TextEditingController(), _pass2 = TextEditingController(), _code = TextEditingController();
  bool _consent = false, _busy = false;

  Future<void> _register() async {
    if (_first.text.trim().isEmpty || _last.text.trim().isEmpty) return snack(context, 'Nom et prénom obligatoires.', error: true);
    if (_pass.text.length < 8) return snack(context, 'Le mot de passe doit contenir au moins 8 caractères.', error: true);
    if (_pass.text != _pass2.text) return snack(context, 'Les mots de passe ne correspondent pas.', error: true);
    if (!_consent) return snack(context, 'Le consentement au traitement des données est obligatoire.', error: true);
    setState(() => _busy = true);
    try {
      await sb.auth.signUp(email: _email.text.trim(), password: _pass.text, data: {
        'first_name': _first.text.trim(),
        'last_name': _last.text.trim(),
        'phone': _phone.text.trim(),
        'consent_data': true,
        'invite_code': _code.text.trim(),
      });
      if (!mounted) return;
      await showDialog(
          context: context,
          builder: (ctx) => AlertDialog(
                title: const Text('Vérifiez votre e-mail'),
                content: const Text('Un lien de confirmation vous a été envoyé. Cliquez dessus puis connectez-vous.'),
                actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK'))],
              ));
      if (mounted) Navigator.pop(context);
    } catch (e) {
      final m = errText(e).toLowerCase();
      if (mounted) snack(context, m.contains('database error') || m.contains('code') ? 'Code d\'inscription invalide. Demandez-le à la direction de la chorale.' : errText(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Inscription')),
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Column(children: [
                  field(_code, 'Code d\'inscription de la chorale'),
                  field(_first, 'Prénom'),
                  field(_last, 'Nom'),
                  field(_phone, 'Téléphone (facultatif)', type: TextInputType.phone),
                  field(_email, 'Adresse e-mail', type: TextInputType.emailAddress),
                  field(_pass, 'Mot de passe (8 caractères min.)', obscure: true),
                  field(_pass2, 'Confirmer le mot de passe', obscure: true),
                  CheckboxListTile(
                    value: _consent,
                    onChanged: (v) => setState(() => _consent = v ?? false),
                    controlAffinity: ListTileControlAffinity.leading,
                    title: const Text('J\'accepte le traitement de mes données personnelles par la chorale.'),
                    subtitle: GestureDetector(
                        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const PrivacyScreen())),
                        child: const Text('Lire la politique de confidentialité', style: TextStyle(decoration: TextDecoration.underline))),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(width: double.infinity, child: FilledButton(onPressed: _busy ? null : _register, child: const Text('S\'inscrire'))),
                ]),
              ),
            ),
          ),
        ),
      );
}

class NewPasswordScreen extends StatefulWidget {
  const NewPasswordScreen({super.key});
  @override
  State<NewPasswordScreen> createState() => _NewPassState();
}

class _NewPassState extends State<NewPasswordScreen> {
  final _p = TextEditingController();
  Future<void> _save() async {
    if (_p.text.length < 8) return snack(context, 'Au moins 8 caractères.', error: true);
    try {
      await sb.auth.updateUser(UserAttributes(password: _p.text));
      AppSession.I.endRecovery();
    } catch (e) {
      if (mounted) snack(context, errText(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) => _authPage([
        const AuthHeader(),
        const Text('Choisissez un nouveau mot de passe'),
        const SizedBox(height: 12),
        field(_p, 'Nouveau mot de passe', obscure: true),
        SizedBox(width: double.infinity, child: FilledButton(onPressed: _save, child: const Text('Enregistrer'))),
      ]);
}

class BlockedScreen extends StatelessWidget {
  const BlockedScreen({super.key});
  @override
  Widget build(BuildContext context) => _authPage([
        const AuthHeader(),
        const Icon(Icons.block, size: 48),
        const SizedBox(height: 12),
        Text(AppSession.I.profile?['status'] == 'pending'
            ? 'Votre inscription est en attente de validation par la direction de la chorale.\nVous pourrez vous connecter dès qu\'elle sera approuvée.'
            : 'Votre compte est désactivé ou suspendu.\nContactez la direction de la chorale.', textAlign: TextAlign.center),
        const SizedBox(height: 16),
        OutlinedButton(onPressed: () => AppSession.I.refresh(), child: const Text('Actualiser')),
        FilledButton(onPressed: () => sb.auth.signOut(), child: const Text('Se déconnecter')),
      ]);
}

class ProfileErrorScreen extends StatelessWidget {
  final String message;
  const ProfileErrorScreen({super.key, required this.message});
  @override
  Widget build(BuildContext context) => _authPage([
        const AuthHeader(),
        Text(message, textAlign: TextAlign.center),
        const SizedBox(height: 16),
        FilledButton(onPressed: () => AppSession.I.refresh(), child: const Text('Réessayer')),
        TextButton(onPressed: () => sb.auth.signOut(), child: const Text('Se déconnecter')),
      ]);
}
