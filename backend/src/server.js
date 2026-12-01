import http from 'node:http';
import { timingSafeEqual } from 'node:crypto';
import { loadConfig } from './config.js';
import { authenticate } from './auth.js';
import { runAi, TASKS, MAX_CHARS } from './ai.js';
import { sendPush } from './fcm.js';

const sbHeaders = (cfg) => ({ apikey: cfg.serviceKey, Authorization: `Bearer ${cfg.serviceKey}`, 'Content-Type': 'application/json' });
const safeEq = (a, b) => { const x = Buffer.from(a), y = Buffer.from(b); return x.length === y.length && timingSafeEqual(x, y); };

export function createApp(cfg, fetchFn = fetch) {
  const hits = new Map(); // تحديد معدل بسيط: 20 طلب AI في الدقيقة لكل مستخدم
  const limited = (id) => {
    const now = Date.now(); const arr = (hits.get(id) || []).filter((t) => now - t < 60000);
    arr.push(now); hits.set(id, arr); return arr.length > 20;
  };
  const send = (res, code, obj) => {
    res.writeHead(code, { 'Content-Type': 'application/json; charset=utf-8', 'Access-Control-Allow-Origin': cfg.allowedOrigin,
      'Access-Control-Allow-Headers': 'authorization,content-type' });
    res.end(JSON.stringify(obj));
  };
  const readJson = (req) => new Promise((ok, bad) => {
    let s = ''; req.on('data', (c) => { s += c; if (s.length > 200000) { bad(Object.assign(new Error('too_large'), { status: 413 })); req.destroy(); } });
    req.on('end', () => { try { ok(s ? JSON.parse(s) : {}); } catch { bad(Object.assign(new Error('bad_json'), { status: 400 })); } });
  });

  return http.createServer(async (req, res) => {
    try {
      if (req.method === 'OPTIONS') return send(res, 204, {});
      const path = new URL(req.url, 'http://x').pathname;

      if (req.method === 'GET' && path === '/health') return send(res, 200, { ok: true });

      // الذكاء الاصطناعي: للكاتب والجنة والمدير فقط
      if (req.method === 'POST' && path.startsWith('/ai/')) {
        const task = path.slice(4);
        if (!TASKS[task]) return send(res, 404, { error: 'unknown_task' });
        const user = await authenticate(req, cfg, fetchFn);
        if (!user) return send(res, 401, { error: 'unauthorized' });
        if (!user.roles.some((r) => ['writer', 'committee', 'admin'].includes(r))) return send(res, 403, { error: 'forbidden' });
        if (limited(user.id)) return send(res, 429, { error: 'rate_limited' });
        const { text, language } = await readJson(req);
        if (typeof text !== 'string' || !text.trim()) return send(res, 400, { error: 'text_required' });
        if (text.length > MAX_CHARS) return send(res, 413, { error: 'text_too_long', max: MAX_CHARS });
        const result = await runAi(cfg, task, text, language, fetchFn);
        return send(res, 200, { task, result, note: 'اقتراحات فقط؛ لا يُطبَّق أي تغيير دون موافقة الكاتب' });
      }

      // Supabase Database Webhook على جدول notifications (INSERT) -> دفع FCM
      if (req.method === 'POST' && path === '/webhooks/notification') {
        if (!safeEq(req.headers['x-webhook-secret'] || '', cfg.webhookSecret)) return send(res, 401, { error: 'unauthorized' });
        const { record } = await readJson(req);
        if (!record?.title) return send(res, 400, { error: 'bad_record' });
        const payload = { title: record.title, body: record.body || '', data: { type: record.type, ...(record.data || {}) } };
        if (!record.user_id) {
          await sendPush(cfg, { topic: 'all' }, payload, fetchFn);
          return send(res, 200, { sent: 'topic' });
        }
        const pr = await fetchFn(`${cfg.supabaseUrl}/rest/v1/profiles?select=fcm_token&id=eq.${encodeURIComponent(record.user_id)}`, { headers: sbHeaders(cfg) });
        const token = pr.ok ? (await pr.json())[0]?.fcm_token : null;
        if (!token) return send(res, 200, { sent: false, reason: 'no_token' });
        try { await sendPush(cfg, { token }, payload, fetchFn); }
        catch (e) {
          if (e.staleToken) { // تنظيف الرمز المنتهي
            await fetchFn(`${cfg.supabaseUrl}/rest/v1/profiles?id=eq.${encodeURIComponent(record.user_id)}`, { method: 'PATCH', headers: sbHeaders(cfg), body: JSON.stringify({ fcm_token: null }) });
            return send(res, 200, { sent: false, reason: 'stale_token_removed' });
          }
          throw e;
        }
        return send(res, 200, { sent: true });
      }

      return send(res, 404, { error: 'not_found' });
    } catch (e) {
      return send(res, e.status || 500, { error: e.status ? e.message : 'internal_error' });
    }
  });
}

if (import.meta.url === `file://${process.argv[1]}`) {
  const cfg = loadConfig();
  if (cfg.missing.length) { console.error('Missing env vars:', cfg.missing.join(', ')); process.exit(1); }
  createApp(cfg).listen(cfg.port, () => console.log('listening on', cfg.port));
}
