// What the site tells the browser about itself, for tool/deploy.js and
// tool/serve.js. The rules (Content-Security-Policy) are a second lock on
// your games: even a script that slipped in couldn't load from, or send to,
// anywhere but the places named here.
const c = require('crypto');
exports.headers = html => {
  // Scripts written into the page itself are let in one by one.
  const own = [...html.matchAll(/<script>([\s\S]*?)<\/script>/g)].map(m => `'sha256-${c.createHash('sha256').update(m[1]).digest('base64')}'`);
  const google = 'https://www.gstatic.com', fonts = 'https://fonts.gstatic.com'; // Flutter's drawing engine; letters our fonts lack
  return {
    'Cross-Origin-Opener-Policy': 'same-origin', 'Cross-Origin-Embedder-Policy': 'credentialless', 'X-Content-Type-Options': 'nosniff',
    'Referrer-Policy': 'strict-origin-when-cross-origin', 'X-Robots-Tag': 'noindex', 'Strict-Transport-Security': 'max-age=31536000',
    'Permissions-Policy': 'camera=(), microphone=(), geolocation=(), payment=(), usb=()',
    'Content-Security-Policy': [
      "default-src 'none'", `script-src 'self' 'wasm-unsafe-eval' blob: ${google} ${own.join(' ')}`, "worker-src 'self' blob:",
      `connect-src 'self' https://api.chess.com ${google} ${fonts}`, `font-src 'self' ${fonts}`, "img-src 'self' data: blob:", "style-src 'self' 'unsafe-inline'",
      "manifest-src 'self'", "base-uri 'self'", "form-action 'none'", "frame-ancestors 'self' https://dingodigital.app",
    ].join('; '),
  };
};
