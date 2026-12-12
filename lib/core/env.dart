/// Configuração vinda de --dart-define (nunca deixar chaves no código).
class Env {
  static const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const supabaseAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');
  static const clinicName =
      String.fromEnvironment('CLINIC_NAME', defaultValue: 'Clínica de Estética');

  static bool get isConfigured =>
      supabaseUrl.isNotEmpty && supabaseAnonKey.isNotEmpty;
}
