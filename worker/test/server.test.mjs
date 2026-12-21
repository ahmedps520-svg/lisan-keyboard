// Runs the server in Cloudflare's local runtime against transactions signed by a throwaway certificate chain
// that looks like Apple's, so signature checks, end dates, refunds and spending limits are all exercised.
import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { createPrivateKey, sign } from "node:crypto";
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { after, before, test } from "node:test";
import { unstable_startWorker } from "wrangler";
import { PRODUCTS, saudiDay } from "../src/passes.js";

const DAY = 86_400_000;
const COST = 100; // what the pretend translator charges for an ordinary message, in micro-dollars
let dir, worker, apple, impostor;

function makeChain(name) {
  const at = (f) => join(dir, `${name}-${f}`);
  const openssl = (...args) => execFileSync("openssl", args, { stdio: ["ignore", "pipe", "ignore"], env: { ...process.env, MSYS_NO_PATHCONV: "1" } });
  writeFileSync(at("ext"), "[ca]\nbasicConstraints=critical,CA:TRUE\n1.2.840.113635.100.6.2.1=ASN1:NULL\n[leaf]\nbasicConstraints=CA:FALSE\n1.2.840.113635.100.6.11.1=ASN1:NULL\n");
  for (const who of ["root", "mid", "leaf"]) openssl("ecparam", "-name", "prime256v1", "-genkey", "-noout", "-out", at(`${who}.key`));
  openssl("req", "-x509", "-new", "-key", at("root.key"), "-subj", `/CN=${name} root`, "-days", "30", "-out", at("root.pem"));
  for (const [who, by, section] of [["mid", "root", "ca"], ["leaf", "mid", "leaf"]]) {
    openssl("req", "-new", "-key", at(`${who}.key`), "-subj", `/CN=${name} ${who}`, "-out", at(`${who}.csr`));
    openssl("x509", "-req", "-in", at(`${who}.csr`), "-CA", at(`${by}.pem`), "-CAkey", at(`${by}.key`), "-CAcreateserial",
      "-days", "30", "-extfile", at("ext"), "-extensions", section, "-out", at(`${who}.pem`));
  }
  const der = (who) => readFileSync(at(`${who}.pem`), "utf8").replace(/-----[^-]+-----|\s/g, "");
  const key = createPrivateKey(readFileSync(at("leaf.key")));
  const x5c = [der("leaf"), der("mid"), der("root")];
  const b64 = (o) => Buffer.from(JSON.stringify(o)).toString("base64url");
  return {
    root: x5c[2],
    sign(payload) {
      const head = `${b64({ alg: "ES256", x5c })}.${b64(payload)}`;
      return `${head}.${sign("sha256", Buffer.from(head), { key, dsaEncoding: "ieee-p1363" }).toString("base64url")}`;
    },
  };
}

let nextId = 1;
function transaction(product, extra = {}) {
  const id = String(nextId++);
  const now = Date.now();
  return {
    transactionId: id, originalTransactionId: id, bundleId: "site.mamar.lisan", productId: `site.mamar.lisan.${product}`,
    purchaseDate: now - 1000, originalPurchaseDate: now - 1000, quantity: 1, signedDate: now, environment: "Production",
    type: product === "pass3d" ? "Non-Renewing Subscription" : "Auto-Renewable Subscription",
    inAppOwnershipType: "PURCHASED", ...(product === "pass3d" ? {} : { expiresDate: now + 30 * DAY }), ...extra,
  };
}

async function post(path, body, headers = { "x-lisan-key": "test-key" }) {
  const r = await worker.fetch(`http://lisan${path}`, { method: "POST", headers: { "content-type": "application/json", ...headers }, body: JSON.stringify(body), signal: AbortSignal.timeout(15_000) });
  return { status: r.status, ...(await r.json()) };
}
const say = (pass, text = "hello") => post("/translate", { pass, text, from: "English", to: "Arabic", tone: "casual" });
const notify = (txn, type) => post("/apple/notifications", {
  signedPayload: apple.sign({
    notificationType: type, notificationUUID: "u", version: "2.0", signedDate: Date.now(),
    data: { appAppleId: 6849566825, bundleId: "site.mamar.lisan", environment: txn.environment, signedTransactionInfo: apple.sign(txn) },
  }),
}, {});

before(async () => {
  dir = mkdtempSync(join(tmpdir(), "lisan-"));
  apple = makeChain("apple");
  impostor = makeChain("impostor");
  const text = (value) => ({ type: "plain_text", value });
  worker = await unstable_startWorker({
    config: "wrangler.toml", entrypoint: "test/worker.js",
    bindings: { TEST_ROOT: text(apple.root), CLIENT_KEY: text("test-key") },
    dev: { persist: false, logLevel: "error", server: { port: 0 }, inspector: false },
  });
  await worker.ready;
});
after(async () => {
  await worker?.dispose();
  rmSync(dir, { recursive: true, force: true });
});

