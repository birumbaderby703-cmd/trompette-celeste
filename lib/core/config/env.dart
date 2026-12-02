/// Clé publique (« publishable ») Supabase : conçue pour être dans l'application.
/// La sécurité repose sur les règles RLS de la base, pas sur le secret de cette clé.
/// NE JAMAIS mettre ici une clé « secret » (sb_secret_...) ni « service_role ».
class Env {
  static const supabaseUrl = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: 'https://upsowhrezkllchrgfsth.supabase.co',
  );
  static const supabaseAnonKey = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
    defaultValue: 'sb_publishable_S8O9TMNYsA75fCbPlf5MyQ_Mr3cyCmJ',
  );
  static bool get isConfigured => supabaseUrl.startsWith('https://') && supabaseAnonKey.isNotEmpty;
}
