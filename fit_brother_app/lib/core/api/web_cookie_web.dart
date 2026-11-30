import 'dart:js_interop';

@JS('document')
external _JsDocument get _document;

@JS('navigator')
external _JsNavigator? get _navigator;

extension type _JsDocument(JSObject _) implements JSObject {
  external String get cookie;
}

extension type _JsNavigator(JSObject _) implements JSObject {
  external _JsServiceWorkerContainer? get serviceWorker;
}

extension type _JsServiceWorkerContainer(JSObject _) implements JSObject {
  external _JsServiceWorker? get controller;
}

extension type _JsServiceWorker(JSObject _) implements JSObject {
  external void postMessage(JSAny? message);
}

String? readBrowserCookie(String name) {
  final raw = _document.cookie;
  if (raw.isEmpty) return null;

  for (final part in raw.split(';')) {
    final trimmed = part.trim();
    final sepIndex = trimmed.indexOf('=');
    if (sepIndex <= 0) continue;
    final cookieName = trimmed.substring(0, sepIndex).trim();
    if (cookieName == name) {
      return Uri.decodeComponent(trimmed.substring(sepIndex + 1).trim());
    }
  }
  return null;
}

void clearServiceWorkerCaches() {
  try {
    final controller = _navigator?.serviceWorker?.controller;
    if (controller != null) {
      controller.postMessage({'type': 'CLEAR_AUTH_CACHE'}.jsify());
    }
  } catch (_) {}
}