test("translates for a real subscription and reports what was used", async () => {
  const r = await say(apple.sign(transaction("monthly")));
  assert.equal(r.status, 200);
  assert.equal(r.translation, "[Arabic] hello");
  assert.equal(r.pass.used, COST / 300_000);
  assert.equal(r.pass.daily, true);
});

test("refuses missing, forged, tampered, foreign and unknown purchases", async () => {
  const good = apple.sign(transaction("monthly"));
  const [h, p, s] = good.split(".");
  const richer = Buffer.from(JSON.stringify({ ...JSON.parse(Buffer.from(p, "base64url")), expiresDate: Date.now() + 999 * DAY })).toString("base64url");
  for (const pass of [undefined, "nonsense", impostor.sign(transaction("monthly")), `${h}.${richer}.${s}`,
    apple.sign(transaction("monthly", { bundleId: "com.other.app" })), apple.sign(transaction("lifetime"))]) {
    const r = await say(pass);
    assert.deepEqual([r.status, r.error], [402, "no_pass"]);
  }
});

test("needs the app key", async () => {
  const r = await post("/translate", { pass: apple.sign(transaction("monthly")) }, {});
  assert.equal(r.status, 401);
});

test("stops an ended subscription until Apple reports the renewal", async () => {
  const old = transaction("monthly", { purchaseDate: Date.now() - 31 * DAY, expiresDate: Date.now() - DAY });
  const pass = apple.sign(old);
  assert.equal((await say(pass)).error, "expired");
  const renewal = { ...transaction("monthly"), originalTransactionId: old.originalTransactionId };
  assert.equal((await notify(renewal, "DID_RENEW")).status, 200);
  assert.equal((await say(pass)).status, 200, "the phone still holds the old transaction");
});

test("stops a refunded subscription even if the phone keeps the old transaction", async () => {
  const txn = transaction("weekly");
  const pass = apple.sign(txn);
  assert.equal((await say(pass)).status, 200);
  await notify({ ...txn, signedDate: txn.signedDate + 5000, revocationDate: Date.now() - 1, revocationReason: 0 }, "REFUND");
  assert.equal((await say(pass)).error, "expired");
});

test("ignores notifications Apple didn't sign", async () => {
  const r = await post("/apple/notifications", { signedPayload: impostor.sign({ notificationType: "TEST" }) }, {});
  assert.equal(r.status, 401);
});

test("the 3-day pass has two cents in total, even with everything sent at once", async () => {
  const pass = apple.sign(transaction("pass3d"));
  const long = "cost=1500 ".padEnd(1200, "x"); // the server sets aside about 1,660 for a message this long
  const results = await Promise.all(Array.from({ length: 40 }, () => say(pass, long)));
  let served = results.filter((r) => r.status === 200).length;
  let last;
  while ((last = await say(pass, long)).status === 200) served++;
  assert.equal(last.error, "pass_used");
  assert.equal(served, 13, "13 x 0.15 cents is the most that fits in two cents, less the amount set aside");
});

test("the 3-day pass ends after three days", async () => {
  assert.equal((await say(apple.sign(transaction("pass3d", { purchaseDate: Date.now() - 3 * DAY - 1000 })))).error, "expired");
});

test("a subscription stops at thirty cents a day", async () => {
  const pass = apple.sign(transaction("monthly"));
  for (const used of [100_000, 200_000, 299_950]) {
    const r = await say(pass, used === 299_950 ? "cost=99950" : "cost=100000");
    assert.equal(r.pass.used, used / 300_000);
  }
  const r = await say(pass);
  assert.deepEqual([r.status, r.error, r.pass.daily], [402, "daily_limit", true]);
  assert.equal((await say(apple.sign(transaction("monthly")))).status, 200, "someone else's limit is their own");
});

test("a daily limit starts again at midnight in Saudi Arabia, and the 3-day allowance doesn't", () => {
  assert.equal(saudiDay(Date.parse("2026-12-21T20:59:00Z")), "2026-12-21");
  assert.equal(saudiDay(Date.parse("2026-12-21T21:00:00Z")), "2026-12-22");
  assert.equal(PRODUCTS["site.mamar.lisan.pass3d"].daily, false);
});

test("rejects text that is too long or empty without spending", async () => {
  const pass = apple.sign(transaction("monthly"));
  assert.equal((await say(pass, "x".repeat(2001))).status, 413);
  assert.equal((await say(pass, "  ")).status, 400);
  assert.equal((await post("/pass", { pass })).pass.used, 0);
});

test("free test purchases share one dollar a day between them", async () => {
  const tester = () => apple.sign(transaction("monthly", { environment: "Sandbox" }));
  for (let i = 0; i < 4; i++) assert.equal((await say(tester(), "cost=249990")).status, 200);
  const r = await say(tester());
  assert.deepEqual([r.status, r.error], [503, "testing_limit"]);
  assert.equal((await say(apple.sign(transaction("monthly")))).status, 200, "paying customers aren't affected");
});
