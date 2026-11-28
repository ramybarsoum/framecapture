const productOrigin = "https://framecapture.rbrain.ai";
const catalogOrigin = "https://apps.rbrain.ai/catalog";
const source = "https://github.com/ramybarsoum/framecapture";
const image = "FrameCapture-icon.png";
const installer = "FrameCapture.dmg";

const styles = `
:root{
    color-scheme:light;--page:#fcfcfc;--ink:#1c1c1c;--mute:#6f6e77;--line:#e9e8ea;
    --field:#fff;--band:#f5f5f5;--disc:#7170ff;--sun:#c9c8ff;
    --sans:Satoshi,Inter,system-ui,sans-serif;--serif:"Instrument Serif",Georgia,serif;
    --mono:"JetBrains Mono",ui-monospace,monospace;
}
@media(prefers-color-scheme:dark){
    :root{color-scheme:dark;--page:#141414;--ink:#f5f5f5;--mute:#b4b4b4;--line:#ffffff1f;--field:#1c1c1c;--band:#181818;--sun:#4b4a99}
}
*,*::before,*::after{box-sizing:border-box}
body{margin:0;background:var(--page);color:var(--ink);font:16px/1.55 var(--sans);-webkit-font-smoothing:antialiased}
a{color:inherit}a:focus-visible{outline:2px solid var(--disc);outline-offset:4px}
h1,h2,h3,p,figure{margin:0}em{font-family:var(--serif);font-weight:400}
.wrap{width:min(1120px,calc(100% - 64px));margin-inline:auto}
header{border-bottom:1px solid var(--line)}
nav,.brand,.navlinks,.actions,.release-meta,.shortcut,.window-bar,.card-heading{
    display:flex;align-items:center
}
nav{min-height:70px;justify-content:space-between;gap:12px}
.brand,.navlinks a{text-decoration:none}
.brand{gap:9px;font-size:15px;font-weight:750;white-space:nowrap}
.brand img{width:33px;height:33px}
.navlinks{gap:clamp(10px,2.5vw,28px);font-size:13px;color:var(--mute)}
.navlinks a:hover{color:var(--ink)}
.hero{display:grid;grid-template-columns:1fr 1.08fr;align-items:center;gap:clamp(22px,5vw,74px);padding-block:clamp(56px,10vw,132px) clamp(55px,9vw,107px)}
.eyebrow,.status,.caption{font:500 11px/1.4 var(--mono);letter-spacing:.075em;text-transform:uppercase}
.eyebrow,.caption{color:var(--mute)}
h1{font-size:clamp(57px,6.3vw,91px);letter-spacing:-.073em;line-height:.91;font-weight:780;margin-top:16px}
h1 em{display:block;font-size:1.11em;letter-spacing:-.045em;line-height:.94}
.lede{max-width:36ch;font-size:clamp(16px,1.5vw,19px);color:var(--mute);margin-top:23px}
.actions{margin-top:26px;gap:10px;flex-wrap:wrap}
.button,.status{display:inline-flex;align-items:center;justify-content:center;min-height:44px;border-radius:999px;padding:9px 17px;text-decoration:none;font-weight:700}
.primary{background:var(--disc);color:#101035}
.primary:hover{background:var(--sun);color:var(--ink)}
.secondary{border:1px solid var(--line);background:var(--field)}
.secondary:hover{border-color:var(--disc)}
.status{background:var(--band);border:1px solid var(--line);gap:8px;color:var(--ink)}
.status::before{content:"";width:7px;height:7px;background:var(--disc);border-radius:50%}
.release-status{color:var(--mute);margin-top:11px;font-size:13px;max-width:38ch}
.release-meta{color:var(--mute);font-size:13px;gap:10px;margin-top:12px;flex-wrap:wrap}
.stage{position:relative;isolation:isolate;padding:clamp(22px,5vw,66px) clamp(14px,3vw,40px) 28px;overflow:hidden;border:1px solid var(--line);border-radius:29px;background:var(--band)}
.stage::before{position:absolute;z-index:-1;content:"";width:76%;aspect-ratio:1;top:-22%;right:-12%;border-radius:50%;background:var(--sun)}
.window{overflow:hidden;border:1px solid var(--line);border-radius:15px;background:var(--field);box-shadow:0 22px 60px #20184d24;transform:rotate(-3deg)}
.window-bar{height:46px;justify-content:space-between;padding-inline:14px;border-bottom:1px solid var(--line)}
.lights{display:flex;align-items:center;gap:5px}
.lights i{height:7px;width:7px;border-radius:50%;background:var(--sun)}
.window-title{font-size:11px;font-weight:700}
.window-bar img{width:28px;height:28px}
.canvas{min-height:clamp(148px,23vw,280px);display:grid;place-items:center;overflow:hidden;background:linear-gradient(151deg,#eae5ff,#c9c8ff 52%,#7170ff);color:#1c1c1c;padding:24px 15px}
.selection{position:relative;width:min(83%,290px);padding:18px 11px;border:1px dashed #3d3890;background:#ffffff30;text-align:center}
.selection strong{font:italic clamp(29px,4.2vw,63px)/.96 var(--serif);letter-spacing:-.035em}
.selection::before,.selection::after{content:"";position:absolute;width:8px;height:8px;background:white;border:1px solid #3d3890}
.selection::before{top:-4px;left:-4px}.selection::after{bottom:-4px;right:-4px}
.window-bottom{display:flex;gap:6px;padding:12px 13px;flex-wrap:wrap}
.window-bottom span{font-size:11px;font-weight:700;padding:4px 9px;border-radius:999px;background:var(--band)}
.stage figcaption{position:relative;margin-top:21px;text-align:right}
.shortcut-band{background:var(--band);border-block:1px solid var(--line)}
.shortcuts{display:grid;grid-template-columns:repeat(3,1fr);padding-block:19px;gap:12px}
.shortcut{gap:10px;font-size:14px}
kbd{background:var(--field);border:1px solid var(--line);border-radius:6px;padding:4px 7px;font:500 12px/1.4 var(--mono);white-space:nowrap}
.features{display:grid;grid-template-columns:repeat(3,1fr);gap:15px;padding-block:clamp(42px,7vw,74px)}
.card{background:var(--field);border:1px solid var(--line);padding:25px;border-radius:22px}
.card h2{font-size:23px;letter-spacing:-.042em;line-height:1.12;margin-bottom:8px}
.card p:not(.release-status){color:var(--mute);font-size:15px}
footer{border-top:1px solid var(--line);color:var(--mute);font-size:13px}
.footer-content{display:flex;gap:13px;justify-content:space-between;flex-wrap:wrap;padding-block:23px 33px}
.catalog-intro{padding-block:clamp(50px,9vw,110px) 40px}
.catalog-grid{max-width:560px;padding-bottom:72px}
.card-heading{gap:12px;margin-bottom:10px}.card-heading h2{margin:0}.card-heading img{width:54px;height:54px}
@media(max-width:780px){
    .wrap{width:calc(100% - 36px)}
    .hero{grid-template-columns:1fr;gap:36px}
    .stage{width:100%;max-width:560px;justify-self:center}
    .features{grid-template-columns:1fr}
}
@media(max-width:465px){
    nav{min-height:62px}.navlinks{gap:11px;font-size:12px}
    .brand{font-size:13px;gap:4px}.brand img{width:27px;height:27px}
    .shortcuts{grid-template-columns:1fr;gap:10px}
    h1{font-size:clamp(52px,15vw,68px)}
}
`;

