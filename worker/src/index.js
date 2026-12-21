// Lisan translation server: a Cloudflare Worker that keeps the Anthropic API key off the phone,
// checks that the person has paid, and stops each purchase at its spending limit.
import { makeApp } from "./app.js";
import { APPLE_ROOT_G3 } from "./passes.js";

export { Meter } from "./meter.js";
export default makeApp({ rootCertificate: APPLE_ROOT_G3 });
