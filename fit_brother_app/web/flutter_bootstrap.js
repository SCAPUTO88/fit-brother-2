{{flutter_js}}
{{flutter_build_config}}

// Registra Service Worker customizado e endurecido (ADR-008 / Seguranca PWA),
// evitando cache de endpoints autenticados (/v1/*, /auth/*) e URLs assinadas.
if ('serviceWorker' in navigator) {
  window.addEventListener('load', function () {
    navigator.serviceWorker.register('./sw.js', { scope: './' }).catch(function () {});
  });
}

_flutter.loader.load();
