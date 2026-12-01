import test from 'node:test';
import assert from 'node:assert/strict';
import { createApp } from '../src/server.js';
import { loadConfig } from '../src/config.js';

const cfg = loadConfig({ SUPABASE_URL: 'https://sb.test', SUPABASE_SERVICE_ROLE_KEY: 'svc', GEMINI_API_KEY: 'g', WEBHOOK_SECRET: 'sec' });

function mockFetch({ roles = ['writer'], status = 'active', gemini = 'نتيجة' } = {}) {
  return async (url, opts = {}) => {
    const u = String(url);
    const ok = (b) => ({ ok: true, status: 200, json: async () => b, text: async () => JSON.stringify(b) });
    if (u.includes('/auth/v1/user')) return opts.headers.Authorization === 'Bearer good' ? ok({ id: 'u1' }) : { ok: false, status: 401 };
    if (u.includes('/rest/v1/user_roles')) return ok(roles.map((role) => ({ role })));
    if (u.includes('/rest/v1/profiles?select=status')) return ok([{ status }]);
    if (u.includes('generativelanguage')) { mockFetch.lastBody = opts.body; return ok({ candidates: [{ content: { parts: [{ text: gemini }] } }] }); }
    return { ok: false, status: 500, text: async () => '' };
  };
}
async function call(app, method, path, { headers = {}, body } = {}) {
  await new Promise((r) => app.listen(0, r));
  const port = app.address().port;
  const res = await fetch(`http://127.0.0.1:${port}${path}`, { method, headers: { 'content-type': 'application/json', ...headers }, body: body ? JSON.stringify(body) : undefined });
  const json = await res.json(); app.close(); return { status: res.status, json };
}

test('health', async () => assert.equal((await call(createApp(cfg, mockFetch()), 'GET', '/health')).status, 200));
test('ai: بدون توكن => 401', async () => assert.equal((await call(createApp(cfg, mockFetch()), 'POST', '/ai/proofread', { body: { text: 'x' } })).status, 401));
test('ai: قارئ فقط => 403', async () => assert.equal((await call(createApp(cfg, mockFetch({ roles: ['reader'] })), 'POST', '/ai/proofread', { headers: { authorization: 'Bearer good' }, body: { text: 'x' } })).status, 403));
test('ai: حساب موقوف => 401', async () => assert.equal((await call(createApp(cfg, mockFetch({ status: 'suspended' })), 'POST', '/ai/proofread', { headers: { authorization: 'Bearer good' }, body: { text: 'x' } })).status, 401));
test('ai: كاتب ينجح', async () => {
  const r = await call(createApp(cfg, mockFetch()), 'POST', '/ai/summarize', { headers: { authorization: 'Bearer good' }, body: { text: 'نص', language: 'ar' } });
  assert.equal(r.status, 200); assert.equal(r.json.result, 'نتيجة');
});
test('ai: نص طويل => 413', async () => assert.equal((await call(createApp(cfg, mockFetch()), 'POST', '/ai/summarize', { headers: { authorization: 'Bearer good' }, body: { text: 'a'.repeat(30001) } })).status, 413));
test('ai: مهمة مجهولة => 404', async () => assert.equal((await call(createApp(cfg, mockFetch()), 'POST', '/ai/hack', { headers: { authorization: 'Bearer good' }, body: { text: 'x' } })).status, 404));
test('webhook: سر خاطئ => 401', async () => assert.equal((await call(createApp(cfg, mockFetch()), 'POST', '/webhooks/notification', { headers: { 'x-webhook-secret': 'bad' }, body: { record: { title: 't' } } })).status, 401));
test('webhook: بلا FCM مضبوط => 503 (لا ادعاء نجاح)', async () => {
  const r = await call(createApp(cfg, mockFetch()), 'POST', '/webhooks/notification', { headers: { 'x-webhook-secret': 'sec' }, body: { record: { title: 't', user_id: null } } });
  assert.equal(r.status, 503);
});
test('loadConfig يبلّغ عن المتغيرات الناقصة', () => assert.deepEqual(loadConfig({}).missing, ['SUPABASE_URL', 'SUPABASE_SERVICE_ROLE_KEY', 'GEMINI_API_KEY', 'WEBHOOK_SECRET']));
