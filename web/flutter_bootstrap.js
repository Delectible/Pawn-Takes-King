{{flutter_js}}
{{flutter_build_config}}

// No service worker of Flutter's (no serviceWorkerSettings): ours is sw.js,
// and never gives an old build when there's a connection (docs/NOTES.md). The first picture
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
