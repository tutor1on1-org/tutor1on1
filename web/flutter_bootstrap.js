{{flutter_js}}
{{flutter_build_config}}

performance.mark('tutor.startup.runtime.start');
_flutter.loader.load({
  onEntrypointLoaded: async (engineInitializer) => {
    try {
      performance.mark('tutor.startup.runtime.end');
      performance.measure('tutor.startup.runtime', 'tutor.startup.runtime.start', 'tutor.startup.runtime.end');
      performance.mark('tutor.startup.engine.start');
      const appRunner = await engineInitializer.initializeEngine();
      performance.mark('tutor.startup.engine.end');
      performance.measure('tutor.startup.engine', 'tutor.startup.engine.start', 'tutor.startup.engine.end');
      await appRunner.runApp();
    } catch (error) {
      console.error('Application startup failed.', error);
      window.tutorLoadingFailed?.();
    }
  },
}).catch((error) => {
  console.error('Application loading failed.', error);
  window.tutorLoadingFailed?.();
});
