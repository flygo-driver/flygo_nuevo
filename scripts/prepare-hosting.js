/**
 * Prepara build/web para Firebase Hosting (Windows-safe).
 * 1) Si existe salida de `flutter build web`, fusiona public/ encima.
 * 2) Fuerza favicon RAI (tamaño pestaña, nunca Flutter ~630 B).
 */
const fs = require("fs");
const path = require("path");
const { execSync } = require("child_process");

const root = path.join(__dirname, "..");
const outDir = path.join(root, "build", "web");
const publicDir = path.join(root, "public");
const webDir = path.join(root, "web");

function cpR(src, dest) {
  if (!fs.existsSync(src)) return;
  fs.mkdirSync(dest, { recursive: true });
  for (const ent of fs.readdirSync(src, { withFileTypes: true })) {
    const from = path.join(src, ent.name);
    const to = path.join(dest, ent.name);
    if (ent.isDirectory()) cpR(from, to);
    else fs.copyFileSync(from, to);
  }
}

function cpFile(src, dest) {
  if (!fs.existsSync(src)) return false;
  fs.mkdirSync(path.dirname(dest), { recursive: true });
  fs.copyFileSync(src, dest);
  return true;
}

/** Favicon e iconos PWA = logo RAI pequeño (flutter_launcher_icons). */
function applyRaiWebBranding(out) {
  let favSrc = path.join(webDir, "favicon.png");
  if (!fs.existsSync(favSrc) || fs.statSync(favSrc).size > 200_000) {
    console.log("[prepare-hosting] Regenerando iconos web…");
    execSync("node scripts/sync-web-branding.js", { cwd: root, stdio: "inherit" });
  }

  favSrc = path.join(webDir, "favicon.png");
  if (!fs.existsSync(favSrc)) {
    console.error("[prepare-hosting] Falta web/favicon.png");
    process.exit(1);
  }

  const favBytes = fs.statSync(favSrc).size;
  if (favBytes < 400) {
    console.error(
      `[prepare-hosting] ERROR: favicon.png demasiado pequeño (${favBytes} B) — parece Flutter default.`
    );
    process.exit(1);
  }

  const iconsDir = path.join(out, "icons");
  fs.mkdirSync(iconsDir, { recursive: true });

  cpFile(favSrc, path.join(out, "favicon.png"));
  cpFile(favSrc, path.join(out, "favicon.ico"));
  cpFile(favSrc, path.join(out, "favicon-rai.png"));
  cpFile(favSrc, path.join(iconsDir, "rai-tab.png"));

  for (const name of [
    "Icon-192.png",
    "Icon-512.png",
    "Icon-maskable-192.png",
    "Icon-maskable-512.png",
  ]) {
    cpFile(path.join(webDir, "icons", name), path.join(iconsDir, name));
  }

  console.log(`[prepare-hosting] Favicon RAI → build/web (${favBytes} bytes).`);
}

