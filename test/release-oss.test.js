import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import test from "node:test";
import { buildLatestManifest, loadOssConfig, putObject, signOssV1, uploadReleaseToOss } from "../src/release/oss.js";

test("signOssV1 produces deterministic OSS V1 Authorization header", () => {
  const auth = signOssV1({
    method: "PUT",
    contentMd5: "1B2M2Y8AsgTpgAmY7PhCfg==",
    contentType: "application/octet-stream",
    date: "Fri, 18 Dec 2026 09:00:00 GMT",
    bucket: "example-bucket",
    key: "download/openskydive/OpenSkydive-0.1.5.dmg",
    accessKeyId: "TESTKEYID",
    accessKeySecret: "TESTSECRET",
  });
  assert.ok(auth.startsWith("OSS TESTKEYID:"));
  assert.equal(auth.split(":")[1].length, 28);
});

test("loadOssConfig returns null when unconfigured and reads env vars when set", () => {
  assert.equal(loadOssConfig({}, "/nonexistent/release.json"), null);
  const cfg = loadOssConfig({
    OPENSKYDIVE_OSS_BUCKET: "my-bucket",
    OPENSKYDIVE_OSS_ENDPOINT: "https://oss-cn-hangzhou.aliyuncs.com/",
    OPENSKYDIVE_OSS_PREFIX: "/download/openskydive/",
    OPENSKYDIVE_OSS_ACCESS_KEY_ID: "id1",
    OPENSKYDIVE_OSS_ACCESS_KEY_SECRET: "sec1",
  }, "/nonexistent/release.json");
  assert.deepEqual(cfg, {
    bucket: "my-bucket",
    endpoint: "oss-cn-hangzhou.aliyuncs.com",
    prefix: "download/openskydive",
    accessKeyId: "id1",
    accessKeySecret: "sec1",
  });
});

test("uploadReleaseToOss uploads versioned binaries before latest.json with matching sha256", async () => {
  const dir = mkdtempSync(join(tmpdir(), "osd-oss-test-"));
  try {
    const dmgPath = join(dir, "OpenSkydive-0.1.5.dmg");
    const exePath = join(dir, "OpenSkydive-Setup-0.1.5.exe");
    writeFileSync(dmgPath, "fake-dmg-bytes");
    writeFileSync(exePath, "fake-exe-bytes");
    const calls = [];
    const fakeFetch = async (url, init) => {
      calls.push({ url, headers: init.headers, body: Buffer.from(init.body) });
      return new Response("", { status: 200, headers: { etag: '"abc"' } });
    };
    const cfg = {
      bucket: "bkt",
      endpoint: "oss-example.test",
      prefix: "download/openskydive",
      accessKeyId: "id",
      accessKeySecret: "sec",
    };
    const res = await uploadReleaseToOss(cfg, { version: "0.1.5", publishedAt: "2026-12-18T00:00:00Z", dmgPath, exePath }, fakeFetch);
    assert.deepEqual(calls.map((c) => new URL(c.url).pathname), [
      "/download/openskydive/OpenSkydive-0.1.5.dmg",
      "/download/openskydive/OpenSkydive-Setup-0.1.5.exe",
      "/download/openskydive/latest.json",
    ]);
    assert.equal(calls[0].headers["Cache-Control"], "public, max-age=31536000, immutable");
    assert.equal(calls[2].headers["Cache-Control"], "public, max-age=60, must-revalidate");
    const manifest = JSON.parse(calls[2].body.toString("utf8"));
    assert.equal(manifest.version, "0.1.5");
    assert.equal(manifest.mac.dmg, "OpenSkydive-0.1.5.dmg");
    assert.equal(manifest.mac.dmg_sha256, createHash("sha256").update("fake-dmg-bytes").digest("hex"));
    assert.equal(manifest.windows.exe, "OpenSkydive-Setup-0.1.5.exe");
    assert.equal(manifest.windows.exe_sha256, createHash("sha256").update("fake-exe-bytes").digest("hex"));
    assert.equal(res.uploaded.length, 3);
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test("putObject throws on non-2xx response", async () => {
  await assert.rejects(
    () => putObject(
      { bucket: "b", endpoint: "e", prefix: "p", accessKeyId: "i", accessKeySecret: "s" },
      { key: "k", body: "x", contentType: "text/plain" },
      async () => new Response("AccessDenied", { status: 403 }),
    ),
    /OSS PUT p\/k failed \(403\)/,
  );
});

test("buildLatestManifest omits windows when exe is absent", () => {
  const m = buildLatestManifest({ version: "0.1.5", dmg: { sha256: "aa", size: 10 } });
  assert.equal(m.windows, undefined);
  assert.equal(m.mac.dmg, "OpenSkydive-0.1.5.dmg");
});
