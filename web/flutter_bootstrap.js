{{flutter_js}}
{{flutter_build_config}}

// No service worker (no serviceWorkerSettings): the site is always the
// newest build, never a stale cached one (docs/NOTES.md). The first picture
// (#ff in index.html) lies behind the app, which paints over it. It goes a
// while after the first frame: a slow phone shows that frame seconds after
// Flutter says so.
const dropFirstPicture = () => document.getElementById('ff')?.remove();
window.addEventListener('flutter-first-frame', () => {
  document.documentElement.dataset.app = 'on';
  setTimeout(dropFirstPicture, 20000);
}, { once: true });
_flutter.loader.load({
  onEntrypointLoaded: async (engineInitializer) => {
    const appRunner = await engineInitializer.initializeEngine();
    await appRunner.runApp();
  },
});
