{{flutter_js}}
{{flutter_build_config}}

// Run the app inside the phone screen drawn by index.html instead of taking
// over the whole page. On small screens that element fills the viewport, so
// phones still get the app full screen.
_flutter.loader.load({
  onEntrypointLoaded: async (engineInitializer) => {
    const appRunner = await engineInitializer.initializeEngine({
      hostElement: document.getElementById('app-host'),
    });
    await appRunner.runApp();
  },
});
