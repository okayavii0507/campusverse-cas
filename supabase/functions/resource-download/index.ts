import { createClient } from "https://esm.sh/@supabase/supabase-js@2";
const corsHeaders = { "Access-Control-Allow-Origin": "*", "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type", "Access-Control-Allow-Methods": "POST, OPTIONS" };
Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return new Response(JSON.stringify({ error: "Method not allowed" }), { status: 405, headers: { ...corsHeaders, "Content-Type": "application/json" } });
  try {
    const { resource_id } = await req.json();
    if (typeof resource_id !== "string" || !/^[0-9a-f-]{36}$/i.test(resource_id)) throw new Error("A valid resource_id is required.");
    const url = Deno.env.get("SUPABASE_URL")!;
    const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
    const admin = createClient(url, serviceKey, { auth: { persistSession: false, autoRefreshToken: false } });
    // Respect the "Downloads" switch in Admin → Traffic & controls (this function bypasses row-level security).
    const { data: ctl } = await admin.from("site_settings").select("value").eq("key", "controls").maybeSingle();
    if (ctl?.value?.downloads === false) return new Response(JSON.stringify({ error: "Downloads are paused." }), { status: 403, headers: { ...corsHeaders, "Content-Type": "application/json" } });
    const { data: resource, error } = await admin.from("resources").select("id,status,storage_path").eq("id", resource_id).maybeSingle();
    if (error) throw error;
    if (!resource || resource.status !== "published" || !resource.storage_path) return new Response(JSON.stringify({ error: "Resource is unavailable." }), { status: 404, headers: { ...corsHeaders, "Content-Type": "application/json" } });
    const { data: signed, error: signError } = await admin.storage.from("campus-resources").createSignedUrl(resource.storage_path, 60);
    if (signError) throw signError;
    return new Response(JSON.stringify({ signed_url: signed.signedUrl, expires_in: 60 }), { headers: { ...corsHeaders, "Content-Type": "application/json" } });
  } catch (error) {
    return new Response(JSON.stringify({ error: error instanceof Error ? error.message : "Unexpected error" }), { status: 400, headers: { ...corsHeaders, "Content-Type": "application/json" } });
  }
});
