import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/app_session.dart';
import '../../core/labels.dart';
import '../../core/ui.dart';

class MusicScreen extends StatelessWidget {
  const MusicScreen({super.key});
  @override
  Widget build(BuildContext context) => const TabsPage({'Bibliothèque': _Library(training: false), 'Entraînement vocal': _Library(training: true)});
}

class _Library extends StatefulWidget {
  final bool training;
  const _Library({required this.training});
  @override
  State<_Library> createState() => _LibraryState();
}

class _LibraryState extends State<_Library> {
  String q = '';
  String? voice;
  int v = 0;

  @override
  void initState() {
    super.initState();
    if (widget.training) voice = AppSession.I.profile?['voice'];
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        floatingActionButton: AppSession.I.isStaff
            ? FloatingActionButton.extended(
                icon: const Icon(Icons.add),
                label: const Text('Ajouter'),
                onPressed: () async {
                  final ok = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => AddSongScreen(training: widget.training)));
                  if (ok == true) setState(() => v++);
                })
            : null,
        body: Column(children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: Row(children: [
              Expanded(child: TextField(decoration: const InputDecoration(prefixIcon: Icon(Icons.search), labelText: 'Rechercher un chant'), onChanged: (x) => setState(() => q = x.toLowerCase()))),
              const SizedBox(width: 8),
              SizedBox(width: 140, child: dropdown('Pupitre', voice ?? '', {'': 'Tous', ...voiceLabels}, (x) => setState(() => voice = (x == null || x.isEmpty) ? null : x))),
            ]),
          ),
          Expanded(
            child: FutureView<List<Map<String, dynamic>>>(
              key: ValueKey(v),
              load: () async {
                var qb = sb.from('songs').select();
                if (widget.training) qb = qb.eq('is_training_material', true);
                return rowsOf(await qb.order('title'));
              },
              builder: (c, list, reload) {
                final f = list.where((s) {
                  final okV = voice == null || s['voice'] == null || s['voice'] == voice;
                  final okQ = '${s['title']} ${s['composer'] ?? ''} ${s['category'] ?? ''}'.toLowerCase().contains(q);
                  return okV && okQ;
                }).toList();
                if (f.isEmpty) return emptyText(widget.training ? 'Aucun support d\'entraînement pour ce pupitre.' : 'Aucun chant trouvé.');
                return ListView(children: [
                  for (final s in f)
                    ListTile(
                      leading: Icon(s['audio_path'] != null ? Icons.music_note : Icons.lyrics_outlined),
                      title: Text('${s['title']}'),
                      subtitle: Text('${s['composer'] ?? 'Compositeur inconnu'} • ${s['category'] ?? 'Sans catégorie'} • ${voiceLabels[s['voice']] ?? 'Tous pupitres'}'),
                      onTap: () async {
                        final changed = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => SongDetail(s)));
                        if (changed == true) reload();
                      },
                    ),
                ]);
              },
            ),
          ),
        ]),
      );
}

class SongDetail extends StatefulWidget {
  final Map<String, dynamic> song;
  const SongDetail(this.song, {super.key});
  @override
  State<SongDetail> createState() => _SongDetailState();
}

class _SongDetailState extends State<SongDetail> {
  final _player = AudioPlayer();
  bool _loaded = false;

  @override
  void dispose() {
    _player.dispose();
    super.dispose();
  }

  Future<void> _toggle() async {
    try {
      if (!_loaded) {
        await _player.setUrl(await signedUrl('songs', widget.song['audio_path']));
        _loaded = true;
      }
      if (_player.playing) {
        await _player.pause();
      } else {
        _player.play();
      }
    } catch (e) {
      if (mounted) snack(context, 'Lecture impossible : ${errText(e)}', error: true);
    }
  }

  Future<void> _openScore() async {
    try {
      await launchUrl(Uri.parse(await signedUrl('songs', widget.song['score_path'])), mode: LaunchMode.externalApplication);
    } catch (e) {
      if (mounted) snack(context, errText(e), error: true);
    }
  }

