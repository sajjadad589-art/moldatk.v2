import assert from 'node:assert/strict';
import fs from 'node:fs';
import crypto from 'node:crypto';
import { createClient } from '@supabase/supabase-js';
import { PGlite } from '@electric-sql/pglite';

const read = path => fs.readFileSync(path, 'utf8');

const main = read('src/main.tsx');
const receipt = read('src/components/InvoiceReceiptModal.tsx');
const portal = read('src/components/SubscriberPortalPage.tsx');
const sunmi = read('android/app/src/main/java/com/mwaldatk/app/SunmiPrinterPlugin.java');
const migration = read('supabase/migrations/20260919110000_subscriber_portal_qr.sql');
const vercel = read('vercel.json');

assert.match(main, /\/s\\\/\(\[0-9a-fA-F-\]\{36\}\)/, 'subscriber QR route is missing');
assert.ok(vercel.includes('"source": "/s/:path*"'), 'subscriber QR deep-link rewrite is missing');
assert.match(receipt, /ensureSubscriberPortalLink/, 'receipt must request a secure portal token');
assert.match(receipt, /portalQrDataUrl/, 'browser receipt QR is missing');
assert.match(receipt, /generatorId\?: string \| null/, 'receipt must be scoped to generator id');
assert.match(sunmi, /MOLDATK_NATIVE_SUBSCRIBER_QR_V2/, 'SUNMI QR/template rendering is missing');
assert.match(sunmi, /decodeQrDataUrl/, 'SUNMI QR decoder is missing');
assert.match(portal, /get_public_subscriber_account/, 'portal must use the public allowlisted RPC');
assert.doesNotMatch(portal, /subscriber\?\.phone|subscriber\?\.address|subscriber\?\.notes/, 'portal UI must not expose private subscriber fields');

assert.match(migration, /revoke all on table public\.subscriber_portal_tokens from public, anon, authenticated/i);
assert.match(migration, /grant execute on function public\.get_public_subscriber_account\(uuid\) to anon, authenticated, service_role/i);
assert.match(migration, /collector_has_permission\(p_generator_id, 'canPrintReceipts'\)/);
assert.doesNotMatch(migration, /'phone'\s*,\s*v_sub\.phone/i, 'public RPC must not return phone');
assert.doesNotMatch(migration, /'address'\s*,\s*v_sub\.address/i, 'public RPC must not return address');
assert.doesNotMatch(migration, /'notes'\s*,\s*v_sub\.notes/i, 'public RPC must not return notes');

const unknownAccount = { ok: false, reason: 'not_found' };
const unknownToken = crypto.randomUUID();
if (process.argv.includes('--live')) {
  const url = process.env.VITE_SUPABASE_URL;
  const key = process.env.VITE_SUPABASE_PUBLISHABLE_KEY;
  assert.ok(url && key, 'Live portal verification requires the deployment URL and publishable key');
  const client = createClient(url, key, { auth: { persistSession: false, autoRefreshToken: false } });
  const { data, error } = await client.rpc('get_public_subscriber_account', { p_token: unknownToken });
  assert.ifError(error);
  assert.deepEqual(data, unknownAccount);
  console.log('Live subscriber portal regression: PASS.');
} else {
  const db = new PGlite();
  try {
    await db.exec(`
      create role anon;
      create role authenticated;
      create role service_role;
      create table generator_subscribers (
        generator_id uuid, id text, full_name text, code text, line_name text, amperes int,
        ampere_discount int, payment_status text, last_payment_date date, amount_due int, amount_paid int,
        phone text, address text, notes text, primary key (generator_id, id)
      );
      create table generator_settings (generator_id uuid, specs jsonb);
      create table generator_invoices (
        generator_id uuid, subscriber_id text, month_id text, month_name_ar text, issue_date date,
        payment_date date, amperes int, total_amount int, paid_amount int, remaining_amount int,
        status text, receipt_number text, updated_at timestamptz, created_at timestamptz
      );
      create table generator_payments (
        generator_id uuid, subscriber_id text, received_at timestamptz, amount int,
        receipt_number text, created_at timestamptz
      );
    `);
    await db.exec(migration);
    const generator = crypto.randomUUID();
    const secondGenerator = crypto.randomUUID();
    const knownToken = crypto.randomUUID();
    await db.query(`
      insert into generator_subscribers (generator_id, id, full_name, phone, address, notes)
      values ($1, 'same-id', 'Fixture account', 'private phone', 'private address', 'private notes'),
             ($2, 'same-id', 'Other fixture account', null, null, null)
    `, [generator, secondGenerator]);
    await db.query(`
      insert into subscriber_portal_tokens (generator_id, subscriber_id, token)
      values ($1, 'same-id', $2)
    `, [generator, knownToken]);
    await db.exec('set role anon');
    const lookup = async token => {
      const { rows } = await db.query('select get_public_subscriber_account($1::uuid) as account', [token]);
      return rows[0].account;
    };
    assert.deepEqual(await lookup(unknownToken), unknownAccount);
    const account = await lookup(knownToken);
    assert.equal(account.ok, true);
    assert.equal(account.subscriber.name, 'Fixture account');
    assert.deepEqual(Object.keys(account.subscriber).sort(),
      ['ampereDiscount', 'amperes', 'code', 'lastPaymentDate', 'lineName', 'name', 'paymentStatus']);
    await assert.rejects(db.query('select token from subscriber_portal_tokens'), { code: '42501' });
    await db.exec('reset role; update subscriber_portal_tokens set is_active = false; set role anon;');
    assert.deepEqual(await lookup(knownToken), unknownAccount);
  } finally {
    await db.close();
  }
  console.log('Isolated subscriber portal regression: PASS (anonymous access, token scope and sanitized response).');
}
