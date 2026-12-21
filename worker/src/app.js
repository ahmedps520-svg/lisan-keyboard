// The Lisan server's routes.
//   POST /translate            { pass, text, from, to, toHint, tone } -> { translation, pass }
//   POST /pass                 { pass } -> { pass }   how much of a purchase is left, without using any
//   POST /apple/notifications  Apple tells us about renewals and refunds
// `pass` in a request is the transaction Apple signed. Message text is never stored or logged.
import { makeVerifier, SANDBOX_DAILY_LIMIT } from "./passes.js";
import { TONES, translate, worstCase } from "./translate.js";

const MAX_TEXT = 2000;

function json(body, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "content-type": "application/json; charset=utf-8", "cache-control": "no-store" },
  });
}

function readJob(body) {
  const str = (v, max) => (typeof v === "string" ? v.slice(0, max) : "");
  return {
    text: typeof body.text === "string" ? body.text : "",
    from: str(body.from, 60),
    to: str(body.to, 60),
    toHint: str(body.toHint, 200),
    tone: typeof body.tone === "string" && Object.hasOwn(TONES, body.tone) ? body.tone : "natural",
  };
}

export function makeApp({ rootCertificate, runTranslation = translate }) {
  const verifier = makeVerifier(rootCertificate);
  const meterFor = (env, name) => env.METER.get(env.METER.idFromName(name));

  async function notifications(body, env) {
    let claim;
    try {
      claim = await verifier.notificationClaim(body.signedPayload);
    } catch {
      return json({ error: "bad_signature" }, 401);
    }
    if (claim) await meterFor(env, claim.meter).learn(claim);
    return json({ ok: true });
  }

  async function translation(body, env) {
    const claim = await verifier.claim(body.pass);
    if (!claim) return json({ error: "no_pass" }, 402);

    const { success } = await env.RATE_LIMITER.limit({ key: claim.meter });
    if (!success) return json({ error: "rate_limited" }, 429);

    const job = readJob(body);
    if (!job.text.trim() || !job.from || !job.to) return json({ error: "missing_fields" }, 400);
    if (job.text.length > MAX_TEXT) return json({ error: "too_long" }, 413);

    const reserved = worstCase(job, env);
    const meter = meterFor(env, claim.meter);
    const held = await meter.reserve(claim, reserved);
    if (!held.ok) return json({ error: held.reason, pass: held.pass }, 402);

    const shared = claim.sandbox ? meterFor(env, "sandbox") : null;
    const sharedHeld = await shared?.reserveShared(SANDBOX_DAILY_LIMIT, reserved);
    if (sharedHeld && !sharedHeld.ok) {
      await meter.settle(held.period, reserved, 0);
      return json({ error: "testing_limit" }, 503);
    }

    let result;
    try {
      result = await runTranslation(job, env);
    } catch {
      result = { error: "server", status: 500, micros: 0 };
    }
    await shared?.settle(sharedHeld.period, reserved, result.micros);
    const pass = (await meter.settle(held.period, reserved, result.micros)) ?? held.pass;
    if (result.error) return json({ error: result.error, pass }, result.status);
    return json({ translation: result.translation, pass });
  }

  async function status(body, env) {
    const claim = await verifier.claim(body.pass);
    if (!claim) return json({ error: "no_pass" }, 402);
    const { ok, reason, pass } = await meterFor(env, claim.meter).reserve(claim, 0);
    return ok ? json({ pass }) : json({ error: reason, pass }, 402);
  }

  const routes = { "/translate": translation, "/pass": status, "/apple/notifications": notifications };

  return {
    async fetch(request, env, ctx) {
      const { pathname } = new URL(request.url);
      if (request.method === "GET" && pathname === "/health") return json({ ok: true, model: env.MODEL });

      const route = request.method === "POST" && Object.hasOwn(routes, pathname) ? routes[pathname] : null;
      if (!route) return json({ error: "not_found" }, 404);
      // Keeps casual traffic out. Apple's notifications carry Apple's own signature instead.
      if (route !== notifications && env.CLIENT_KEY && request.headers.get("x-lisan-key") !== env.CLIENT_KEY) {
        return json({ error: "unauthorized" }, 401);
      }
      let body;
      try {
        body = await request.json();
      } catch {
        body = null;
      }
      if (!body || typeof body !== "object") return json({ error: "bad_json" }, 400);
      // The keyboard drops a request as soon as the next word is typed. Finish anyway, so its real cost is recorded.
      const work = route(body, env);
      ctx.waitUntil(work);
      return work;
    },
  };
}
