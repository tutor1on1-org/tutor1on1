(() => {
  'use strict';

  const legacyFlutterCaches = [
    'flutter-app-manifest',
    'flutter-temp-cache',
    'flutter-app-cache',
  ];

  async function removeLegacyFlutterOfflineState() {
    const appSegment = new URL(document.baseURI).pathname.split('/').find(Boolean);
    const marker = `tutor-legacy-worker-cleaned:${appSegment || 'root'}:agent-only`;
    if (window.localStorage.getItem(marker) === '1') return;
    if ('caches' in window) {
      await Promise.all(
        legacyFlutterCaches.map((cacheName) => caches.delete(cacheName)),
      );
    }

    if ('serviceWorker' in navigator) {
      // The base href may be release-specific; remove the stable first-level
      // app scope (/app/ or /agent/) and any child-scope worker.
      const basePath = new URL(document.baseURI).pathname;
      const appSegment = basePath.split('/').find((part) => part.length > 0);
      const stableScopePath = appSegment ? `/${appSegment}/` : '/';
      const appScope = new URL(stableScopePath, window.location.origin).href;
      const retiredScope = new URL('/app/', window.location.origin).href;
      const registrations = await navigator.serviceWorker.getRegistrations();
      await Promise.all(
        registrations
          .filter((registration) => registration.scope.startsWith(appScope) ||
            registration.scope.startsWith(retiredScope))
          .map((registration) => registration.unregister()),
      );
    }
    window.localStorage.setItem(marker, '1');
  }

  let flutterLoadStarted = false;
  function loadFlutter() {
    if (flutterLoadStarted) {
      return;
    }
    flutterLoadStarted = true;
    const script = document.createElement('script');
    script.src = 'flutter_bootstrap.js';
    script.async = true;
    script.onerror = showLoadingError;
    document.body.appendChild(script);
  }

  function showLoadingError() {
    const loading = document.getElementById('app-loading');
    if (!loading) return;
    loading.replaceChildren();
    const message = document.createElement('span');
    message.textContent = 'Unable to load the app.';
    const retry = document.createElement('button');
    retry.textContent = 'Retry';
    retry.onclick = () => window.location.reload();
    loading.append(message, retry);
  }
  window.tutorLoadingFailed = showLoadingError;
  window.addEventListener('error', (event) => {
    if (event.error || event.target instanceof HTMLScriptElement) {
      showLoadingError();
    }
  }, true);
  window.addEventListener('flutter-first-frame', () => {
    performance.mark('tutor.startup.first_frame');
    document.getElementById('app-loading')?.remove();
  }, { once: true });

  // Versioned runtime assets can load while obsolete offline state is removed.
  loadFlutter();
  removeLegacyFlutterOfflineState()
    .catch((error) => {
      console.warn('Could not remove legacy Flutter offline state.', error);
    });
})();
