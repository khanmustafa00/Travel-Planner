// Supabase Edge Function: support_query
//
// Called by the app's Customer Support tab (lib/customer_support_screen.dart
// → SupabaseDB.submitSupportQuery in lib/supabase_service.dart):
//
//   Supabase.instance.client.functions.invoke('support_query',
//       body: {name, email, message, userId?})
//
// Response (the app checks `ok`):
//   200 {ok: true, id: "<uuid>", emailed: true|false}
//   4xx/5xx {ok: false, error: "<message shown to the traveler>"}
//
// 1. Validates the input (same rules as SupportValidate in the app and the
//    checks in supabase/support_queries.sql).
// 2. Saves it in public.support_queries with the service role (RLS bypassed).
//    Saved FIRST, so a query is never lost when the email fails.
// 3. Emails it to ADMIN_EMAIL through Resend (https://resend.com), with
//    Reply-To set to the traveler so the admin can answer directly, then
//    records email_sent / email_error on the row.
//
// Env / secrets (supabase secrets set …):
//   ADMIN_EMAIL         where queries are sent (required for email)
//   RESEND_API_KEY      Resend API key (required for email)
//   SUPPORT_FROM_EMAIL  sender, e.g. "Travel Planner <support@your-domain>"
//                       (optional; defaults to Resend's test sender, which
//                       only delivers to the Resend account owner's address)
//   SUPABASE_URL, SUPABASE_SERVICE_ROLE_KEY are provided by Supabase.

import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "npm:@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

// Same pattern as Validate.email in lib/glass_text_field.dart.
const EMAIL_RE = /^[\w.+-]+@[\w-]+\.[\w.-]+$/;

function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

function escapeHtml(s: string): string {
  return s
    .replaceAll("&", "&amp;")
    .replaceAll("<", "&lt;")
    .replaceAll(">", "&gt;")
    .replaceAll('"', "&quot;")
    .replaceAll("'", "&#39;");
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }
  if (req.method !== "POST") {
    return json({ ok: false, error: "Use POST" }, 405);
  }

  let payload: Record<string, unknown>;
  try {
    payload = await req.json();
  } catch {
    return json({ ok: false, error: "Invalid JSON body" }, 400);
  }

  const name = String(payload.name ?? "").trim();
  const email = String(payload.email ?? "").trim();
  const message = String(payload.message ?? "").trim();

  if (!name || name.length > 200) {
    return json({ ok: false, error: "Name is required" }, 400);
  }
  if (email.length > 320 || !EMAIL_RE.test(email)) {
    return json({ ok: false, error: "Enter a valid email address" }, 400);
  }
  if (!message || message.length > 5000) {
    return json(
      { ok: false, error: "Please describe your query (max 5000 characters)" },
      400,
    );
  }

  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!supabaseUrl || !serviceKey) {
    console.error("SUPABASE_URL / SUPABASE_SERVICE_ROLE_KEY missing");
    return json({ ok: false, error: "Support service is not configured." }, 500);
  }
  const admin = createClient(supabaseUrl, serviceKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });

  // The signed-in user comes from their JWT, never from the body
  // (payload.userId is ignored). Anonymous / anon-key calls → null.
  let userId: string | null = null;
  const token = (req.headers.get("Authorization") ?? "")
    .replace(/^Bearer\s+/i, "");
  if (token) {
    try {
      const { data } = await admin.auth.getUser(token);
      userId = data.user?.id ?? null;
    } catch {
      userId = null;
    }
  }

  // 1) Save first, so the query survives an email failure.
  const { data: row, error: insertError } = await admin
    .from("support_queries")
    .insert({ user_id: userId, name, email, message })
    .select("id")
    .single();
  if (insertError || !row) {
    console.error("support_queries insert failed", insertError);
    return json(
      { ok: false, error: "Could not save your query. Please try again." },
      500,
    );
  }

  // 2) Email the admin. A failure here is recorded; the query is still safe.
  const adminEmail = Deno.env.get("ADMIN_EMAIL");
  const resendKey = Deno.env.get("RESEND_API_KEY");
  const from = Deno.env.get("SUPPORT_FROM_EMAIL") ??
    "Travel Planner Support <onboarding@resend.dev>";

  let emailed = false;
  let emailError: string | null = null;
  if (!adminEmail || !resendKey) {
    emailError = "ADMIN_EMAIL or RESEND_API_KEY is not set";
  } else {
    try {
      const res = await fetch("https://api.resend.com/emails", {
        method: "POST",
        headers: {
          Authorization: `Bearer ${resendKey}`,
          "Content-Type": "application/json",
        },
        body: JSON.stringify({
          from,
          to: [adminEmail],
          reply_to: email,
          subject: `Support query from ${name}`,
          text:
            `Name: ${name}\nEmail: ${email}\nQuery id: ${row.id}\n\n${message}`,
          html: `<p><b>Name:</b> ${escapeHtml(name)}<br>` +
            `<b>Email:</b> ${escapeHtml(email)}<br>` +
            `<b>Query id:</b> ${row.id}</p>` +
            `<p style="white-space:pre-wrap">${escapeHtml(message)}</p>`,
        }),
      });
      emailed = res.ok;
      if (!res.ok) emailError = `Resend ${res.status}: ${await res.text()}`;
    } catch (e) {
      emailError = String(e);
    }
  }
  if (emailError) console.error("support email failed", emailError);

  // 3) Record the email outcome on the row (best effort).
  const { error: updateError } = await admin
    .from("support_queries")
    .update({ email_sent: emailed, email_error: emailError })
    .eq("id", row.id);
  if (updateError) console.error("support_queries update failed", updateError);

  return json({ ok: true, id: row.id, emailed });
});
