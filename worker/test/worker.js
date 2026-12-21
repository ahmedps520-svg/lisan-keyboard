// The real server with a test certificate authority and a pretend translator (no AI cost).
import { env } from "cloudflare:workers";
import { makeApp } from "../src/app.js";

export { Meter } from "../src/meter.js";
export default makeApp({
  rootCertificate: env.TEST_ROOT,
  // A message that starts with "cost=N" costs N micro-dollars; anything else costs 100.
  runTranslation: async (job) => ({ translation: `[${job.to}] ${job.text}`, micros: Number(/^cost=(\d+)/.exec(job.text)?.[1] ?? 100) }),
});