  Future<void> _delete() async {
    if (!await confirmDialog(context, 'Supprimer ce chant ?')) return;
    try {
      for (final k in ['audio_path', 'score_path']) {
        if (widget.song[k] != null) await sb.storage.from('songs').remove([widget.song[k]]);
      }
      await sb.from('songs').delete().eq('id', widget.song['id']);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) snack(context, errText(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.song;
    return Scaffold(
      appBar: AppBar(title: Text('${s['title']}'), actions: [if (AppSession.I.isStaff) IconButton(onPressed: _delete, icon: const Icon(Icons.delete_outline))]),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Text('${s['composer'] ?? 'Compositeur inconnu'}', style: Theme.of(context).textTheme.titleMedium),
        Text('${s['category'] ?? ''} • ${voiceLabels[s['voice']] ?? 'Tous pupitres'}'),
        const SizedBox(height: 12),
        if (s['audio_path'] != null)
          StreamBuilder<PlayerState>(
            stream: _player.playerStateStream,
            builder: (c, snap) {
              final playing = snap.data?.playing ?? false;
              return FilledButton.icon(onPressed: _toggle, icon: Icon(playing ? Icons.pause : Icons.play_arrow), label: Text(playing ? 'Pause' : 'Écouter'));
            },
          ),
        if (s['score_path'] != null) ...[
          const SizedBox(height: 8),
          OutlinedButton.icon(onPressed: _openScore, icon: const Icon(Icons.description_outlined), label: const Text('Ouvrir / télécharger la partition')),
        ],
        sectionTitle(context, 'Paroles'),
        SelectableText((s['lyrics'] ?? 'Paroles non disponibles.').toString()),
      ]),
    );
  }
}

class AddSongScreen extends StatefulWidget {
  final bool training;
  const AddSongScreen({super.key, required this.training});
  @override
  State<AddSongScreen> createState() => _AddSongState();
}

class _AddSongState extends State<AddSongScreen> {
  final title = TextEditingController(), composer = TextEditingController(), category = TextEditingController(), lyrics = TextEditingController();
  String? voice;
  late bool training = widget.training;
  PlatformFile? audio, score;
  bool saving = false;

  Future<PlatformFile?> _pick(List<String> ext) async {
    final r = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: ext, withData: true);
    final f = r?.files.single;
    if (f == null) return null;
    if (f.size > 50 * 1024 * 1024) {
      if (mounted) snack(context, 'Fichier trop lourd (50 Mo max).', error: true);
      return null;
    }
    return f;
  }

  Future<String> _upload(PlatformFile f, String folder) async {
    final path = '$folder/${DateTime.now().millisecondsSinceEpoch}_${safeName(f.name)}';
    await sb.storage.from('songs').uploadBinary(path, f.bytes!, fileOptions: FileOptions(contentType: mime(f.extension ?? '')));
    return path;
  }

  Future<void> _save() async {
    if (title.text.trim().isEmpty) return snack(context, 'Le titre est obligatoire.', error: true);
    setState(() => saving = true);
    try {
      final a = audio == null ? null : await _upload(audio!, 'audio');
      final s = score == null ? null : await _upload(score!, 'scores');
      await sb.from('songs').insert({
        'title': title.text.trim(),
        'composer': composer.text.trim().isEmpty ? null : composer.text.trim(),
        'category': category.text.trim().isEmpty ? null : category.text.trim(),
        'lyrics': lyrics.text.trim().isEmpty ? null : lyrics.text.trim(),
        'voice': (voice == null || voice!.isEmpty) ? null : voice,
        'audio_path': a,
        'score_path': s,
        'is_training_material': training,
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
        appBar: AppBar(title: const Text('Ajouter un chant')),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          field(title, 'Titre'),
          field(composer, 'Compositeur'),
          field(category, 'Catégorie (ex. Louange, Adoration)'),
          dropdown('Pupitre', voice ?? '', {'': 'Tous pupitres', ...voiceLabels}, (x) => setState(() => voice = x)),
          SwitchListTile(title: const Text('Support d\'entraînement vocal'), value: training, onChanged: (x) => setState(() => training = x)),
          field(lyrics, 'Paroles', lines: 8),
          OutlinedButton.icon(
              onPressed: () async {
                final f = await _pick(['mp3', 'm4a', 'wav', 'aac', 'ogg']);
                if (f != null) setState(() => audio = f);
              },
              icon: const Icon(Icons.audiotrack),
              label: Text(audio?.name ?? 'Choisir un fichier audio')),
          const SizedBox(height: 8),
          OutlinedButton.icon(
              onPressed: () async {
                final f = await _pick(['pdf', 'png', 'jpg', 'jpeg']);
                if (f != null) setState(() => score = f);
              },
              icon: const Icon(Icons.description),
              label: Text(score?.name ?? 'Choisir une partition (PDF/image autorisée)')),
          const SizedBox(height: 16),
          FilledButton(onPressed: saving ? null : _save, child: Text(saving ? 'Envoi…' : 'Enregistrer')),
        ]),
      );
}
