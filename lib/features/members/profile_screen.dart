import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/app_session.dart';
import '../../core/labels.dart';
import '../../core/ui.dart';
import '../legal/privacy_screen.dart';
import 'members_screen.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});
  @override
  State<ProfileScreen> createState() => _ProfileState();
}

class _ProfileState extends State<ProfileScreen> {
  final p = AppSession.I.profile!;
  late final first = TextEditingController(text: p['first_name']);
  late final last = TextEditingController(text: p['last_name']);
  late final phone = TextEditingController(text: p['phone'] ?? '');
  late bool cData = p['consent_data'] == true;
  late bool cMedia = p['consent_media'] == true;

  Future<void> _save() async {
    try {
      await sb.from('profiles').update({
        'first_name': first.text.trim(),
        'last_name': last.text.trim(),
        'phone': phone.text.trim().isEmpty ? null : phone.text.trim(),
        'consent_data': cData,
        'consent_media': cMedia,
        'consent_at': DateTime.now().toUtc().toIso8601String(),
      }).eq('id', AppSession.I.uid);
      await AppSession.I.refresh();
      if (mounted) snack(context, 'Profil enregistré.');
    } catch (e) {
      if (mounted) snack(context, errText(e), error: true);
    }
  }

  Future<void> _photo() async {
    final r = await FilePicker.platform.pickFiles(type: FileType.image, withData: true);
    if (r == null || r.files.single.bytes == null) return;
    final f = r.files.single;
    if (f.size > 5 * 1024 * 1024) return snack(context, 'Image trop lourde (5 Mo max).', error: true);
    final ext = (f.extension ?? 'jpg').toLowerCase();
    if (!['jpg', 'jpeg', 'png', 'webp'].contains(ext)) return snack(context, 'Format non autorisé.', error: true);
    try {
      final path = '${AppSession.I.uid}/avatar_${DateTime.now().millisecondsSinceEpoch}.$ext';
      await sb.storage.from('avatars').uploadBinary(path, f.bytes!, fileOptions: FileOptions(contentType: mime(ext)));
      await sb.from('profiles').update({'photo_path': path}).eq('id', AppSession.I.uid);
      await AppSession.I.refresh();
      if (mounted) setState(() {});
    } catch (e) {
      if (mounted) snack(context, errText(e), error: true);
    }
  }

  Future<void> _password() async {
    final c = TextEditingController();
    final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
              title: const Text('Changer le mot de passe'),
              content: field(c, 'Nouveau mot de passe (8 min.)', obscure: true),
              actions: [
                TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
                FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Valider')),
              ],
            ));
    if (ok != true) return;
    if (c.text.length < 8) return snack(context, 'Au moins 8 caractères.', error: true);
    try {
      await sb.auth.updateUser(UserAttributes(password: c.text));
      if (mounted) snack(context, 'Mot de passe modifié.');
    } catch (e) {
      if (mounted) snack(context, errText(e), error: true);
    }
  }

  Future<void> _anonymize() async {
    if (!await confirmDialog(context, 'Vos données personnelles seront anonymisées et votre compte désactivé. Cette action est irréversible. Continuer ?')) return;
    try {
      await sb.rpc('anonymize_me');
      await sb.auth.signOut();
    } catch (e) {
      if (mounted) snack(context, errText(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cur = AppSession.I.profile!;
    return ListView(children: [
      MemberCard(cur),
      Center(child: TextButton.icon(onPressed: _photo, icon: const Icon(Icons.photo_camera_outlined), label: const Text('Changer la photo'))),
      Padding(
        padding: const EdgeInsets.all(16),
        child: Column(children: [
          field(first, 'Prénom'),
          field(last, 'Nom'),
          field(phone, 'Téléphone', type: TextInputType.phone),
          SwitchListTile(title: const Text('Consentement au traitement de mes données'), value: cData, onChanged: (v) => setState(() => cData = v)),
          SwitchListTile(title: const Text('Consentement photos / vidéos me concernant'), value: cMedia, onChanged: (v) => setState(() => cMedia = v)),
          SizedBox(width: double.infinity, child: FilledButton(onPressed: _save, child: const Text('Enregistrer'))),
        ]),
      ),
      ListTile(leading: const Icon(Icons.lock_outline), title: const Text('Changer le mot de passe'), onTap: _password),
      ListTile(
          leading: const Icon(Icons.privacy_tip_outlined),
          title: const Text('Politique de confidentialité'),
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const PrivacyScreen()))),
      ListTile(
          leading: const Icon(Icons.delete_outline, color: Colors.red),
          title: const Text('Supprimer mes données personnelles', style: TextStyle(color: Colors.red)),
          onTap: _anonymize),
      const SizedBox(height: 24),
    ]);
  }
}
