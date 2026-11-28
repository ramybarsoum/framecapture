import assert from "node:assert/strict";
import { test } from "node:test";
import worker from "./worker.mjs";

const product = "https://framecapture.rbrain.ai";
const catalog = "https://apps.rbrain.ai/catalog";
const fixtures = new Map([["FrameCapture-icon.png", "icon"]]);
const get = async key => fixtures.has(key) ? { size: fixtures.get(key).length, body: fixtures.get(key) } : null;
const env = { DOWNLOADS: { get, head: get } };
const request = (url, method = "GET") => worker.fetch(new Request(url, { method }), env);

test("pending installer is clear and source is labeled as a developer build", async () => {
    for (const url of [product, catalog]) {
        const page = await request(url);
        assert.equal(page.status, 200);
        const body = await page.text();
        assert.match(body, /Mac installer pending/);
        assert.match(body, /source code on GitHub requires Xcode/);
        assert.match(body, /Build from source/);
        assert.doesNotMatch(body, /Download source|archive\/refs/);
        assert.doesNotMatch(body, /Download for Mac/);
    }
    assert.equal((await request(product + "/download")).status, 404);
    assert.equal((await request("https://apps.rbrain.ai/")).status, 404);
    assert.equal((await request(product + "/icon.png")).headers.get("content-type"), "image/png");
});

test("a published installer is downloadable from both pages", async () => {
    fixtures.set("FrameCapture.dmg", "installer");
    try {
        for (const url of [product, catalog]) {
            assert.match(await (await request(url)).text(), /Download for Mac/);
        }
        const download = await request(product + "/download");
        assert.equal(download.headers.get("content-disposition"), 'attachment; filename="FrameCapture.dmg"');
        assert.equal(await download.text(), "installer");
        assert.equal(await (await request(product + "/download", "HEAD")).text(), "");
    } finally {
        fixtures.delete("FrameCapture.dmg");
    }
});

test("public demo assets are allowlisted to the product host and support HEAD", async () => {
    const name = "framecapture-markup-window.webp";
    fixtures.set(name, "demo");
    try {
        const asset = await request(product + "/media/" + name);
        assert.equal(asset.headers.get("content-type"), "image/webp");
        assert.equal(await asset.text(), "demo");
        const head = await request(product + "/media/" + name, "HEAD");
        assert.equal(head.headers.get("content-length"), "4");
        assert.equal(await head.text(), "");
        assert.equal((await request("https://apps.rbrain.ai/media/" + name)).status, 404);
        assert.equal((await request(product + "/media/private.webp")).status, 404);
    } finally {
        fixtures.delete(name);
    }
});
