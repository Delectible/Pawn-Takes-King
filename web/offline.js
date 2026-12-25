// Keeps the app for use without a connection (sw.js), and knows how this
// browser puts it on the home screen. The app asks through window.ptk.
(function () {
  const ua = navigator.userAgent, can = 'serviceWorker' in navigator;
  const tell = () => window.dispatchEvent(new Event('ptk'));
  let ask = null, added = false;
  window.addEventListener('beforeinstallprompt', e => { e.preventDefault(); ask = e; tell(); });
  window.addEventListener('appinstalled', () => { added = true; ask = null; tell(); });
  const ptk = window.ptk = {
    // '' can't tell (or can't be done), 'no' not stored yet, 'yes' ready.
    offline: can ? 'no' : '',
    // How to add it here: 'android' or 'desktop' with one press, 'ios',
    // 'ios-other', 'firefox' or 'mac' by hand, '' not at all or already done.
    way() {
      const apart = ['standalone', 'minimal-ui', 'fullscreen', 'window-controls-overlay'].some(m => matchMedia(`(display-mode: ${m})`).matches);
      if (added || apart || navigator.standalone || window !== window.top) return '';
      if (ask) return /Android/.test(ua) ? 'android' : 'desktop';
      if (/iPhone|iPad|iPod/.test(ua) || (/Macintosh/.test(ua) && navigator.maxTouchPoints > 1)) {
        // Inside another app, such as Instagram, it isn't offered.
        if (!/Safari\//.test(ua) || /FBAN|FBAV|Instagram|Line\//.test(ua)) return '';
        return /CriOS|FxiOS|EdgiOS/.test(ua) ? 'ios-other' : 'ios';
      }
      if (/Android/.test(ua)) return /Firefox\//.test(ua) ? 'firefox' : '';
      const v = /Macintosh.*Version\/(\d+).*Safari\//.exec(ua);
      return v && +v[1] >= 17 ? 'mac' : '';
    },
    async add() {
      const e = ask;
      if (!e) return false;
      ask = null; // The browser lets it be used once.
      await e.prompt();
      const yes = (await e.userChoice).outcome === 'accepted';
      if (yes) added = true;
      tell();
      return yes;
    },
  };
  if (!can) return;
  const sw = navigator.serviceWorker;
  sw.addEventListener('message', e => { if (e.data.ready !== undefined) { ptk.offline = e.data.ready ? 'yes' : 'no'; tell(); } });
  const used = () => sw.controller && sw.controller.postMessage({ used: performance.getEntriesByType('resource').map(r => r.name) });
  // Once the app is up: starting comes first, and a new version only takes
  // over when nothing of the old one is still loading.
  window.addEventListener('flutter-first-frame', () => setTimeout(async () => {
    sw.addEventListener('controllerchange', used);
    try {
      const reg = await sw.register('sw.js', { updateViaCache: 'none' });
      const go = () => reg.waiting && reg.waiting.postMessage({ go: true });
      const watch = w => w && w.addEventListener('statechange', go);
      watch(reg.installing);
      reg.addEventListener('updatefound', () => watch(reg.installing));
      go();
      used();
    } catch (e) { console.warn('offline: ' + e); }
  }, 4000), { once: true });
})();
