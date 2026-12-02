import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/app_session.dart';
import '../../core/labels.dart';
import '../../core/ui.dart';

class ArchivesScreen extends StatefulWidget {
  const ArchivesScreen({super.key});
  @override
  State<ArchivesScreen> createState() => _ArchivesState();
}

class _ArchivesState extends State<ArchivesScreen> {
  String kind = '', q = '';
  int v = 0;

  Future<void> _open(Map<String, dynamic> m) async {
    try {
      final url = await signedUrl('media', m['storage_path']);
      if (!mounted) return;
      if (m['kind'] == 'photo' || m['kind'] == 'poster') {
        showDialog(context: context, builder: (_) => Dialog(child: InteractiveViewer(child: Image.network(url))));
      } else {
        await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
      }
    } catch (e) {
      if (mounted) snack(context, errText(e), error: true);
    }
  }

  Future<void> _delete(Map<String, dynamic> m) async {
    if (!await confirmDialog(context, 'Supprimer « ${m['title']} » des archives ?')) return;
    try {
      await sb.storage.from('media').remove([m['storage_path']]);
      await sb.from('media_items').delete().eq('id', m['id']);
      if (mounted) setState(() => v++);
    } catch (e) {
      if (mounted) snack(context, errText(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        floatingActionButton: AppSession.I.isStaff
            ? FloatingActionButton.extended(
                icon: const Icon(Icons.upload),
                label: const Text('Ajouter'),
                onPressed: () async {
                  final ok = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => const _UploadMedia()));
                  if (ok == true) setState(() => v++);
                })
            : null,
        body: Column(children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: Row(children: [
              Expanded(child: TextField(decoration: const InputDecoration(prefixIcon: Icon(Icons.search), labelText: 'Titre, catégorie ou année'), onChanged: (x) => setState(() => q = x.toLowerCase()))),
              const SizedBox(width: 8),
              SizedBox(width: 140, child: dropdown('Type', kind, {'': 'Tous', ...mediaKindLabels}, (x) => setState(() => kind = x ?? ''))),
            ]),
          ),
          Expanded(
            child: FutureView<List<Map<String, dynamic>>>(
              key: ValueKey(v),
              load: () async => rowsOf(await sb.from('media_items').select().order('taken_on', ascending: false, nullsFirst: false).order('created_at', ascending: false)),
              builder: (c, list, reload) {
                final f = list.where((m) {
                  final text = '${m['title']} ${m['category'] ?? ''} ${m['taken_on'] ?? ''}'.toLowerCase();
                  return (kind.isEmpty || m['kind'] == kind) && text.contains(q);
                }).toList();
                if (f.isEmpty) return emptyText('Aucun élément dans les archives.');
                return RefreshIndicator(
                  onRefresh: () async => reload(),
                  child: GridView.builder(
                    padding: const EdgeInsets.all(12),
                    gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: 200, mainAxisSpacing: 10, crossAxisSpacing: 10, childAspectRatio: 0.85),
                    itemCount: f.length,
                    itemBuilder: (c, i) {
                      final m = f[i];
                      final isImg = m['kind'] == 'photo' || m['kind'] == 'poster';
                      return InkWell(
                        onTap: () => _open(m),
                        onLongPress: AppSession.I.isStaff ? () => _delete(m) : null,
                        child: Card(
                          clipBehavior: Clip.antiAlias,
                          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                            Expanded(
                              child: isImg
                                  ? FutureBuilder<String>(
                                      future: signedUrl('media', m['storage_path']),
                                      builder: (c, s) => s.hasData ? Image.network(s.data!, fit: BoxFit.cover) : const Center(child: CircularProgressIndicator()))
                                  : Center(child: Icon(m['kind'] == 'video' ? Icons.videocam : Icons.audiotrack, size: 48)),
                            ),
                            Padding(
                              padding: const EdgeInsets.all(8),
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Text('${m['title']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.bold)),
                                Text('${mediaKindLabels[m['kind']]} • ${m['taken_on'] ?? ''}', style: const TextStyle(fontSize: 11)),
                              ]),
                            ),
                          ]),
                        ),
                      );
                    },
                  ),
                );
              },
            ),
          ),
        ]),
      );
}

class _UploadMedia extends StatefulWidget {
  const _UploadMedia();
  @override
  State<_UploadMedia> createState() => _UploadMediaState();
}

class _UploadMediaState extends State<_UploadMedia> {
  final title = TextEditingController(), category = TextEditingController();
  String kind = 'photo';
  DateTime date = DateTime.now();
  bool consent = false, saving = false;
  PlatformFile? file;

  static const exts = {
    'photo': ['jpg', 'jpeg', 'png', 'webp'],
    'poster': ['jpg', 'jpeg', 'png', 'webp', 'pdf'],
    'video': ['mp4', 'mov'],
    'audio': ['mp3', 'm4a', 'wav']
  };

  Future<void> _pick() async {
    final r = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: exts[kind], withData: true);
    final f = r?.files.single;
    if (f == null) return;
    if (f.size > 50 * 1024 * 1024) return snack(context, 'Fichier trop lourd (50 Mo max).', error: true);
    setState(() => file = f);
  }

  Future<void> _save() async {
    if (title.text.trim().isEmpty || file == null) return snack(context, 'Titre et fichier obligatoires.', error: true);
    if (!consent) return snack(context, 'Confirmez le consentement des personnes concernées.', error: true);
    setState(() => saving = true);
    try {
      final path = '$kind/${DateTime.now().millisecondsSinceEpoch}_${safeName(file!.name)}';
      await sb.storage.from('media').uploadBinary(path, file!.bytes!, fileOptions: FileOptions(contentType: mime(file!.extension ?? '')));
      await sb.from('media_items').insert({
        'kind': kind,
        'title': title.text.trim(),
        'category': category.text.trim().isEmpty ? null : category.text.trim(),
        'taken_on': date.toIso8601String().substring(0, 10),
        'storage_path': path,
      });
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        snack(context, errText(e), error: true);
        setState(() => saving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Ajouter aux archives')),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          dropdown('Type', kind, mediaKindLabels, (v) => setState(() {
                kind = v ?? kind;
                file = null;
              })),
          field(title, 'Titre'),
          field(category, 'Catégorie (ex. Concert de Noël)'),
          ListTile(
              leading: const Icon(Icons.calendar_today),
              title: Text(fmtDate(date.toIso8601String(), time: false)),
              onTap: () async {
                final d = await showDatePicker(context: context, firstDate: DateTime(2000), lastDate: DateTime(2100), initialDate: date);
                if (d != null) setState(() => date = d);
              }),
          OutlinedButton.icon(onPressed: _pick, icon: const Icon(Icons.attach_file), label: Text(file?.name ?? 'Choisir le fichier')),
          CheckboxListTile(
              value: consent,
              onChanged: (v) => setState(() => consent = v ?? false),
              controlAffinity: ListTileControlAffinity.leading,
              title: const Text('J\'atteste avoir le consentement des membres visibles ou audibles dans ce média.')),
          const SizedBox(height: 12),
          FilledButton(onPressed: saving ? null : _save, child: Text(saving ? 'Envoi…' : 'Publier')),
        ]),
      );
}
