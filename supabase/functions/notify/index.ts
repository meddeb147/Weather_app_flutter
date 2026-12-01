// Supabase Edge Function: sends a push notification when a care action happens.
//
// Hook it up with Database Webhooks (Dashboard > Database > Webhooks) for
// INSERT on public.gifts and public.sos, and INSERT and UPDATE on public.missions,
// pointing at this function. It reads push tokens with the service role key,
// which never leaves the server.
//
// Notification text is kept short and contains no health details: just who
// did something caring. Partners see the full context when they open the app.

import { createClient } from 'npm:@supabase/supabase-js@2';

type Row = Record<string, unknown>;
interface Payload {
  type: 'INSERT' | 'UPDATE' | 'DELETE';
  table: string;
  record: Row | null;
  old_record: Row | null;
}

const admin = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!);

const GIFT_TEXT: Record<string, string> = {
  hug: 'sent you a hug 🤗',
  tea: 'sent you a warm tea 🍵',
  flowers: 'sent you flowers 💐',
  chocolate: 'sent you chocolate 🍫',
};

async function name(id: string): Promise<string> {
  const { data } = await admin.from('profiles').select('display_name').eq('id', id).maybeSingle();
  return (data?.display_name as string | undefined)?.trim() || 'Someone';
}

async function tokensFor(ids: string[]): Promise<string[]> {
  if (ids.length === 0) return [];
  const { data } = await admin.from('push_tokens').select('token').in('user_id', ids);
  return (data ?? []).map((r) => r.token as string);
}

async function send(to: string[], title: string, body: string, data: Row) {
  if (to.length === 0) return;
  await fetch('https://exp.host/--/api/v2/push/send', {
    method: 'POST',
    headers: { 'content-type': 'application/json' },
    body: JSON.stringify(to.map((token) => ({ to: token, title, body, data, sound: 'default' }))),
  });
}

Deno.serve(async (req) => {
  // Only the database webhook may call this function.
  if (req.headers.get('authorization') !== `Bearer ${Deno.env.get('NOTIFY_SECRET')}`) {
    return new Response('forbidden', { status: 403 });
  }
  const p = (await req.json()) as Payload;
  const r = p.record ?? {};

  if (p.table === 'gifts' && p.type === 'INSERT') {
    const from = await name(r.sender as string);
    await send(await tokensFor([r.recipient as string]), 'Momo & Friends', `${from} ${GIFT_TEXT[r.kind as string] ?? 'sent you some love'}`, { screen: 'home' });
  }

  if (p.table === 'sos' && p.type === 'INSERT') {
    const sender = r.sender as string;
    const { data: links } = await admin.from('links').select('member').eq('owner', sender);
    const from = await name(sender);
    const body = r.kind === 'cramps' ? `${from}'s mascot needs a little help: cramps today 🫖` : `${from}'s mascot would love a hug 🤗`;
    await send(await tokensFor((links ?? []).map((l) => l.member as string)), 'SOS', body, { screen: 'partner' });
  }

  if (p.table === 'missions' && (p.type === 'INSERT' || p.type === 'UPDATE')) {
    const old = p.old_record ?? {};
    if (!old.done_at && r.done_at) {
      const from = await name(r.partner as string);
      await send(await tokensFor([r.owner as string]), 'Momo & Friends', `${from} finished today's mission. Send a ❤️?`, { screen: 'together' });
    }
    if (!old.confirmed_at && r.confirmed_at) {
      await send(await tokensFor([r.partner as string]), 'Momo & Friends', 'Mission confirmed with a ❤️', { screen: 'partner' });
    }
  }

  return new Response('ok');
});
