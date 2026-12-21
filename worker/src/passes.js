// What each purchase gives, and proof that a purchase is real.
// The app sends the transaction Apple signed on the phone; nothing the phone says is trusted without that signature.

export const BUNDLE_ID = "site.mamar.lisan";
export const APP_APPLE_ID = 6849566825;

// Apple Root CA - G3 (public certificate, https://www.apple.com/certificateauthority/).
export const APPLE_ROOT_G3 =
  "MIICQzCCAcmgAwIBAgIILcX8iNLFS5UwCgYIKoZIzj0EAwMwZzEbMBkGA1UEAwwSQXBwbGUgUm9vdCBDQSAtIEczMSYwJAYDVQQLDB1BcHBsZSBDZXJ0aWZpY2F0aW9uIEF1dGhvcml0eTETMBEGA1UECgwKQXBwbGUgSW5jLjELMAkGA1UEBhMCVVMwHhcNMTQwNDMwMTgxOTA2WhcNMzkwNDMwMTgxOTA2WjBnMRswGQYDVQQDDBJBcHBsZSBSb290IENBIC0gRzMxJjAkBgNVBAsMHUFwcGxlIENlcnRpZmljYXRpb24gQXV0aG9yaXR5MRMwEQYDVQQKDApBcHBsZSBJbmMuMQswCQYDVQQGEwJVUzB2MBAGByqGSM49AgEGBSuBBAAiA2IABJjpLz1AcqTtkyJygRMc3RCV8cWjTnHcFBbZDuWmBSp3ZHtfTjjTuxxEtX/1H7YyYl3J6YRbTzBPEVoA/VhYDKX1DyxNB0cTddqXl5dvMVztK517IDvYuVTZXpmkOlEKMaNCMEAwHQYDVR0OBBYEFLuw3qFYM4iapIqZ3r6966/ayySrMA8GA1UdEwEB/wQFMAMBAf8wDgYDVR0PAQH/BAQDAgEGMAoGCCqGSM49BAMDA2gAMGUCMQCD6cHEFl4aXTQY2e3v9GwOAEZLuN+yRhHFD/3meoyhpmvOwgPUnPWTxnS4at+qIxUCMG1mihDK1A3UT82NQz60imOlM27jbdoXt2QfyFMm+YhidDkLF1vLUagM6BgD56KyKA==";

const DAY_MS = 24 * 60 * 60 * 1000;

// Limits are in micro-dollars of AI cost: 1,000,000 = US$1.
export const PRODUCTS = {
  "site.mamar.lisan.monthly": { limit: 300_000, daily: true },
  "site.mamar.lisan.weekly": { limit: 300_000, daily: true },
  // Three days from purchase, with one small allowance for the whole three days.
  "site.mamar.lisan.pass3d": { limit: 20_000, daily: false, lastsMs: 3 * DAY_MS },
};

// TestFlight and App Review purchases are free (Apple's sandbox), so together they share one daily allowance.
export const SANDBOX_DAILY_LIMIT = 1_000_000;

/** The day in Saudi Arabia (UTC+3, no daylight saving); daily limits reset at midnight there. */
export function saudiDay(nowMs) {
  return new Date(nowMs + 3 * 60 * 60 * 1000).toISOString().slice(0, 10);
}

/** Reduces an Apple transaction to what the meter needs. Returns null for products we don't sell. */
export function toClaim(txn) {
  const product = PRODUCTS[txn.productId];
  if (!product) return null;
  const ends = product.lastsMs ? txn.purchaseDate + product.lastsMs : txn.expiresDate;
  if (!ends) return null;
  return {
    meter: `${txn.environment}:${txn.originalTransactionId}`,
    sandbox: txn.environment !== "Production",
    productId: txn.productId,
    transactionId: txn.transactionId,
    purchasedAt: txn.purchaseDate,
    signedAt: txn.signedDate,
    // A refunded or revoked purchase ends when Apple revoked it.
    endsAt: txn.revocationDate ? Math.min(txn.revocationDate, ends) : ends,
  };
}

export function makeVerifier(rootCertificate) {
  let verifiers;
  // Loaded on first use: Apple's library makes random numbers as it loads, which Workers only allow inside a request.
  async function load() {
    const { Environment, SignedDataVerifier } = await import("@apple/app-store-server-library");
    const roots = [Buffer.from(rootCertificate, "base64")];
    return [
      new SignedDataVerifier(roots, false, Environment.PRODUCTION, BUNDLE_ID, APP_APPLE_ID),
      new SignedDataVerifier(roots, false, Environment.SANDBOX, BUNDLE_ID),
    ];
  }

  // Checking a certificate chain is slow and the phone sends the same transaction with every request.
  const verified = new Map();

  async function first(method, signed) {
    verifiers ??= await load();
    let failure;
    for (const verifier of verifiers) {
      try {
        return await verifier[method](signed);
      } catch (error) {
        failure = error;
      }
    }
    throw failure;
  }

  return {
    /** The claim behind a signed transaction, or null if it isn't a real Lisan purchase. */
    async claim(signedTransaction) {
      if (typeof signedTransaction !== "string" || signedTransaction.length > 20_000) return null;
      if (verified.has(signedTransaction)) return verified.get(signedTransaction);
      let claim;
      try {
        claim = toClaim(await first("verifyAndDecodeTransaction", signedTransaction));
      } catch {
        return null;
      }
      if (verified.size >= 500) verified.delete(verified.keys().next().value);
      verified.set(signedTransaction, claim);
      return claim;
    },

    /** The claim inside an App Store server notification. Throws if Apple didn't sign it. */
    async notificationClaim(signedPayload) {
      const notification = await first("verifyAndDecodeNotification", signedPayload);
      const signed = notification.data?.signedTransactionInfo;
      return signed ? toClaim(await first("verifyAndDecodeTransaction", signed)) : null;
    },
  };
}
