import assert from "node:assert/strict";
import { test } from "node:test";
import worker from "./worker.mjs";

test("upload, public retrieval and owner-only revocation", async (t) => {
    const records = new Map();
    const objects = new Map();
    t.mock.method(globalThis, "fetch", async (input, options) => {
        if (input.pathname === "/auth/v1/user") {
            const user = options.headers.authorization.slice(7);
            return user === "unknown" ? new Response(null, { status: 401 }) : Response.json({ id: user });
        }
        assert.equal(options.headers.apikey, "server-only");
        if (options.method === "POST") {
            const entry = JSON.parse(options.body);
            records.set(entry.id, entry);
            return new Response(null, { status: 201 });
        }
        const id = input.searchParams.get("id").slice(3);
        const record = records.get(id);
        if (options.method === "DELETE") {
            if (record?.owner_id !== input.searchParams.get("owner_id").slice(3)) return Response.json([]);
            records.delete(id);
        }
        return Response.json(record ? [record] : []);
    });
    const env = {
        SUPABASE_URL: "https://database.example",
        SUPABASE_PUBLISHABLE_KEY: "public",
        SUPABASE_SERVICE_KEY: "server-only",
        CAPTURES: {
            async put(id, body) { objects.set(id, body); },
            async get(id) {
                const body = objects.get(id);
                return body && { body, size: body.length };
            },
            async delete(id) { objects.delete(id); }
        }
    };
    const send = (path, options) => worker.fetch(new Request("https://share.example" + path, options), env);
    const png = new Uint8Array([137, 80, 78, 71, 13, 10, 26, 10, 0, 0, 0, 0]);
    const upload = (authorization, body = png) => send("/v1/shares", {
        method: "POST", headers: { authorization, "content-type": "image/png" }, body
    });

    assert.equal((await upload("Bearer unknown")).status, 401);
    assert.equal((await upload("Bearer alice", new Uint8Array(26 * 1024 * 1024))).status, 413);
    assert.equal((await upload("Bearer alice", new Uint8Array(12))).status, 422);
    assert.equal(objects.size, 0);
    const result = await upload("Bearer alice");
    assert.equal(result.status, 201);
    const path = new URL((await result.json()).url).pathname;
    const page = await send(path);
    assert.equal(page.status, 200);
    assert.match(await page.text(), /<img alt="Shared screenshot"/);
    const asset = await send(path + "/media");
    assert.equal(asset.headers.get("content-type"), "image/png");
    assert.deepEqual(new Uint8Array(await asset.arrayBuffer()), png);
    const revoke = (owner) => send(path, { method: "DELETE", headers: { authorization: "Bearer " + owner } });
    assert.equal((await revoke("bob")).status, 404);
    assert.equal((await revoke("alice")).status, 204);
    assert.equal(objects.size, 0);
    assert.equal((await send(path)).status, 404);
});
