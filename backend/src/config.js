export function loadConfig(env = process.env) {
  const required = ['SUPABASE_URL', 'SUPABASE_SERVICE_ROLE_KEY', 'GEMINI_API_KEY', 'WEBHOOK_SECRET'];
  const missing = required.filter((k) => !env[k]);
  return {
    missing,
    port: Number(env.PORT || 3000),
    supabaseUrl: (env.SUPABASE_URL || '').replace(/\/$/, ''),
    serviceKey: env.SUPABASE_SERVICE_ROLE_KEY,
    geminiKey: env.GEMINI_API_KEY,
    geminiModel: env.GEMINI_MODEL || 'gemini-2.0-flash',
    webhookSecret: env.WEBHOOK_SECRET,
    firebaseJson: env.FIREBASE_SERVICE_ACCOUNT_JSON || '',
    allowedOrigin: env.ALLOWED_ORIGIN || '*',
  };
}
