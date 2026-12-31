// Creates a login for a store employee, or sets a new password for one this store created.
// The caller must be the store owner or hold the settings permission: every store call below runs as the caller.
import { createClient } from "npm:@supabase/supabase-js@2";
const H = { "access-control-allow-origin": "*", "access-control-allow-headers": "authorization, apikey, content-type", "content-type": "application/json" };
const out = (o: unknown, s = 200) => new Response(JSON.stringify(o), { status: s, headers: H });
Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: H });
  try {
    const url = Deno.env.get("SUPABASE_URL")!, auth = req.headers.get("authorization") ?? "", b = await req.json();
    const me = createClient(url, Deno.env.get("SUPABASE_ANON_KEY")!, { global: { headers: { Authorization: auth } }, auth: { persistSession: false } });
    const list = await me.rpc("kc_users", { p_store: b.store });
    if (list.error || !Array.isArray(list.data)) return out({ error: "not_allowed" }, 403);
    const admin = createClient(url, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, { auth: { persistSession: false } });
    const pw = String(b.password ?? "");
    if (b.op === "password") {
      const u = list.data.find((x: { id: string }) => x.id === b.user);
      if (!u || !u.made || u.role === "owner") return out({ error: "not_allowed" }, 403);
      if (pw.length < 8) return out({ error: "weak_password" }, 400);
      const r = await admin.auth.admin.updateUserById(u.id, { password: pw });
      return r.error ? out({ error: r.error.code ?? "failed" }, 400) : out({ ok: true });
    }
    if (b.op === "create") {
      const email = String(b.email ?? "").trim().toLowerCase();
      if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) return out({ error: "bad_email" }, 400);
      if (list.data.some((x: { email: string }) => x.email?.toLowerCase() === email)) return out({ error: "exists" }, 400);
      const f = await admin.rpc("kc_uid", { p_email: email });
      if (f.error) return out({ error: "failed" }, 500);
      let id = f.data as string | null; const existed = !!id;
      if (!id) {
        if (pw.length < 8) return out({ error: "weak_password" }, 400);
        const r = await admin.auth.admin.createUser({ email, password: pw, email_confirm: true, app_metadata: { kc_store: b.store } });
        if (r.error || !r.data.user) return out({ error: r.error?.code ?? "failed" }, 400);
        id = r.data.user.id;
      }
      const s = await me.rpc("kc_user_save", { p_store: b.store, p_user: id, p_name: String(b.name ?? ""), p_perms: b.perms ?? {}, p_active: true });
      if (s.error) { if (!existed) await admin.auth.admin.deleteUser(id); return out({ error: "failed" }, 400); }
      return out({ ok: true, existed });
    }
    return out({ error: "bad_request" }, 400);
  } catch { return out({ error: "failed" }, 500); }
});
