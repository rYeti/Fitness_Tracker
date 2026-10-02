import 'dart:convert';
import 'dart:js_interop';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

@JS('forgeTextWrapProbe')
external set _probe(JSFunction f);

@JS('forgeRenderedTexts')
external set _rendered(JSFunction f);

const _enabled = bool.fromEnvironment('FORGE_TEXT_WRAP_PROBE');

String? _controlKind(Widget w) {
  if (w is ButtonStyleButton) return 'button';
  if (w is FloatingActionButton) return 'fab';
  if (w is NavigationDestination) return 'nav-destination';
  if (w is NavigationBar) return 'nav-bar';
  if (w is NavigationRail) return 'nav-rail';
  if (w is Tab) return 'tab';
  if (w is TabBar) return 'tab-bar';
  if (w is SegmentedButton) return 'segmented';
  if (w is RawChip || w is ChoiceChip || w is FilterChip || w is ActionChip || w is InputChip || w is Chip) return 'chip';
  if (w is PopupMenuItem) return 'menu-item';
  if (w is MenuItemButton) return 'menu-item';
  if (w is DropdownMenuItem) return 'dropdown-item';
  if (w is SnackBarAction) return 'snackbar-action';
  if (w is ListTile) return 'list-tile';
  if (w is InkWell || w is InkResponse) return 'inkwell';
  if (w is GestureDetector) return 'gesture';
  return null;
}

void installTextWrapProbe() {
  if (!_enabled) return;
  // Every text currently laid out, so a run can say which strings it actually
  // saw rather than which screens it believes it visited.
  _rendered = (() {
    final out = <String>{};
    void visit(Element e) {
      final w = e.widget;
      if (w is RichText) out.add(w.text.toPlainText());
      e.visitChildElements(visit);
    }
    final root = WidgetsBinding.instance.rootElement;
    if (root != null) visit(root);
    return jsonEncode(out.toList()).toJS;
  }).toJS;
  _probe = (() {
    final out = <Map<String, Object?>>[];
    void visit(Element e, List<String> controls) {
      final w = e.widget;
      final kind = _controlKind(w);
      final next = kind == null ? controls : [...controls, kind];
      final r = e.renderObject;
      if (w is RichText && r is RenderParagraph && r.attached && r.hasSize) {
        final text = r.text.toPlainText().trim();
        if (text.isNotEmpty) {
          final oneLineWidth = r.getMaxIntrinsicWidth(double.infinity);
          final oneLineHeight = r.getMinIntrinsicHeight(double.infinity);
          final wraps = r.size.height > oneLineHeight * 1.5;
          final clipped = !wraps && oneLineWidth > r.size.width + 0.5;
          if (wraps || clipped) {
            Offset o;
            try {
              o = r.localToGlobal(Offset.zero);
            } catch (_) {
              o = Offset.zero;
            }
            out.add({
              'text': text,
              'wraps': wraps,
              'clipped': clipped,
              'lines': (r.size.height / oneLineHeight).round(),
              'width': r.size.width.round(),
              'needs': oneLineWidth.ceil(),
              'x': o.dx.round(),
              'y': o.dy.round(),
              'controls': next,
              'maxLines': w.maxLines,
              'overflow': w.overflow.name,
              'softWrap': w.softWrap,
            });
          }
        }
      }
      e.visitChildElements((c) => visit(c, next));
    }

    final root = WidgetsBinding.instance.rootElement;
    if (root != null) visit(root, const []);
    return jsonEncode(out).toJS;
  }).toJS;
}
