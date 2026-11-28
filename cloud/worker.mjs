const limit = 25 * 1024 * 1024;
const mediaTypes = new Set(["image/png", "video/quicktime"]);
const idPattern = "[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}";

function response(body, status = 200, headers = {}) {
    return new Response(body, {
        status,
        headers: {
            "cache-control": "no-store",
            "x-content-type-options": "nosniff",
            "referrer-policy": "no-referrer",
            ...headers
        }
    });
}

async function identity(request, env) {
    const authorization = request.headers.get("authorization");
    if (!authorization?.startsWith("Bearer ")) return null;

    const result = await fetch(new URL("/auth/v1/user", env.SUPABASE_URL), {
        headers: { apikey: env.SUPABASE_PUBLISHABLE_KEY, authorization }
    });
    if (result.status === 401 || result.status === 403) return null;
    if (!result.ok) throw Error("Identity lookup failed");
    return (await result.json()).id;
}

async function shares(env, query = "", options = {}) {
    const endpoint = new URL("/rest/v1/capture_shares" + query, env.SUPABASE_URL);
    const result = await fetch(endpoint, {
        ...options,
        headers: {
            apikey: env.SUPABASE_SERVICE_KEY,
            authorization: "Bearer " + env.SUPABASE_SERVICE_KEY,
            "content-type": "application/json",
            ...options.headers
        }
    });
    if (!result.ok) throw Error("Share metadata request failed");
    return result;
}

async function boundedBody(request) {
    const declaredLength = Number(request.headers.get("content-length"));
    if (declaredLength > limit || !request.body) return null;

    const reader = request.body.getReader();
    const chunks = [];
    let size = 0;
    try {
        for (;;) {
            const { done, value } = await reader.read();
            if (done) break;
            size += value.byteLength;
            if (size > limit) {
                await reader.cancel();
                return null;
            }
            chunks.push(value);
        }
    } finally {
        reader.releaseLock();
    }
    const body = new Uint8Array(size);
    let offset = 0;
    for (const chunk of chunks) {
        body.set(chunk, offset);
        offset += chunk.byteLength;
    }
    return body;
}

function matchesMediaType(body, contentType) {
    if (body.length < 12) return false;
    if (contentType === "image/png") {
        return [137, 80, 78, 71, 13, 10, 26, 10].every((byte, index) => body[index] === byte);
    }
    return [102, 116, 121, 112].every((byte, index) => body[index + 4] === byte);
}

export default {
    async fetch(request, env) {
        const url = new URL(request.url);
        const match = new RegExp("^/s/(" + idPattern + ")(/media)?$").exec(url.pathname);

        try {
            if (request.method === "POST" && url.pathname === "/v1/shares") {
                const owner = await identity(request, env);
                if (!owner) return response("Sign in required", 401);
                const mediaType = request.headers.get("content-type");
                if (!mediaTypes.has(mediaType)) return response("Use PNG or MOV", 415);

                const body = await boundedBody(request);
                if (!body) return response("Uploads are limited to 25 MiB", 413);
                if (!matchesMediaType(body, mediaType)) return response("Invalid media", 422);

                const id = crypto.randomUUID();
                await env.CAPTURES.put(id, body);
                await shares(env, "", {
                    method: "POST",
                    body: JSON.stringify({ id, owner_id: owner, media_type: mediaType })
                });
                return response(JSON.stringify({ url: new URL("/s/" + id, url.origin).href }), 201, {
                    "content-type": "application/json"
                });
            }

            if (!match) return response("Not found", 404);
            const [, id, mediaRoute] = match;
            const query = "?id=eq." + id;

            if (request.method === "DELETE" && !mediaRoute) {
                const owner = await identity(request, env);
                if (!owner) return response("Sign in required", 401);
                const deleted = await shares(env, query + "&owner_id=eq." + encodeURIComponent(owner), {
                    method: "DELETE",
                    headers: { prefer: "return=representation" }
                });
                if (!(await deleted.json()).length) return response("Not found", 404);
                await env.CAPTURES.delete(id);
                return response(null, 204);
            }

            if (request.method === "GET" || request.method === "HEAD") {
                const rows = await shares(env, query + "&select=media_type");
                const [share] = await rows.json();
                if (!share || !mediaTypes.has(share.media_type)) return response("Not found", 404);
                const video = share.media_type === "video/quicktime";
                if (mediaRoute) {
                    const object = request.method === "HEAD" ? await env.CAPTURES.head(id) : await env.CAPTURES.get(id);
                    if (!object) return response("Not found", 404);
                    return response(object.body ?? null, 200, {
                        "content-type": share.media_type,
                        "content-length": object.size,
                        "content-disposition": 'inline; filename="capture.' + (video ? "mov" : "png") + '"'
                    });
                }
                const media = video ? '<video controls playsinline src="' + id + '/media"></video>'
                    : '<img alt="Shared screenshot" src="' + id + '/media">';
                const html = '<!doctype html><html lang="en"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>Shared capture</title><style>body{margin:0;background:#17191d;color:#fff;font:16px system-ui}main{max-width:80rem;margin:auto;padding:1.5rem}img,video{display:block;max-width:100%;max-height:80vh;margin:auto}a{color:#a8d9ff}</style><main><h1>Shared capture</h1>' + media + '<p><a href="' + id + '/media" download="capture.' + (video ? "mov" : "png") + '">Download</a></p></main>';
                return response(request.method === "HEAD" ? null : html, 200, {
                    "content-type": "text/html; charset=utf-8",
                    "content-security-policy": "default-src 'none'; img-src 'self'; media-src 'self'; style-src 'unsafe-inline'; frame-ancestors 'none'",
                    "x-robots-tag": "noindex, nofollow"
                });
            }

            return response("Method not allowed", 405);
        } catch {
            return response("Sharing is temporarily unavailable", 502);
        }
    }
};
