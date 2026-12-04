// ignore: avoid_web_libraries_in_flutter
import 'dart:html' as html;
import 'dart:ui_web' as ui_web;

import 'package:material_ui/material_ui.dart';

int _viewCounter = 0;

Widget buildHtmlPreview(String htmlContent, String css) {
  final viewType = 'html-preview-${_viewCounter++}';
  final doc = htmlContent.contains('</head>')
      ? htmlContent.replaceFirst('</head>', '<style>$css</style></head>')
      : '<style>$css</style>$htmlContent';
  ui_web.platformViewRegistry.registerViewFactory(viewType, (int viewId) {
    final frame = html.IFrameElement()
      ..style.border = '0'
      ..style.width = '100%'
      ..style.height = '100%'
      ..srcdoc = doc;
    return frame;
  });
  return HtmlElementView(viewType: viewType);
}
