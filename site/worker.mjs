const productOrigin = "https://framecapture.rbrain.ai";
const catalogOrigin = "https://apps.rbrain.ai/catalog";
const source = "https://github.com/ramybarsoum/framecapture";
const image = "FrameCapture-icon.png";
const installer = "FrameCapture.dmg";

const styles = `
:root{color-scheme:dark;--ink:#f6f3ff;--muted:#b9b1cb;--line:#352b44;--accent:#bdaaff;--bg:#141119;--tile:#1e1828}
*,*::before,*::after{box-sizing:border-box}
body{margin:0;background:var(--bg);color:var(--ink);font:16px/1.55 -apple-system,BlinkMacSystemFont,"Segoe UI",sans-serif}
a{color:inherit} a:focus-visible{outline:2px solid #ede2ff;outline-offset:5px}
.wrap{width:min(1112px,calc(100% - 56px));margin:auto}
nav,.navlinks,.brand,.buttons,.shortcuts,.tile-head{display:flex;align-items:center;gap:16px}
nav{justify-content:space-between;height:82px;border-bottom:1px solid var(--line)}
.brand,.navlinks a{text-decoration:none}.brand{font-weight:700;gap:8px}.brand img{width:42px;height:42px}
.navlinks{font-size:.88rem;color:var(--muted);gap:21px}.navlinks a:hover{color:var(--ink)}
.hero{display:grid;grid-template-columns:1fr 1fr;align-items:center;gap:45px;padding:104px 0 80px}
h1,h2,h3,p{margin:0} h1{font-size:clamp(3.5rem,7.5vw,6.2rem);letter-spacing:-.087em;line-height:.94;font-weight:760}
h1 span{color:var(--accent)} .hero p,.intro p{font-size:1.16rem;color:var(--muted);max-width:38ch;margin-top:27px}
.buttons{margin-top:30px;flex-wrap:wrap;gap:10px}
.button{display:inline-flex;align-items:center;min-height:46px;padding:10px 18px;border-radius:10px;text-decoration:none;font-weight:650;font-size:.92rem}
.primary{background:#c5b1ff;color:#221533}.primary:hover{background:#dbceff}
.secondary{border:1px solid var(--line)}.secondary:hover{border-color:var(--accent)}
.note{display:block;margin-top:12px;color:var(--muted);font-size:.82rem}
.workbench{padding:16px;border-radius:25px;background:#252033;border:1px solid #4d3b60;box-shadow:0 26px 70px #0d0919;transform:rotate(-2deg)}
.titlebar{display:flex;align-items:center;gap:5px;padding:1px 5px 13px}
.titlebar i{width:7px;height:7px;border-radius:50%;background:#8c799e}
.titlebar span{margin:auto;font-size:.75rem;color:#c6b5d9}
.canvas{display:grid;place-items:center;min-height:340px;border-radius:13px;position:relative;overflow:hidden;background:radial-gradient(ellipse at 22% 92%,#b771bc 0%,transparent 46%),radial-gradient(ellipse at 75% 9%,#6541bc 0%,transparent 60%),linear-gradient(160deg,#171735,#4c2c83 72%,#382956)}
.selection{position:relative;width:69%;height:59%;min-height:190px;border:1px dashed #ddd1ff;display:grid;place-items:center;background:#ece3ff11}
.selection strong{font-size:clamp(1.5rem,4vw,3rem);letter-spacing:-.065em;line-height:1.03;max-width:6em;transform:rotate(2deg)}
.selection em{position:absolute;top:-13px;left:12px;background:#efe5ff;color:#26183a;font-style:normal;font-size:.7rem;padding:3px 8px;border-radius:4px}
.selection::after{content:"";position:absolute;right:-5px;bottom:-5px;width:9px;height:9px;background:#fff}
.shortcut-strip{border-block:1px solid var(--line);padding:17px 0;display:flex;gap:22px;flex-wrap:wrap;color:var(--muted);font-size:.84rem}
.shortcuts{gap:8px}kbd{font:600 .8rem/1.4 ui-monospace,monospace;border:1px solid #574567;background:#272030;color:#eee5ff;border-radius:5px;padding:4px 7px}
.features{display:grid;grid-template-columns:repeat(3,1fr);gap:16px;margin:60px 0 74px}
.tile{background:var(--tile);border:1px solid var(--line);padding:24px;border-radius:14px}
.tile h2,.tile h3{font-size:1.2rem;line-height:1.25;letter-spacing:-.023em;margin-bottom:9px}
.tile p,footer{color:var(--muted);font-size:.92rem}
footer{border-top:1px solid var(--line);padding:23px 0 32px;display:flex;justify-content:space-between;gap:14px;flex-wrap:wrap}
footer a{color:var(--accent)}
.intro{padding:78px 0 42px}.intro h1{font-size:clamp(3.2rem,7vw,5.6rem);max-width:10ch}
.catalog-grid{display:grid;grid-template-columns:repeat(auto-fit,minmax(min(100%,340px),1fr));gap:16px;margin-bottom:76px}
.catalog-tile{max-width:540px}.tile-head{gap:11px}.tile-head img{width:68px;height:68px}.tile-head h2{margin:0}
@media(max-width:790px){.hero{grid-template-columns:1fr;padding:70px 0 54px;gap:38px}.workbench{transform:none}.canvas{min-height:265px}.features{grid-template-columns:1fr}.wrap{width:calc(100% - 36px)}.navlinks{gap:12px}}
`;

