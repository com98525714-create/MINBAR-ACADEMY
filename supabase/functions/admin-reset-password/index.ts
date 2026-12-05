import { createClient } from "npm:@supabase/supabase-js@2";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const reply = (status: number, body: Record<string, unknown>) =>
  new Response(JSON.stringify(body), { status, headers: { ...cors, "Content-Type": "application/json" } });

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return reply(405, { error: "Method not allowed" });
  try {
    const url = Deno.env.get("SUPABASE_URL");
    const anonKey = Deno.env.get("SUPABASE_ANON_KEY");
    const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
    if (!url || !anonKey || !serviceKey) return reply(500, { error: "Server environment is not configured" });
    const authHeader = req.headers.get("Authorization");
    if (!authHeader?.startsWith("Bearer ")) return reply(401, { error: "Unauthorized" });
    const token = authHeader.slice(7);
    const userClient = createClient(url, anonKey, { global: { headers: { Authorization: `Bearer ${token}` } }, auth: { persistSession: false } });
    const { data: { user }, error: userError } = await userClient.auth.getUser();
    if (userError || !user) return reply(401, { error: "Invalid session" });
    const admin = createClient(url, serviceKey, { auth: { persistSession: false } });
    const { data: actor, error: actorError } = await admin.from("profiles").select("role").eq("id", user.id).maybeSingle();
    if (actorError || actor?.role !== "teacher") return reply(403, { error: "Teacher permission required" });
    const body = await req.json();
    const email = String(body.email || "").trim().toLowerCase();
    const password = String(body.password || "");
    if (!email || !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) return reply(400, { error: "Enter a valid student email" });
    if (password.length < 8) return reply(400, { error: "Password must be at least 8 characters" });
    let target: { id: string } | null = null;
    for (let page = 1; page <= 20 && !target; page++) {
      const { data, error } = await admin.auth.admin.listUsers({ page, perPage: 1000 });
      if (error) return reply(500, { error: "Could not search users" });
      const found = data.users.find((u) => (u.email || "").toLowerCase() === email);
      if (found) target = { id: found.id };
      if (data.users.length < 1000) break;
    }
    if (!target) return reply(404, { error: "No account found for this email" });
    const { data: targetProfile, error: profileError } = await admin.from("profiles").select("role").eq("id", target.id).maybeSingle();
    if (profileError) return reply(500, { error: "Could not verify target account" });
    if (targetProfile?.role !== "student") return reply(403, { error: "Only student accounts can be reset from this panel" });
    const { error: updateError } = await admin.auth.admin.updateUserById(target.id, { password });
    if (updateError) return reply(400, { error: updateError.message });
    return reply(200, { message: "تم تعيين كلمة مرور الطالب بنجاح. سلّمه كلمة المرور الجديدة بطريقة آمنة." });
  } catch (_error) {
    return reply(500, { error: "Unexpected server error" });
  }
});
