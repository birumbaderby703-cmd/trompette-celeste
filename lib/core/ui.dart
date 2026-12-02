import 'package:flutter/material.dart';
import 'app_session.dart';

final themeMode = ValueNotifier<ThemeMode>(ThemeMode.system);

void snack(BuildContext c, String m, {bool error = false}) {
  ScaffoldMessenger.of(c).showSnackBar(
      SnackBar(content: Text(m), backgroundColor: error ? Colors.red.shade800 : null));
}

Future<bool> confirmDialog(BuildContext c, String msg) async {
  final r = await showDialog<bool>(
      context: c,
      builder: (ctx) => AlertDialog(content: Text(msg), actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Confirmer')),
          ]));
  return r ?? false;
}

String mime(String ext) {
  switch (ext.toLowerCase()) {
    case 'mp3': return 'audio/mpeg';
    case 'm4a': return 'audio/mp4';
    case 'wav': return 'audio/wav';
    case 'aac': return 'audio/aac';
    case 'ogg': return 'audio/ogg';
    case 'pdf': return 'application/pdf';
    case 'png': return 'image/png';
    case 'jpg':
    case 'jpeg': return 'image/jpeg';
    case 'webp': return 'image/webp';
    case 'mp4': return 'video/mp4';
    case 'mov': return 'video/quicktime';
    default: return 'application/octet-stream';
  }
}

String safeName(String n) => n.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');

Future<String> signedUrl(String bucket, String path) => sb.storage.from(bucket).createSignedUrl(path, 3600);

class ErrorView extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;
  const ErrorView({super.key, required this.message, required this.onRetry});
  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.cloud_off, size: 48),
            const SizedBox(height: 12),
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            FilledButton(onPressed: onRetry, child: const Text('Réessayer')),
          ]),
        ),
      );
}

class FutureView<T> extends StatefulWidget {
  final Future<T> Function() load;
  final Widget Function(BuildContext, T, VoidCallback reload) builder;
  const FutureView({super.key, required this.load, required this.builder});
  @override
  State<FutureView<T>> createState() => _FutureViewState<T>();
}

class _FutureViewState<T> extends State<FutureView<T>> {
  late Future<T> f;
  @override
  void initState() {
    super.initState();
    f = widget.load();
  }

  void reload() => setState(() => f = widget.load());

  @override
  Widget build(BuildContext context) => FutureBuilder<T>(
        future: f,
        builder: (c, s) {
          if (s.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
          if (s.hasError) return ErrorView(message: errText(s.error!), onRetry: reload);
          return widget.builder(c, s.data as T, reload);
        },
      );
}

class Avatar extends StatelessWidget {
  final String? path;
  final String name;
  final double radius;
  const Avatar({super.key, this.path, required this.name, this.radius = 22});
  String get _ini => name.trim().isEmpty
      ? '?'
      : name.trim().split(' ').where((e) => e.isNotEmpty).take(2).map((e) => e[0].toUpperCase()).join();
  @override
  Widget build(BuildContext context) {
    final fallback = CircleAvatar(radius: radius, child: Text(_ini));
    if (path == null || path!.isEmpty) return fallback;
    return FutureBuilder<String>(
        future: signedUrl('avatars', path!),
        builder: (c, s) => s.hasData ? CircleAvatar(radius: radius, backgroundImage: NetworkImage(s.data!)) : fallback);
  }
}

class TabsPage extends StatelessWidget {
  final Map<String, Widget> tabs;
  const TabsPage(this.tabs, {super.key});
  @override
  Widget build(BuildContext context) => DefaultTabController(
        length: tabs.length,
        child: Column(children: [
          Material(
              color: Theme.of(context).colorScheme.surface,
              child: TabBar(isScrollable: true, tabAlignment: TabAlignment.start, tabs: [for (final t in tabs.keys) Tab(text: t)])),
          Expanded(child: TabBarView(children: tabs.values.toList())),
        ]),
      );
}

Widget field(TextEditingController c, String label, {bool obscure = false, TextInputType? type, int lines = 1}) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
          controller: c,
          obscureText: obscure,
          keyboardType: type,
          maxLines: obscure ? 1 : lines,
          decoration: InputDecoration(labelText: label)),
    );

Widget dropdown(String label, String? value, Map<String, String> items, ValueChanged<String?> onChanged) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: DropdownButtonFormField<String>(
        value: items.containsKey(value) ? value : null,
        isExpanded: true,
        decoration: InputDecoration(labelText: label),
        items: [for (final e in items.entries) DropdownMenuItem(value: e.key, child: Text(e.value, overflow: TextOverflow.ellipsis))],
        onChanged: onChanged,
      ),
    );

Widget sectionTitle(BuildContext c, String t) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 18, 16, 8),
    child: Text(t, style: Theme.of(c).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)));

Widget emptyText(String t) => Padding(padding: const EdgeInsets.all(32), child: Center(child: Text(t, textAlign: TextAlign.center)));

Future<String> defaultCurrency() async {
  try {
    final r = await sb.from('app_settings').select('value').eq('key', 'default_currency').maybeSingle();
    return (r?['value'] ?? 'BIF').toString();
  } catch (_) {
    return 'BIF';
  }
}

Future<Map<String, String>> currencyMap() async {
  try {
    final r = rowsOf(await sb.from('currencies').select('code,symbol'));
    return {for (final c in r) c['code'] as String: '${c['code']} (${c['symbol']})'};
  } catch (_) {
    return {'BIF': 'BIF (FBU)'};
  }
}

List<Map<String, dynamic>> rowsOf(dynamic v) => (v as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
