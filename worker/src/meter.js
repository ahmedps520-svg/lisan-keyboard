// One meter per purchase: remembers when it ends and how much AI it has used.
// A Durable Object handles one request at a time per purchase, so parallel requests can't slip past a limit.
import { DurableObject } from "cloudflare:workers";
import { PRODUCTS, saudiDay } from "./passes.js";

const isNewer = (a, b) =>
  !b || a.purchasedAt > b.purchasedAt || (a.purchasedAt === b.purchasedAt && a.signedAt > b.signedAt);

export class Meter extends DurableObject {
  /** Keeps the newest thing Apple has said about this purchase (a renewal, a refund). */
  async learn(claim) {
    const known = await this.ctx.storage.get("claim");
    if (!isNewer(claim, known)) return known;
    await this.ctx.storage.put("claim", claim);
    return claim;
  }

  async #spent(period) {
    const saved = await this.ctx.storage.get("spent");
    return saved?.period === period ? saved.micros : 0;
  }

  #describe(claim, micros) {
    const { limit, daily } = PRODUCTS[claim.productId];
    return { product: claim.productId, endsAt: claim.endsAt, daily, used: Math.min(1, micros / limit) };
  }

  /** Sets aside the most a translation could cost before it runs; `settle` corrects it afterwards. */
  async reserve(claim, micros, now = Date.now()) {
    const current = await this.learn(claim);
    const { limit, daily } = PRODUCTS[current.productId];
    const period = daily ? saudiDay(now) : current.transactionId;
    const spent = await this.#spent(period);
    if (now >= current.endsAt) return { ok: false, reason: "expired", pass: this.#describe(current, spent) };
    if (micros > 0 && spent + micros > limit) {
      return { ok: false, reason: daily ? "daily_limit" : "pass_used", pass: this.#describe(current, limit) };
    }
    if (micros > 0) await this.ctx.storage.put("spent", { period, micros: spent + micros });
    return { ok: true, period, pass: this.#describe(current, spent) };
  }

  /** The shared allowance for sandbox purchases. */
  async reserveShared(limit, micros, now = Date.now()) {
    const period = saudiDay(now);
    const spent = await this.#spent(period);
    if (spent + micros > limit) return { ok: false };
    await this.ctx.storage.put("spent", { period, micros: spent + micros });
    return { ok: true, period };
  }

  async settle(period, reserved, actual) {
    const saved = await this.ctx.storage.get("spent");
    if (saved?.period !== period) return;
    const micros = Math.max(0, saved.micros - reserved + actual);
    await this.ctx.storage.put("spent", { period, micros });
    const claim = await this.ctx.storage.get("claim");
    return claim ? this.#describe(claim, micros) : undefined;
  }
}
