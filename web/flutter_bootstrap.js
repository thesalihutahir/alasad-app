{{flutter_js}}
{{flutter_build_config}}

// Starts the app, then fades out the loading logo. (Our own sw.js handles
// offline use, so Flutter's service worker is not used.)
_flutter.loader.load({
  onEntrypointLoaded: async function (engineInitializer) {
    const appRunner = await engineInitializer.initializeEngine();
    await appRunner.runApp();
    const boot = document.getElementById('aef-boot');
    if (boot) {
      boot.style.opacity = '0';
      setTimeout(function () { boot.remove(); }, 450);
    }
  },
});
