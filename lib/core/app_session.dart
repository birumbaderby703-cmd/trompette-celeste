import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

SupabaseClient get sb => Supabase.instance.client;

String errText(Object e) {
  if (e is PostgrestException) return e.message;
  if (e is AuthException) return e.message;
  if (e is StorageException) return e.message;
  final s = e.toString();
  if (s.contains('SocketException') || s.contains('ClientException') || s.contains('Failed host lookup')) {
    return 'Connexion Internet indisponible. Vérifiez votre réseau et réessayez.';
  }
  return s;
}

/// État de session et profil courant (les permissions réelles restent contrôlées par RLS côté serveur).
class AppSession extends ChangeNotifier {
  static final AppSession I = AppSession._();
  AppSession._();

  Map<String, dynamic>? profile;
  bool loading = false;
  bool recovery = false;
  String? error;

  Session? get session => sb.auth.currentSession;
  String get uid => sb.auth.currentUser!.id;
  String get role => (profile?['role'] ?? 'choriste') as String;
  bool get isActive => profile?['status'] == 'active';
  bool get isAdmin => role == 'admin';
  bool get isDirection => role == 'admin' || role == 'direction';
  bool get isStaff => isDirection || role == 'dept_head';
  bool get isTreasurer => isAdmin || profile?['is_treasurer'] == true;
  bool get isCommunication =>
    profile?['department_id'] == '005a2d8b-316d-4170-9de7-4552d4824345';

bool get canEditFinance => isAdmin || isCommunication;

  void init() {
    sb.auth.onAuthStateChange.listen((d) {
      if (d.event == AuthChangeEvent.passwordRecovery) recovery = true;
      refresh();
    });
    refresh();
  }

  void endRecovery() {
    recovery = false;
    notifyListeners();
  }

  Future<void> refresh() async {
    if (session == null) {
      profile = null;
      error = null;
      notifyListeners();
      return;
    }
    loading = true;
    notifyListeners();
    try {
      profile = await sb.from('profiles').select().eq('id', uid).single();
      error = null;
    } catch (e) {
      error = errText(e);
    }
    loading = false;
    notifyListeners();
  }
}
