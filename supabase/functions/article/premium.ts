import { Environment, SignedDataVerifier, VerificationException } from "@apple/app-store-server-library";
import { Buffer } from "node:buffer";

const appBundleID = "com.tuluyhansozen.lexical";
const productIDs = [`${appBundleID}.premium.yearly`, `${appBundleID}.premium.monthly`];

/**
 * Reads the proof of purchase that Apple signs and the app sends along. Returns the number of the
 * subscription, or nothing if Apple didn't sign it or it is not running now.
 *
 * @param appleID The app's number in the App Store. Purchases with real money need it.
 */
export async function runningSubscription(
  proof: string,
  roots: Uint8Array[],
  appleID?: number,
  now = Date.now(),
): Promise<string | undefined> {
  // Testers and Apple's reviewers buy in the sandbox.
  const environments = appleID ? [Environment.PRODUCTION, Environment.SANDBOX] : [Environment.SANDBOX];
  for (const environment of environments) {
    const verifier = new SignedDataVerifier(
      roots.map((root) => Buffer.from(root)),
      false,
      environment,
      appBundleID,
      appleID,
    );
    try {
      const purchase = await verifier.verifyAndDecodeTransaction(proof);
      const isRunning = productIDs.includes(purchase.productId ?? "") &&
        !purchase.revocationDate && (purchase.expiresDate ?? 0) > now;
      return isRunning ? purchase.originalTransactionId : undefined;
    } catch (error) {
      if (!(error instanceof VerificationException)) throw error;
    }
  }
}
