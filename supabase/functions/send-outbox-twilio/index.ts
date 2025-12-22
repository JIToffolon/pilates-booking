// @ts-nocheck
import { createClient } from "npm:@supabase/supabase-js@2";

const json = (body: unknown, status = 200) =>
    new Response(JSON.stringify(body), {
        status,
        headers: { "content-type": "application/json" },
    });

function sanitizeVar(v: unknown) {
    return String(v ?? "").replace(/\r?\n|\r/g, " ").trim();
}

function formatARDateTime(input: unknown) {
  const raw = sanitizeVar(input);

  const d = new Date(raw);
  if (Number.isNaN(d.getTime())) return raw;

  // 22/12 13:00 hs (Argentina)
  const fmt = new Intl.DateTimeFormat("es-AR", {
    timeZone: "America/Argentina/Buenos_Aires",
    day: "2-digit",
    month: "2-digit",
    hour: "2-digit",
    minute: "2-digit",
    hour12: false,
  });

  const parts = fmt.formatToParts(d);
  const get = (type: string) => parts.find(p => p.type === type)?.value ?? "";

  return `${get("day")}/${get("month")} ${get("hour")}:${get("minute")} hs`.trim();
}


Deno.serve(async (req) => {
    try {
        const CRON_SECRET = Deno.env.get("CRON_SECRET");
        const auth = req.headers.get("authorization") ?? "";
        if (!CRON_SECRET || auth !== `Bearer ${CRON_SECRET}`) {
            return json({ error: "unauthorized" }, 401);
        }

        const SB_URL = Deno.env.get("SB_URL");
        const SB_SERVICE_ROLE_KEY = Deno.env.get("SB_SERVICE_ROLE_KEY");
        if (!SB_URL || !SB_SERVICE_ROLE_KEY) {
            return json({ error: "Missing SB_URL or SB_SERVICE_ROLE_KEY" }, 500);
        }

        const sb = createClient(SB_URL, SB_SERVICE_ROLE_KEY);

        const limit = 25;


        // Twilio envs (no usamos "!" para poder dar errores claros)
        const TWILIO_ACCOUNT_SID = Deno.env.get("TWILIO_ACCOUNT_SID");
        const TWILIO_AUTH_TOKEN = Deno.env.get("TWILIO_AUTH_TOKEN");
        const MSG_SERVICE_SID = Deno.env.get("TWILIO_MESSAGING_SERVICE_SID");
        const WHATSAPP_FROM = Deno.env.get("TWILIO_WHATSAPP_FROM");

        const CSID_CONFIRMED = Deno.env.get("TWILIO_CONTENT_SID_SESSION_CONFIRMED");
        const CSID_CANCELLED = Deno.env.get("TWILIO_CONTENT_SID_SESSION_CANCELLED");

        // Validaciones claras (si no seteaste Twilio todavía, querés ver este error)
        if (!TWILIO_ACCOUNT_SID || !TWILIO_AUTH_TOKEN) {
            throw new Error("Missing TWILIO_ACCOUNT_SID or TWILIO_AUTH_TOKEN");
        }
        if (!MSG_SERVICE_SID && !WHATSAPP_FROM) {
            throw new Error("Missing TWILIO_MESSAGING_SERVICE_SID or TWILIO_WHATSAPP_FROM");
        }

        const { data: rows, error } = await sb.rpc("claim_outbox_twilio", { p_limit: limit });
        if (error) return json({ error: error.message }, 500);

        const basic = btoa(`${TWILIO_ACCOUNT_SID}:${TWILIO_AUTH_TOKEN}`);
        const url = `https://api.twilio.com/2010-04-01/Accounts/${TWILIO_ACCOUNT_SID}/Messages.json`;

        const CSID_MAP: Record<string, string | undefined> = {
            session_confirmed: CSID_CONFIRMED,
            session_cancelled: CSID_CANCELLED,
        };

        const results: any[] = [];

        for (const n of rows ?? []) {
            try {
                const templateName = String(n.template_name ?? "").trim();
                const contentSid = CSID_MAP[templateName];

                if (!contentSid) {
                    if (templateName in CSID_MAP) {
                        throw new Error(`Missing ContentSid env for template_name: ${templateName}`);
                    }
                    throw new Error(`Unknown template_name: ${templateName}`);
                }

                const { data: p, error: pErr } = await sb
                    .from("profiles")
                    .select("phone_e164, full_name")
                    .eq("id", n.recipient_user_id)
                    .maybeSingle();

                if (pErr) throw new Error(`profile lookup failed: ${pErr.message}`);
                const phone = p?.phone_e164;
                if (!phone) throw new Error("missing recipient phone_e164 on profile");

                const to = `whatsapp:${phone}`;

                await sb.from("notifications_outbox")
                    .update({ recipient_phone_e164: phone })
                    .eq("id", n.id);

                const tv = n.template_vars ?? {};
                const contentVarsObj: Record<string, string> = {
                    "1": sanitizeVar(tv.recipient_full_name),
                    "2": sanitizeVar(tv.session_title),
                    "3": formatARDateTime(tv.starts_at),
                    "4": sanitizeVar(tv.new_status),
                };

                const form = new URLSearchParams();
                form.set("To", to);

                if (MSG_SERVICE_SID) form.set("MessagingServiceSid", MSG_SERVICE_SID);
                else form.set("From", WHATSAPP_FROM!);

                form.set("ContentSid", contentSid);
                form.set("ContentVariables", JSON.stringify(contentVarsObj));

                const resp = await fetch(url, {
                    method: "POST",
                    headers: {
                        authorization: `Basic ${basic}`,
                        "content-type": "application/x-www-form-urlencoded",
                    },
                    body: form.toString(),
                });

                const payload = await resp.json();
                if (!resp.ok) throw new Error(payload?.message ?? resp.statusText);

                await sb.rpc("mark_outbox_sent", {
                    p_id: n.id,
                    p_provider_message_id: payload?.sid ?? "no-sid",
                });

                results.push({ id: n.id, status: "sent", sid: payload?.sid ?? null });
            } catch (e) {
                await sb.rpc("mark_outbox_failed", { p_id: n.id, p_error: (e as Error).message });
                results.push({ id: n.id, status: "failed" });
            }
        }

        return json({ processed: results.length, results });
    } catch (e) {
        return json({ error: (e as Error).message }, 500);
    }
});
