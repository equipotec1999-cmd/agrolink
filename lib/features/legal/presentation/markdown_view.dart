import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text.dart';

/// Lector de Markdown sencillo para los textos legales: títulos (#, ##), listas
/// (- y 1.), párrafos y **negritas**. No hace falta un paquete para esto.
class MarkdownView extends StatelessWidget {
  const MarkdownView(this.source, {super.key});
  final String source;

  static final _numbered = RegExp(r'^(\d+)\.\s+(.*)$');

  @override
  Widget build(BuildContext context) {
    final children = <Widget>[];
    final paragraph = <String>[];

    void flush() {
      if (paragraph.isEmpty) return;
      children.add(Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Text.rich(_inline(paragraph.join(' '), AppText.bodyText)),
      ));
      paragraph.clear();
    }

    for (final raw in source.split('\n')) {
      final line = raw.trimRight();
      if (line.trim().isEmpty) {
        flush();
      } else if (line.startsWith('# ')) {
        flush();
        children.add(Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Text(line.substring(2), style: AppText.h2.copyWith(color: AppColors.lime)),
        ));
      } else if (line.startsWith('## ')) {
        flush();
        children.add(Padding(
          padding: const EdgeInsets.only(top: 14, bottom: 8),
          child: Text(line.substring(3), style: AppText.h3.copyWith(color: AppColors.lime)),
        ));
      } else if (line.startsWith('- ')) {
        flush();
        children.add(_item('•', line.substring(2)));
      } else if (_numbered.hasMatch(line)) {
        flush();
        final m = _numbered.firstMatch(line)!;
        children.add(_item('${m.group(1)}.', m.group(2)!));
      } else {
        paragraph.add(line.trim());
      }
    }
    flush();

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: children);
  }

  Widget _item(String bullet, String text) => Padding(
        padding: const EdgeInsets.only(bottom: 8, left: 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(width: 22, child: Text(bullet, style: AppText.bodyStrong.copyWith(color: AppColors.leaf))),
            Expanded(child: Text.rich(_inline(text, AppText.bodyText))),
          ],
        ),
      );

  /// **negritas** dentro de una línea.
  TextSpan _inline(String text, TextStyle base) {
    final parts = text.split('**');
    return TextSpan(
      style: base,
      children: [
        for (var i = 0; i < parts.length; i++)
          TextSpan(
            text: parts[i],
            style: i.isOdd ? const TextStyle(fontWeight: FontWeight.w800, color: Colors.white) : null,
          ),
      ],
    );
  }
}