function document(title, description, body, catalog = false) {
    const icon = productOrigin + "/icon.png";
    const brand = catalog ? "RBrain Apps" : "FrameCapture";
    const brandURL = catalog ? catalogOrigin : productOrigin;
    return `<!doctype html>
<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>${title}</title><meta name="description" content="${description}">
<link rel="icon" href="${icon}" type="image/png"><style>${styles}</style></head>
<body><div class="wrap"><nav aria-label="Main">
<a class="brand" href="${brandURL}">${catalog ? "" : `<img src="${icon}" alt="">`}${brand}</a>
<div class="navlinks"><a href="${catalogOrigin}">App catalog</a><a href="${source}">Source code</a></div>
</nav><main>${body}</main><footer><span>FrameCapture · A Mac utility from Ramy Mikhail</span>
<a href="${source}/blob/main/LICENSE">MIT license</a></footer></div></body></html>`;
}

function downloadButton(ready) {
    return ready
        ? `<a class="button primary" href="${productOrigin}/download">Download for Mac ↓</a>`
        : `<a class="button primary" href="${source}/archive/refs/heads/main.zip">Download source ↓</a>`;
}

function product(ready) {
    return document("FrameCapture — Screenshots, text, and markup for Mac",
        "Capture pixels or text, mark up screenshots, and paste straight from the clipboard. Open source and local-first.",
        `<section class="hero"><div><h1>Capture.<br><span>Make it clear.</span></h1>
<p>Grab the screen, turn pixels into text, or mark up a shot and paste it straight into your next message.</p>
<div class="buttons">${downloadButton(ready)}<a class="button secondary" href="${source}">View on GitHub</a></div>
<small class="note">${ready ? "macOS 14 or later · Free and open source" : "Free and open source · Signed Mac installer pending"}</small></div>
<div class="workbench" aria-hidden="true"><div class="titlebar"><i></i><i></i><i></i><span>FrameCapture</span></div>
<div class="canvas"><div class="selection"><em>SCREENSHOT</em><strong>Good to share.</strong></div></div></div></section>
<div class="shortcut-strip" aria-label="Capture shortcuts"><span class="shortcuts"><kbd>⌘⇧2</kbd> Copy text</span>
<span class="shortcuts"><kbd>⌘⇧3</kbd> Full screenshot</span><span class="shortcuts"><kbd>⌘⇧4</kbd> Select an area</span></div>
<section class="features" aria-label="Features"><article class="tile"><h2>Copy the words</h2><p>Select an area and paste the recognized text wherever you need it. OCR runs on your Mac.</p></article>
<article class="tile"><h2>Show what matters</h2><p>Draw a box, add a label, or redact a detail. Saving your edit puts the new image on the clipboard.</p></article>
<article class="tile"><h2>Keep it on your Mac</h2><p>Captures stay in your local library. No account is required. Sharing is optional and supports your own server.</p></article></section>`);
}

function catalog(ready) {
    return document("RBrain Apps — Small apps for everyday work", "Find and download apps published by Ramy Mikhail.",
        `<section class="intro"><h1>Small apps.<br><span>Everyday work.</span></h1><p>Downloads and source code for the apps I publish.</p></section>
<section class="catalog-grid" aria-label="Published apps"><article class="tile catalog-tile">
<div class="tile-head"><img src="${productOrigin}/icon.png" alt=""><h2>FrameCapture</h2></div>
<p>Mac screenshots, on-device text capture, and in-place markup.</p>
<div class="buttons">${downloadButton(ready)}<a class="button secondary" href="${productOrigin}">About FrameCapture</a></div>
${ready ? "" : '<small class="note">Signed Mac installer pending.</small>'}</article></section>`, true);
}

export default {
    async fetch(request, env) {
        const { hostname, pathname } = new URL(request.url);
        if (!["GET", "HEAD"].includes(request.method)) return new Response(null, { status: 405, headers: { Allow: "GET, HEAD" } });
        const head = request.method === "HEAD";
        const productHost = hostname === "framecapture.rbrain.ai" || hostname.endsWith(".workers.dev");
        if (productHost && ["/icon.png", "/download"].includes(pathname)) {
            const isIcon = pathname === "/icon.png";
            const key = isIcon ? image : installer;
            const object = await (head ? env.DOWNLOADS.head(key) : env.DOWNLOADS.get(key));
            if (!object) return new Response(head ? null : "Download is not available yet.", { status: 404 });
            const headers = {
                "content-type": isIcon ? "image/png" : "application/x-apple-diskimage",
                "content-length": String(object.size),
                "cache-control": isIcon ? "public, max-age=3600" : "public, max-age=300",
                "x-content-type-options": "nosniff"
            };
            if (!isIcon) headers["content-disposition"] = 'attachment; filename="FrameCapture.dmg"';
            return new Response(head ? null : object.body, { headers });
        }
        const isCatalog = ["/catalog", "/catalog/"].includes(pathname) && (hostname === "apps.rbrain.ai" || productHost);
        if (!isCatalog && (!productHost || pathname !== "/")) return new Response("Not found", { status: 404 });
        const ready = Boolean(await env.DOWNLOADS.head(installer));
        return new Response(head ? null : isCatalog ? catalog(ready) : product(ready), {
            headers: {
                "content-type": "text/html; charset=utf-8",
                "cache-control": "public, max-age=60",
                "content-security-policy": "default-src 'none'; img-src 'self' https://framecapture.rbrain.ai; style-src 'unsafe-inline'; frame-ancestors 'none'",
                "x-content-type-options": "nosniff"
            }
        });
    }
};
