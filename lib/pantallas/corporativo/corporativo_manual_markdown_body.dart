import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flygo_nuevo/pantallas/corporativo/corporativo_ui.dart';
import 'package:url_launcher/url_launcher.dart';

/// Renderizado ligero de Markdown (manual encargado embebido en assets).
class CorporativoManualMarkdownBody extends StatelessWidget {
  const CorporativoManualMarkdownBody({
    super.key,
    required this.markdown,
  });

  final String markdown;

  static final _linkRe = RegExp(r'\[([^\]]+)\]\(([^)]+)\)');
  static final _boldRe = RegExp(r'\*\*([^*]+)\*\*');

  @override
  Widget build(BuildContext context) {
    final p = context.corporativoPalette;
    final lines = markdown.split('\n');
    final children = <Widget>[];
    var i = 0;
    while (i < lines.length) {
      final line = lines[i];
      final trimmed = line.trim();
      if (trimmed.isEmpty) {
        children.add(const SizedBox(height: 10));
        i++;
        continue;
      }
      if (trimmed.startsWith('### ')) {
        children.add(_heading(trimmed.substring(4), p.onCard, 16, FontWeight.w700));
        i++;
        continue;
      }
      if (trimmed.startsWith('## ')) {
        children.add(_heading(trimmed.substring(3), p.onCard, 18, FontWeight.w800));
        i++;
        continue;
      }
      if (trimmed.startsWith('# ')) {
        children.add(_heading(trimmed.substring(2), p.primary, 22, FontWeight.w900));
        i++;
        continue;
      }
      if (trimmed == '---') {
        children.add(Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Divider(color: p.cardBorder),
        ));
        i++;
        continue;
      }
      if (trimmed.startsWith('- ') || trimmed.startsWith('* ')) {
        final bullets = <String>[];
        while (i < lines.length) {
          final t = lines[i].trim();
          if (!t.startsWith('- ') && !t.startsWith('* ')) break;
          bullets.add(t.substring(2));
          i++;
        }
        children.add(_bulletList(context, bullets, p));
        continue;
      }
      if (RegExp(r'^\d+\.\s').hasMatch(trimmed)) {
        final items = <String>[];
        while (i < lines.length) {
          final t = lines[i].trim();
          final m = RegExp(r'^(\d+)\.\s+(.*)$').firstMatch(t);
          if (m == null) break;
          items.add(m.group(2) ?? '');
          i++;
        }
        children.add(_orderedList(context, items, p));
        continue;
      }
      if (trimmed.startsWith('|')) {
        final tableLines = <String>[];
        while (i < lines.length && lines[i].trim().startsWith('|')) {
          tableLines.add(lines[i].trim());
          i++;
        }
        children.add(_simpleTable(tableLines, p));
        continue;
      }
      children.add(_paragraph(context, trimmed, p));
      i++;
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    );
  }

  Widget _heading(String text, Color color, double size, FontWeight w) {
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 6),
      child: Text(
        text,
        style: TextStyle(color: color, fontSize: size, fontWeight: w, height: 1.25),
      ),
    );
  }

  Widget _bulletList(
    BuildContext context,
    List<String> items,
    dynamic p,
  ) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6, left: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: items.map((item) {
          return Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('•  ', style: TextStyle(color: p.primary, fontSize: 15)),
                Expanded(child: _richLine(context, item, p)),
              ],
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _orderedList(
    BuildContext context,
    List<String> items,
    dynamic p,
  ) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6, left: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var n = 0; n < items.length; n++)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 22,
                    child: Text(
                      '${n + 1}.',
                      style: TextStyle(
                        color: p.primary,
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                      ),
                    ),
                  ),
                  Expanded(child: _richLine(context, items[n], p)),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _paragraph(BuildContext context, String text, dynamic p) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: _richLine(context, text, p),
    );
  }

  Widget _richLine(BuildContext context, String text, dynamic p) {
    if (!_linkRe.hasMatch(text) && !_boldRe.hasMatch(text)) {
      return SelectableText(
        text,
        style: TextStyle(color: p.onCard, fontSize: 15, height: 1.45),
      );
    }
    final spans = <InlineSpan>[];
    var rest = text;
    while (rest.isNotEmpty) {
      final linkM = _linkRe.firstMatch(rest);
      final boldM = _boldRe.firstMatch(rest);
      Match? first;
      var isLink = false;
      if (linkM != null && boldM != null) {
        if (linkM.start <= boldM.start) {
          first = linkM;
          isLink = true;
        } else {
          first = boldM;
        }
      } else if (linkM != null) {
        first = linkM;
        isLink = true;
      } else if (boldM != null) {
        first = boldM;
      }
      if (first == null) {
        spans.add(TextSpan(
          text: rest,
          style: TextStyle(color: p.onCard, fontSize: 15, height: 1.45),
        ));
        break;
      }
      if (first.start > 0) {
        spans.add(TextSpan(
          text: rest.substring(0, first.start),
          style: TextStyle(color: p.onCard, fontSize: 15, height: 1.45),
        ));
      }
      if (isLink) {
        final label = first.group(1) ?? '';
        final url = first.group(2) ?? '';
        spans.add(TextSpan(
          text: label,
          style: TextStyle(
            color: p.primary,
            fontSize: 15,
            decoration: TextDecoration.underline,
            fontWeight: FontWeight.w600,
          ),
          recognizer: TapGestureRecognizer()
            ..onTap = () => _openUrl(url),
        ));
        rest = rest.substring(first.end);
      } else {
        spans.add(TextSpan(
          text: first.group(1) ?? '',
          style: TextStyle(
            color: p.onCard,
            fontSize: 15,
            height: 1.45,
            fontWeight: FontWeight.w700,
          ),
        ));
        rest = rest.substring(first.end);
      }
    }
    return SelectableText.rich(
      TextSpan(children: spans),
    );
  }

  Future<void> _openUrl(String raw) async {
    final uri = Uri.tryParse(raw.trim());
    if (uri == null) return;
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  Widget _simpleTable(List<String> rows, dynamic p) {
    if (rows.length < 2) return const SizedBox.shrink();
    final dataRows = rows.where((r) => !r.contains('---')).toList();
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Table(
        border: TableBorder.all(color: p.cardBorder),
        defaultVerticalAlignment: TableCellVerticalAlignment.middle,
        children: dataRows.map((row) {
          final cells = row
              .split('|')
              .map((c) => c.trim())
              .where((c) => c.isNotEmpty)
              .toList();
          return TableRow(
            children: cells.map((c) {
              return Padding(
                padding: const EdgeInsets.all(8),
                child: Text(
                  c,
                  style: TextStyle(color: p.onCard, fontSize: 13),
                ),
              );
            }).toList(),
          );
        }).toList(),
      ),
    );
  }
}