function document(title, description, body, catalog = false) {
    const icon = productOrigin + "/icon.png";
    return `<!doctype html>
<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>${title}</title><meta name="description" content="${description}">
<link rel="icon" href="${icon}" type="image/png">
<link href="https://api.fontshare.com/v2/css?f[]=satoshi@1&amp;display=swap" rel="stylesheet">
<link href="https://fonts.googleapis.com/css2?family=Instrument+Serif:ital@0;1&amp;family=JetBrains+Mono:wght@500&amp;display=swap" rel="stylesheet">
<style>${styles}</style></head>
<body><header><nav class="wrap" aria-label="Main">
<a class="brand" href="${catalog ? catalogOrigin : productOrigin}"><img src="${icon}" alt="">${catalog ? "RBrain Apps" : "FrameCapture"}</a>
<div class="navlinks"><a href="${catalog ? productOrigin : catalogOrigin}">${catalog ? "FrameCapture" : "App catalog"}</a><a href="https://rbrain.ai/">RBrain</a></div>
</nav></header><main>${body}</main><footer><div class="wrap footer-content">
<span>FrameCapture by <a href="https://rbrain.ai/">RBrain</a></span><a href="${source}/blob/main/LICENSE">MIT license</a>
</div></footer></body></html>`;
}

function releaseActions(ready) {
    return ready
        ? `<div class="actions"><a class="button primary" href="${productOrigin}/download">Download for Mac ↓</a><a class="button secondary" href="${source}">Source on GitHub</a></div>
<p class="release-meta">macOS 14 or later · Apple Silicon and Intel · Free</p>`
        : `<div class="actions"><span class="status">Mac installer pending</span><a class="button secondary" href="${source}#build-locally">Build from source</a></div>
<p class="release-status">The source code on GitHub requires Xcode to build. The Mac installer is awaiting Apple notarization.</p>`;
}

