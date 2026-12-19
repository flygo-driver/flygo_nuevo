// ignore_for_file: avoid_web_libraries_in_flutter

import 'dart:html' as html;

/// Path real del navegador (Flutter Web).
String raiWebBrowserPath() {
  try {
    final p = html.window.location.pathname;
    if (p != null && p.isNotEmpty) return p;
  } catch (_) {}
  return Uri.base.path;
}

void raiWebOnPathChange(void Function() onChange) {
  html.window.onPopState.listen((_) => onChange());
}