import 'package:flutter/material.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:flutter_math_fork/flutter_math.dart';
import 'package:markdown/markdown.dart' as md;

import '../../services/browser_window.dart';

/// Renders authored course documents, including Markdown and TeX formulas.
class CourseMarkdownView extends StatelessWidget {
  const CourseMarkdownView({super.key, required this.content});

  final String content;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final body = (theme.textTheme.bodyLarge ?? const TextStyle(fontSize: 16))
        .copyWith(height: 1.55);
    final styles = MarkdownStyleSheet.fromTheme(theme).copyWith(
      p: body,
      h1: body.copyWith(fontSize: 28, fontWeight: FontWeight.bold),
      h2: body.copyWith(fontSize: 24, fontWeight: FontWeight.bold),
      h3: body.copyWith(fontSize: 21, fontWeight: FontWeight.w600),
      h4: body.copyWith(fontSize: 18, fontWeight: FontWeight.w600),
      h5: body.copyWith(fontWeight: FontWeight.w600),
      h6: body.copyWith(fontWeight: FontWeight.w600),
      blockSpacing: 16,
      listBullet: body,
      blockquote: body,
      tableBody: body,
      tableHead: body.copyWith(fontWeight: FontWeight.w600),
      tableColumnWidth: const IntrinsicColumnWidth(),
      tableCellsPadding: const EdgeInsets.all(12),
      code: body.copyWith(
        fontFamily: 'monospace',
        fontSize: 14,
        backgroundColor: theme.colorScheme.surfaceContainerHighest,
      ),
    );
    return LayoutBuilder(
      builder: (context, constraints) => MarkdownBody(
        data: content,
        selectable: true,
        styleSheet: styles,
        extensionSet: md.ExtensionSet.gitHubFlavored,
        inlineSyntaxes: [_CourseMathInlineSyntax()],
        blockSyntaxes: [_CourseMathBlockSyntax()],
        builders: {
          'course-math': _CourseMathBuilder(constraints.maxWidth),
          'course-math-block': _CourseMathBuilder(
            constraints.maxWidth,
            block: true,
          ),
        },
        onTapLink: (text, href, title) {
          final uri = Uri.tryParse(href ?? '');
          if (uri != null &&
              const ['https', 'http', 'mailto'].contains(uri.scheme)) {
            openBrowserWindow(uri.toString());
          }
        },
      ),
    );
  }
}

// Parse math before Markdown can interpret TeX backslashes and underscores.
// Single-dollar formulas stay on one line and exclude ordinary currency pairs.
class _CourseMathInlineSyntax extends md.InlineSyntax {
  _CourseMathInlineSyntax()
      : super(
          r'\$\$[\s\S]+?\$\$|\\\([\s\S]+?\\\)|\\\[[\s\S]+?\\\]|'
          r'\$(?!\s)(?:\\.|[^\$\n])+?(?<!\s)\$(?!\d)',
        );

  @override
  bool onMatch(md.InlineParser parser, Match match) {
    final raw = match.group(0)!;
    final display = raw.startsWith(r'$$') || raw.startsWith(r'\[');
    final delimiterLength = raw.startsWith(r'$') && !display ? 1 : 2;
    final element = md.Element.text(
      'course-math',
      raw.substring(delimiterLength, raw.length - delimiterLength),
    );
    element.attributes['display'] = display.toString();
    element.attributes['raw'] = raw;
    parser.addNode(element);
    return true;
  }
}

class _CourseMathBlockSyntax extends md.BlockSyntax {
  @override
  RegExp get pattern => RegExp(r'^\s*(\$\$|\\\[)\s*$');

  @override
  md.Node parse(md.BlockParser parser) {
    final opening = parser.current.content.trim();
    final closing = opening == r'$$' ? r'$$' : r'\]';
    final lines = <String>[];
    var offset = 1;
    while (parser.peek(offset) != null &&
        parser.peek(offset)!.content.trim() != closing) {
      lines.add(parser.peek(offset)!.content);
      offset++;
    }
    if (parser.peek(offset) == null) {
      final literal = md.Element.text('p', parser.current.content);
      parser.advance();
      return literal;
    }
    for (var i = 0; i <= offset; i++) {
      parser.advance();
    }
    final element = md.Element.text('course-math-block', lines.join('\n'));
    element.attributes['display'] = 'true';
    element.attributes['raw'] = '$opening\n${lines.join('\n')}\n$closing';
    return element;
  }
}

class _CourseMathBuilder extends MarkdownElementBuilder {
  _CourseMathBuilder(this.maxWidth, {this.block = false});

  final double maxWidth;
  final bool block;

  @override
  bool isBlockElement() => block;

  @override
  Widget visitElementAfterWithContext(
    BuildContext context,
    md.Element element,
    TextStyle? preferredStyle,
    TextStyle? parentStyle,
  ) {
    final style =
        preferredStyle ?? parentStyle ?? Theme.of(context).textTheme.bodyLarge;
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Math.tex(
          element.textContent,
          textStyle: style,
          mathStyle: element.attributes['display'] == 'true'
              ? MathStyle.display
              : MathStyle.text,
          onErrorFallback: (_) =>
              Text(element.attributes['raw']!, style: style),
        ),
      ),
    );
  }
}