function product(ready) {
    return document("FrameCapture | Screenshots, text, and markup for Mac",
        "Capture the screen, copy text from images, and mark up screenshots on your Mac.",
        `<section class="wrap hero"><div><p class="eyebrow">A Mac app from RBrain</p>
<h1>Capture it.<em>Make it clear.</em></h1>
<p class="lede">Take screenshots, copy words from images, and mark up what matters. It all runs on your Mac.</p>
${releaseActions(ready)}</div>
<figure class="stage" aria-label="Illustration of a selected area in FrameCapture">
<div class="window" aria-hidden="true"><div class="window-bar"><div class="lights"><i></i><i></i><i></i></div><span class="window-title">FrameCapture</span><img src="${productOrigin}/icon.png" alt=""></div>
<div class="canvas"><div class="selection"><strong>Right here.</strong></div></div>
<div class="window-bottom"><span>Markup</span><span>Copy</span><span>Open Original</span></div></div>
<figcaption class="caption">Area capture</figcaption></figure></section>
<div class="shortcut-band"><div class="wrap shortcuts" aria-label="Capture shortcuts">
<span class="shortcut"><kbd>⌘⇧2</kbd> Copy text</span>
<span class="shortcut"><kbd>⌘⇧3</kbd> Full screenshot</span>
<span class="shortcut"><kbd>⌘⇧4</kbd> Select an area</span></div></div>
<section class="wrap features" aria-label="Features">
<article class="card"><h2>Copy the words</h2><p>Select an area and paste the recognized text into any app. Text recognition runs on your Mac.</p></article>
<article class="card"><h2>Show what matters</h2><p>Add a label, mark a detail, or redact it. Save your edit and paste the new image straight from the clipboard.</p></article>
<article class="card"><h2>Keep it on your Mac</h2><p>Your captures stay in your local library. No account is required. You can connect your own server for sharing.</p></article>
</section>`);
}

function catalog(ready) {
    return document("RBrain Apps | Mac apps and source code", "Mac apps and source code from RBrain.",
        `<div class="wrap"><section class="catalog-intro"><h1>RBrain <em>Apps.</em></h1>
<p class="lede">Download our apps and explore their source code.</p></section>
<section class="catalog-grid" aria-label="Published apps"><article class="card">
<div class="card-heading"><img src="${productOrigin}/icon.png" alt=""><h2><a href="${productOrigin}">FrameCapture</a></h2></div>
<p>Screenshots, on-device text capture, and markup for Mac.</p>${releaseActions(ready)}</article></section></div>`, true);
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
                "content-security-policy": "default-src 'none'; img-src 'self' https://framecapture.rbrain.ai; style-src 'unsafe-inline' https://api.fontshare.com https://fonts.googleapis.com; font-src https://cdn.fontshare.com https://fonts.gstatic.com; frame-ancestors 'none'",
                "x-content-type-options": "nosniff"
            }
        });
    }
};
