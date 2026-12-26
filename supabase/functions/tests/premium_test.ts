import { assertEquals } from "@std/assert";
import { decodeBase64, encodeBase64Url } from "@std/encoding";
import { runningSubscription } from "../article/premium.ts";

const day = 86_400_000;
const purchase = {
  bundleId: "com.tuluyhansozen.lexical",
  productId: "com.tuluyhansozen.lexical.premium.yearly",
  environment: "Sandbox",
  originalTransactionId: "1000",
  transactionId: "1001",
  signedDate: Date.now(),
  expiresDate: Date.now() + 30 * day,
};

Deno.test("reads a running subscription only if Apple signed it", async () => {
  const apple = await makeSigner();
  const stranger = await makeSigner();
  const proof = await apple.sign(purchase);

  assertEquals(await runningSubscription(proof, [apple.root]), "1000");
  assertEquals(await runningSubscription(proof, [stranger.root]), undefined);
  assertEquals(await runningSubscription("not a purchase", [apple.root]), undefined);

  const [header, , signature] = proof.split(".");
  const changed = encodeBase64Url(JSON.stringify({ ...purchase, expiresDate: Date.now() + 900 * day }));
  assertEquals(await runningSubscription(`${header}.${changed}.${signature}`, [apple.root]), undefined);
});

Deno.test("turns down purchases that give no Premium", async () => {
  const apple = await makeSigner();
  for (
    const change of [
      { expiresDate: Date.now() - day },
      { revocationDate: Date.now() - day },
      { productId: "com.tuluyhansozen.lexical.other" },
      { bundleId: "com.example.other" },
      { environment: "Xcode" },
    ]
  ) {
    const proof = await apple.sign({ ...purchase, ...change });
    assertEquals(await runningSubscription(proof, [apple.root]), undefined, Object.keys(change)[0]);
  }
});

Deno.test("reads purchases with real money once the app's number is known", async () => {
  const apple = await makeSigner();
  const proof = await apple.sign({ ...purchase, environment: "Production" });
  assertEquals(await runningSubscription(proof, [apple.root]), undefined);
  assertEquals(await runningSubscription(proof, [apple.root], 123), "1000");
});

/** Signs like Apple does: with a certificate that leads to a root through one in between. */
async function makeSigner() {
  const folder = await Deno.makeTempDir();
  const openssl = async (...args: string[]) => {
    const { success, stderr } = await new Deno.Command("openssl", { args, cwd: folder }).output();
    if (!success) throw new Error(new TextDecoder().decode(stderr));
  };
  const newKey = (name: string) =>
    openssl("genpkey", "-algorithm", "EC", "-pkeyopt", "ec_paramgen_curve:P-256", "-out", `${name}.key`);
  const certify = async (name: string, issuer: string, extensions: string) => {
    await newKey(name);
    await Deno.writeTextFile(`${folder}/${name}.ext`, extensions);
    await openssl("req", "-new", "-key", `${name}.key`, "-subj", `/CN=${name}`, "-out", `${name}.csr`);
    const by = name === issuer
      ? ["-signkey", `${name}.key`]
      : ["-CA", `${issuer}.pem`, "-CAkey", `${issuer}.key`, "-CAcreateserial"];
    await openssl(
      ..."x509 -req -days 2 -extfile".split(" "),
      `${name}.ext`,
      ...["-in", `${name}.csr`, "-out", `${name}.pem`, ...by],
    );
  };
  const authority = "basicConstraints=critical,CA:TRUE\nkeyUsage=critical,keyCertSign\n";
  await certify("root", "root", authority);
  await certify("middle", "root", `${authority}1.2.840.113635.100.6.2.1=ASN1:NULL\n`);
  await certify("leaf", "middle", "1.2.840.113635.100.6.11.1=ASN1:NULL\n");

  const read = async (name: string) =>
    (await Deno.readTextFile(`${folder}/${name}`)).replace(/-----[^-]+-----|\s/g, "");
  const chain = [await read("leaf.pem"), await read("middle.pem"), await read("root.pem")];
  const key = await crypto.subtle.importKey(
    "pkcs8",
    decodeBase64(await read("leaf.key")),
    { name: "ECDSA", namedCurve: "P-256" },
    false,
    ["sign"],
  );
  await Deno.remove(folder, { recursive: true });

  return {
    root: decodeBase64(chain[2]!),
    async sign(payload: object): Promise<string> {
      const text = [{ alg: "ES256", x5c: chain }, payload].map((part) =>
        encodeBase64Url(JSON.stringify(part))
      )
        .join(".");
      const signature = await crypto.subtle.sign(
        { name: "ECDSA", hash: "SHA-256" },
        key,
        new TextEncoder().encode(text),
      );
      return `${text}.${encodeBase64Url(signature)}`;
    },
  };
}
