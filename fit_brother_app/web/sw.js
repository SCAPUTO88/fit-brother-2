const SHELL_CACHE = 'fit-brother-shell-v8';

const STATIC_SHELL_ASSETS = [
  './',
  'index.html',
  'manifest.json',
  'favicon.png',
  'icons/Icon-192.png',
  'icons/Icon-512.png',
  'icons/Icon-maskable-192.png',
  'icons/Icon-maskable-512.png',
  'flutter_bootstrap.js',
  'main.dart.js',
];

const SENSITIVE_PATH_PATTERN = /^\/(v1|api|auth|storage)(\/|$)|\/(v1|api|auth|storage)\//i;

const SENSITIVE_QUERY_PARAMS = new Set([
  'x-amz-signature',
  'x-amz-credential',
  'x-amz-security-token',
  'x-amz-algorithm',
  'x-amz-date',
  'x-amz-signedheaders',
  'signature',
  'sig',
  'token',
  'expires',
  'awsaccesskeyid',
]);

function isSensitiveOrUncacheableRequest(request, url) {
  if (!request || request.method !== 'GET') {
    return true;
  }

  if (!url || url.origin !== self.location.origin) {
    return true;
  }

  if (
    request.headers.has('authorization') ||
    request.headers.has('x-csrf-token') ||
    request.headers.has('cookie')
  ) {
    return true;
  }

  if (SENSITIVE_PATH_PATTERN.test(url.pathname)) {
    return true;
  }

  for (const key of url.searchParams.keys()) {
    if (SENSITIVE_QUERY_PARAMS.has(key.toLowerCase())) {
      return true;
    }
  }

  return false;
}

self.addEventListener('install', (event) => {
  event.waitUntil(
    caches.open(SHELL_CACHE).then((cache) =>
      Promise.all(
        STATIC_SHELL_ASSETS.map((asset) => cache.add(asset).catch(() => null))
      )
    )
  );
  self.skipWaiting();
});

self.addEventListener('activate', (event) => {
  event.waitUntil(
    caches
      .keys()
      .then((keys) =>
        Promise.all(
          keys
            .filter((key) => key !== SHELL_CACHE)
            .map((key) => caches.delete(key))
        )
      )
      .then(() => self.clients.claim())
  );
});

self.addEventListener('fetch', (event) => {
  const request = event.request;
  let url;
  try {
    url = new URL(request.url);
  } catch (_) {
    return;
  }

  // Bypass completo para APIs autenticadas, cookies, CSRF, mutacoes,
  // origens externas (ex.: Cloudflare R2) e URLs assinadas.
  if (isSensitiveOrUncacheableRequest(request, url)) {
    return;
  }

  // Navegacao HTML usa network-first com fallback para shell offline.
  if (request.mode === 'navigate') {
    event.respondWith(
      fetch(request)
        .then((response) => {
          if (
            response &&
            response.ok &&
            response.type === 'basic' &&
            !response.headers.has('set-cookie')
          ) {
            const copy = response.clone();
            caches.open(SHELL_CACHE).then((cache) => cache.put(request, copy));
          }
          return response;
        })
        .catch(() => caches.match('index.html'))
    );
    return;
  }

  // Assets estaticos do shell aplicam cache-first com revalidacao segura.
  event.respondWith(
    caches.match(request).then((cached) => {
      if (cached) {
        return cached;
      }
      return fetch(request).then((response) => {
        if (
          response &&
          response.ok &&
          response.type === 'basic' &&
          !response.headers.has('set-cookie')
        ) {
          const copy = response.clone();
          caches.open(SHELL_CACHE).then((cache) => cache.put(request, copy));
        }
        return response;
      });
    })
  );
});

self.addEventListener('message', (event) => {
  const data = event.data;
  const shouldClear =
    data === 'CLEAR_AUTH_CACHE' ||
    (data && typeof data === 'object' && data.type === 'CLEAR_AUTH_CACHE');

  if (shouldClear) {
    event.waitUntil(
      caches
        .keys()
        .then((keys) => Promise.all(keys.map((key) => caches.delete(key))))
    );
  }
});