/** Rompe caché del favicon Flutter (Chrome guarda /favicon.ico años). */
function patchIndexHtmlFaviconCache(out) {
  const indexPath = path.join(out, "index.html");
  const favSrc = path.join(out, "favicon.png");
  if (!fs.existsSync(indexPath) || !fs.existsSync(favSrc)) return;
  const stamp = `rai${Date.now()}`;
  const dataUri = `data:image/png;base64,${fs.readFileSync(favSrc).toString("base64")}`;
  let html = fs.readFileSync(indexPath, "utf8");

  // Inline primero: va dentro de index.html (no-cache) y no depende de favicon.ico cacheado.
  const faviconBlock = `  <!-- RAI_FAVICON_START — icono pestaña navegador (no AppBar) -->
  <link rel="icon" type="image/png" href="${dataUri}">
  <link rel="shortcut icon" type="image/png" href="${dataUri}">
  <link rel="icon" type="image/png" sizes="32x32" href="icons/rai-tab.png?v=${stamp}">
  <link rel="icon" type="image/png" sizes="192x192" href="icons/Icon-192.png?v=${stamp}">
  <link rel="apple-touch-icon" href="icons/Icon-192.png?v=${stamp}">`;

  if (html.includes("RAI_FAVICON_START")) {
    html = html.replace(
      /<!-- RAI_FAVICON_START[\s\S]*?<!-- RAI_FAVICON_END -->/,
      faviconBlock.trimEnd() + "\n  <!-- RAI_FAVICON_END -->"
    );
  } else if (html.includes("<!-- Favicon RAI")) {
    html = html.replace(
      /<!-- Favicon RAI[\s\S]*?(?=\n  <title>)/,
      faviconBlock
    );
  } else {
    html = html.replace("<title>", `${faviconBlock}\n\n  <title>`);
  }

  html = html.replace(/flutter_bootstrap\.js(\?[^\s"']*)?/g, `flutter_bootstrap.js?v=${stamp}`);
  fs.writeFileSync(indexPath, html);
  console.log(
    `[prepare-hosting] index.html favicon inline RAI + icons/rai-tab.png?v=${stamp}`
  );
}

if (!fs.existsSync(publicDir)) {
  console.error("[prepare-hosting] Falta carpeta public/");
  process.exit(1);
}

const hadFlutterBuild =
  fs.existsSync(outDir) &&
  (fs.existsSync(path.join(outDir, "flutter_bootstrap.js")) ||
    fs.existsSync(path.join(outDir, "main.dart.js")) ||
    fs.existsSync(path.join(outDir, "index.html")));

if (!fs.existsSync(outDir)) {
  fs.mkdirSync(outDir, { recursive: true });
}

cpR(publicDir, outDir);
applyRaiWebBranding(outDir);
patchIndexHtmlFaviconCache(outDir);

/**
 * public/empresas es un HTML stub de redirect. Si queda en build/web, Firebase
 * sirve ese archivo (no el rewrite a la SPA) y /empresas no carga Flutter.
 */
function removeEmpresasStub(out) {
  const empresasDir = path.join(out, "empresas");
  if (!fs.existsSync(empresasDir)) return;
  fs.rmSync(empresasDir, { recursive: true, force: true });
  console.log(
    "[prepare-hosting] Quitado stub public/empresas → rewrite SPA /empresas.",
  );
}

/** Evita que 404.html (Flutter SPA) se sirva para rutas estáticas de descarga. */
function ensureDescargaStatic(out) {
  const descargaIndex = path.join(out, "descarga", "index.html");
  if (!fs.existsSync(descargaIndex)) return;
  const stamp = Date.now();
  let html = fs.readFileSync(descargaIndex, "utf8");
  if (!html.includes("RAI_DESCARGA_BUILD")) {
    html = html.replace(
      "<title>",
      `<!-- RAI_DESCARGA_BUILD ${stamp} -->\n  <title>`,
    );
    fs.writeFileSync(descargaIndex, html);
  }
  console.log("[prepare-hosting] descarga/index.html listo para móvil.");
}

/**
 * AZUL / validación: la raíz debe ser la landing estática (ecommerce), no el shell Flutter.
 * Firebase Hosting sirve index.html antes que rewrites; preservamos Flutter en rai-spa-index.html.
 */
function promoteEcommerceRootLanding(out, hadFlutterBuild) {
  const ecommerceIndex = path.join(out, "ecommerce", "index.html");
  const rootIndex = path.join(out, "index.html");
  const spaIndex = path.join(out, "rai-spa-index.html");
  if (!fs.existsSync(ecommerceIndex)) return;

  if (fs.existsSync(rootIndex)) {
    const html = fs.readFileSync(rootIndex, "utf8");
    const isFlutterShell =
      html.includes("flutter_bootstrap") || html.includes("main.dart.js");
    if (isFlutterShell && !fs.existsSync(spaIndex)) {
      fs.copyFileSync(rootIndex, spaIndex);
      console.log(
        "[prepare-hosting] Flutter admin/web preservado en rai-spa-index.html.",
      );
    }
  }

  fs.copyFileSync(ecommerceIndex, rootIndex);
  console.log("[prepare-hosting] Raíz / ← ecommerce/index.html (actualizado).");
}

/** SPA: Firebase sirve 404.html en rutas sin archivo; copiar shell Flutter si existe. */
function ensureSpa404Fallback(out) {
  const spaPath = path.join(out, "rai-spa-index.html");
  const indexPath = path.join(out, "index.html");
  const notFoundPath = path.join(out, "404.html");
  const src = fs.existsSync(spaPath) ? spaPath : indexPath;
  if (!fs.existsSync(src)) return;
  fs.copyFileSync(src, notFoundPath);
  console.log(
    `[prepare-hosting] 404.html ← ${fs.existsSync(spaPath) ? "rai-spa-index.html" : "index.html"} (SPA).`,
  );
}

/** Términos: texto completo en HTML (sin depender de fetch / service worker Flutter). */
function inlineTerminosLegales(out) {
  const termsTxt = path.join(out, "legal", "terminos", "terms-v2.0.txt");
  const termsHtml = path.join(out, "legal", "terminos", "index.html");
  if (!fs.existsSync(termsTxt) || !fs.existsSync(termsHtml)) return;
  const text = fs.readFileSync(termsTxt, "utf8");
  let html = fs.readFileSync(termsHtml, "utf8");
  const escaped = text
    .replace(/&/g, "&amp;")
    .replace(/</g, "&lt;")
    .replace(/>/g, "&gt;");
  html = html.replace(
    /<pre id="terms-body"[^>]*>[\s\S]*?<\/pre>/,
    `<pre id="terms-body" class="terms-pre" aria-label="Texto completo de términos">${escaped}</pre>`,
  );
  html = html.replace(
    /<script>\s*\n?\s*fetch\('\/legal\/terminos\/terms-v2\.0\.txt'[\s\S]*?<\/script>\s*/m,
    "",
  );
  fs.writeFileSync(termsHtml, html);
  console.log("[prepare-hosting] Términos inline en legal/terminos/index.html.");
}

removeEmpresasStub(outDir);
ensureDescargaStatic(outDir);
inlineTerminosLegales(outDir);
promoteEcommerceRootLanding(outDir, hadFlutterBuild);
ensureSpa404Fallback(outDir);

if (hadFlutterBuild) {
  console.log("[prepare-hosting] OK: public/ fusionado en build/web (Flutter web existente).");
} else if (
  fs.existsSync(path.join(outDir, "index.html")) ||
  fs.existsSync(path.join(outDir, "pool", "index.html"))
) {
  console.warn(
    "[prepare-hosting] AVISO: build/web sin app Flutter completa. Ejecutá:\n" +
      "  node scripts/sync-web-branding.js\n" +
      "  flutter build web --release\n" +
      "  firebase deploy --only hosting"
  );
  console.log("[prepare-hosting] OK: build/web creado desde public/ (mínimo).");
} else {
  console.error("[prepare-hosting] build/web vacío tras copiar public/");
  process.exit(1);
}
