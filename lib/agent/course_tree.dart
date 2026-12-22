import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:graphview/GraphView.dart';

import '../models/skill_tree.dart';
import '../services/text_composition_guard.dart';
import '../ui/progress_display.dart';
import '../ui/widgets/pan_scroll_view.dart';
import 'api.dart';
import 'app.dart';
import 'view_preferences.dart';

/// The original course-tree presentation, fed only by server responses.
/// View preferences stay local; learning state comes only from the API.
class CourseTree extends StatefulWidget {
  const CourseTree({
    super.key,
    required this.course,
    required this.viewerId,
    required this.mistakes,
    required this.onOpen,
    required this.onRefresh,
  });

  final Json course;
  final int viewerId;
  final List<Json> mistakes;
  final ValueChanged<SkillNode> onOpen;
  final VoidCallback onRefresh;

  @override
  State<CourseTree> createState() => _CourseTreeState();
}

class _CourseTreeState extends State<CourseTree> with WidgetsBindingObserver {
  final _search = TextEditingController();
  final _searchFocus = FocusNode();
  late final TextCompositionGuard _composition;
  final _expanded = <String>{'math'};
  late SkillTreeParseResult _tree;
  late final BuchheimWalkerConfiguration _config;
  late final BuchheimWalkerAlgorithm _algorithm;
  String _query = '';
  String? _selected;
  int _level = 2;
  int? _year;
  final _percent = <String, double>{};
  final _lit = <String, bool>{};
  final _mistakes = <String, int>{};
  late final ScrollController _horizontalScroll;
  late final ScrollController _verticalScroll;
  late final ScrollController _detailsScroll;
  double _horizontalOffset = 0, _verticalOffset = 0, _detailsOffset = 0;

  String get _viewKey =>
      'tutor.tree_view.v1:${widget.viewerId}:${widget.course['id']}:${widget.course['student_id']}';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _config = BuchheimWalkerConfiguration()
      ..siblingSeparation = 30
      ..levelSeparation = 60
      ..subtreeSeparation = 30
      ..orientation = BuchheimWalkerConfiguration.ORIENTATION_TOP_BOTTOM;
    _algorithm = BuchheimWalkerAlgorithm(_config, TreeEdgeRenderer(_config));
    _readCourse();
    _setLevel(_level);
    final saved = _restoreView();
    _horizontalOffset = _savedOffset(saved['horizontalOffset']);
    _verticalOffset = _savedOffset(saved['verticalOffset']);
    _detailsOffset = _savedOffset(saved['detailsOffset']);
    _horizontalScroll = ScrollController(
        initialScrollOffset: _horizontalOffset, keepScrollOffset: false)
      ..addListener(() => _horizontalOffset = _horizontalScroll.offset);
    _verticalScroll = ScrollController(
        initialScrollOffset: _verticalOffset, keepScrollOffset: false)
      ..addListener(() => _verticalOffset = _verticalScroll.offset);
    _detailsScroll = ScrollController(
        initialScrollOffset: _detailsOffset, keepScrollOffset: false)
      ..addListener(() => _detailsOffset = _detailsScroll.offset);
    _composition = TextCompositionGuard(
        isFocused: () => _searchFocus.hasFocus, onEnd: _searchChanged);
    _search.addListener(_searchChanged);
  }

  double _savedOffset(dynamic value) =>
      value is num && value.isFinite ? value.toDouble().clamp(0, 1000000) : 0;

  Json _restoreView() {
    Json saved;
    try {
      saved = jsonDecode(readViewPreferences(_viewKey) ?? '{}') as Json;
    } catch (_) {
      return {};
    }
    if (saved['level'] is num)
      _level = integer(saved['level']).clamp(1, _maxDepth);
    if (saved['expanded'] is List) {
      _expanded
        ..clear()
        ..addAll((saved['expanded'] as List)
            .whereType<String>()
            .where((id) => id == 'math' || _tree.nodes.containsKey(id)));
    }
    if (saved['selected'] is String && _node(saved['selected']) != null)
      _selected = saved['selected'];
    if (saved['year'] is num && _years.contains(integer(saved['year'])))
      _year = integer(saved['year']);
    if (saved['search'] is String) {
      _query = saved['search'];
      _search.text = _query;
    }
    return saved;
  }

  void _saveView() {
    writeViewPreferences(
        _viewKey,
        jsonEncode({
          'level': _level,
          'expanded': _expanded.toList(),
          'selected': _selected,
          'year': _year,
          'search': _query,
          'horizontalOffset': _horizontalOffset,
          'verticalOffset': _verticalOffset,
          'detailsOffset': _detailsOffset,
        }));
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) _saveView();
  }

  @override
  void didUpdateWidget(covariant CourseTree oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.course != widget.course ||
        oldWidget.mistakes != widget.mistakes) {
      _readCourse();
    }
  }

  void _readCourse() {
    _tree = SkillTreeParser().parse(objects(widget.course['nodes']).map((node) {
      final title = text(node['title']);
      return '${node['id']} ${node['hidden'] == true ? '[hidden] ' : ''}'
          '${node['leaf'] == true ? '($title)' : title}';
    }).join('\n'));
    _tree.root.title = text(widget.course['title']);
    _level = _level.clamp(1, _maxDepth);
    _expanded.removeWhere((id) => id != 'math' && !_tree.nodes.containsKey(id));
    if (_selected != 'math' && !_tree.nodes.containsKey(_selected))
      _selected = null;
    if (!_years.contains(_year)) _year = null;
    _percent.clear();
    _lit.clear();
    final progress = widget.course['progress'] as Json? ?? {};
    (int, int, bool) walk(SkillNode node) {
      final children = node.children.where((child) => !_hidden(child)).toList();
      if (node.id != 'math' && children.isEmpty) {
        final p = progress[node.id] as Json? ?? {};
        final percent = resolveProgressDisplayPercent(
            lit: p['lit'] == true, percent: integer(p['lit_percent']));
        _percent[node.id] = percent.toDouble();
        _lit[node.id] = p['lit'] == true;
        return (percent, 1, p['lit'] == true);
      }
      var sum = 0, count = 0;
      var lit = children.isNotEmpty;
      for (final child in children) {
        final result = walk(child);
        sum += result.$1;
        count += result.$2;
        lit = lit && result.$3;
      }
      _percent[node.id] = count == 0 ? 0 : sum / count;
      _lit[node.id] = lit;
      return (sum, count, lit);
    }

    walk(_tree.root);
    _mistakes.clear();
    for (final mistake in widget.mistakes) {
      if (mistake['status'] != 'open') continue;
      final kp = text(mistake['kp_key']);
      _mistakes[kp] = (_mistakes[kp] ?? 0) + integer(mistake['occurrences']);
    }
  }

  int get _maxDepth => _tree.nodes.values
      .fold(1, (depth, node) => math.max(depth, node.id.split('.').length));

  List<int> get _years {
    final years = <int>{};
    for (final node in _tree.nodes.values.where((node) => !_hidden(node))) {
      final start = node.yearStart, end = node.yearEnd;
      if (start != null && end != null) {
        for (var year = start; year <= end; year++) years.add(year);
      }
    }
    return years.toList()..sort();
  }

  SkillNode? _node(String? id) => id == 'math' ? _tree.root : _tree.nodes[id];

  bool _hidden(SkillNode node) {
    SkillNode? current = node;
    while (current != null) {
      if (current.isHidden) return true;
      current = _node(current.parentId);
    }
    return false;
  }

  bool _matchesYear(SkillNode node) =>
      _year == null ||
      (node.yearStart != null &&
          node.yearEnd != null &&
          _year! >= node.yearStart! &&
          _year! <= node.yearEnd!) ||
      node.children.any((child) => !_hidden(child) && _matchesYear(child));

  void _setLevel(int level) {
    _level = level.clamp(1, _maxDepth);
    _expanded
      ..clear()
      ..add('math')
      ..addAll(_tree.nodes.values
          .where((node) => node.id.split('.').length < _level)
          .map((node) => node.id));
  }

  void _searchChanged() {
    final value = _search.value;
    if (_composition.isComposing ||
        (value.composing.isValid && !value.composing.isCollapsed)) return;
    final query = value.text.trim();
    if (query != _query && mounted) {
      setState(() => _query = query);
      _saveView();
    }
  }

  void _select(SkillNode node, {bool toggle = true}) {
    setState(() {
      _selected = node.id;
      var parent = node.parentId;
      // Reveal ancestors without changing the node's state before toggling it.
      if (node.id != 'math') _expanded.add('math');
      while (parent != null) {
        _expanded.add(parent);
        parent = _node(parent)?.parentId;
      }
      if (toggle && _expanded.contains(node.id)) {
        _expanded.remove(node.id);
      } else {
        _expanded.add(node.id);
      }
      // Search must reveal a selected result even outside the current year.
      if (!_matchesYear(node)) _year = null;
    });
    _saveView();
  }

  Color _color(SkillNode node) => resolveProgressDisplayColor(
      ratio: (_percent[node.id] ?? 0) / 100, isLit: _lit[node.id] ?? false);

  double _nodeSize(SkillNode node) => node.id == 'math'
      ? 30.0
      : math.max(5.0, 30.0 - (node.id.split('.').length - 1) * 5);

  String _label(SkillNode node) => node.id == 'math'
      ? node.title
      : '${node.id}  ${node.rawLine.replaceFirst(RegExp(r'^\S+\s*'), '')}';

  Widget _nodeWidget(SkillNode node) {
    final size = _nodeSize(node);
    final count = _mistakes[node.id] ?? 0;
    final label = '${_label(node)} · ${(_percent[node.id] ?? 0).round()}%';
    return Semantics(
      button: true,
      selected: _selected == node.id,
      label: label,
      child: Tooltip(
        message: label,
        excludeFromSemantics: true,
        child: InkWell(
          onTap: () => _select(node),
          child: SizedBox(
            width: size,
            height: size,
            child: Stack(clipBehavior: Clip.none, children: [
              Positioned.fill(
                  child: DecoratedBox(
                      decoration: BoxDecoration(
                color: _color(node),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(
                    color: _selected == node.id
                        ? Colors.orange
                        : Colors.transparent,
                    width: 2),
              ))),
              if (count > 0)
                Positioned(
                  top: -7,
                  right: -7,
                  child: Container(
                    constraints:
                        const BoxConstraints(minWidth: 18, minHeight: 18),
                    padding: const EdgeInsets.symmetric(horizontal: 5),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.error,
                        borderRadius: BorderRadius.circular(9)),
                    child: Text(count > 99 ? '99+' : '$count',
                        style: TextStyle(
                            color: Theme.of(context).colorScheme.onError,
                            fontSize: 11,
                            fontWeight: FontWeight.w700)),
                  ),
                ),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _graph() {
    final graph = Graph()..isTree = true;
    final data = <Node, SkillNode>{};
    Node add(SkillNode node) {
      final graphNode = Node.Id(node.id)..size = Size.square(_nodeSize(node));
      data[graphNode] = node;
      graph.addNode(graphNode);
      return graphNode;
    }

    void walk(SkillNode parent, Node graphParent) {
      if (!_expanded.contains(parent.id)) return;
      for (final child in parent.children) {
        if (_hidden(child) || !_matchesYear(child)) continue;
        final graphChild = add(child);
        graph.addEdge(graphParent, graphChild);
        walk(child, graphChild);
      }
    }

    walk(_tree.root, add(_tree.root));
    // Keep node widgets stable when selection changes the viewport height.
    final size = _algorithm.run(graph, 0, 0);
    return PanScrollView(
      horizontalController: _horizontalScroll,
      verticalController: _verticalScroll,
      padding: const EdgeInsets.all(80),
      child: SizedBox(
        width: size.width,
        height: size.height,
        child: CustomPaint(
          painter: _TreeEdges(graph, TreeEdgeRenderer(_config),
              Theme.of(context).colorScheme.outline),
          child: Stack(clipBehavior: Clip.none, children: [
            for (final node in graph.nodes)
              Positioned(
                  left: node.x,
                  top: node.y,
                  width: node.width,
                  height: node.height,
                  child: _nodeWidget(data[node]!)),
          ]),
        ),
      ),
    );
  }

  List<SkillNode> _details(SkillNode selected) {
    final nodes = <String, SkillNode>{'math': _tree.root};
    SkillNode? current = selected;
    while (current != null) {
      nodes[current.id] = current;
      current = _node(current.parentId);
    }
    final parent = _node(selected.parentId) ?? _tree.root;
    for (final sibling in parent.children.where((node) => !_hidden(node))) {
      nodes[sibling.id] = sibling;
    }
    if (_expanded.contains(selected.id)) {
      for (final child in selected.children.where((node) => !_hidden(node))) {
        nodes[child.id] = child;
      }
    }
    return nodes.values.toList()
      ..sort((a, b) => a.id == b.id
          ? 0
          : a.id == 'math'
              ? -1
              : b.id == 'math'
                  ? 1
                  : compareSkillNodeIds(a.id, b.id));
  }

  @override
  Widget build(BuildContext context) =>
      NotificationListener<ScrollEndNotification>(
          onNotification: (_) {
            _saveView();
            return false;
          },
          child: _buildTree(context));

  Widget _buildTree(BuildContext context) {
    final selected = _node(_selected);
    final matches = _query.isEmpty
        ? <SkillNode>[]
        : _tree.nodes.values
            .where((node) =>
                !node.isPlaceholder &&
                !_hidden(node) &&
                '${node.id} ${node.title}'
                    .toLowerCase()
                    .contains(_query.toLowerCase()))
            .toList()
      ..sort((a, b) => compareSkillNodeIds(a.id, b.id));
    final years = _years;
    return LayoutBuilder(
        builder: (context, constraints) => Column(children: [
              Padding(
                padding: const EdgeInsets.all(12),
                child: Row(children: [
                  Expanded(
                      child: TextField(
                    controller: _search,
                    focusNode: _searchFocus,
                    decoration: InputDecoration(
                      labelText:
                          tr(context, 'Search knowledge points', '搜索知识点'),
                      prefixIcon: const Icon(Icons.search),
                      border: const OutlineInputBorder(),
                    ),
                  )),
                  const SizedBox(width: 8),
                  SizedBox(
                      width: 76,
                      child: DropdownButtonFormField<int>(
                        key: ValueKey('level_$_level'),
                        initialValue: _level,
                        isExpanded: true,
                        decoration: InputDecoration(
                            labelText: tr(context, 'Levels', '层级'),
                            border: const OutlineInputBorder(),
                            isDense: true),
                        items: List.generate(
                            _maxDepth,
                            (index) => DropdownMenuItem(
                                value: index + 1, child: Text('${index + 1}'))),
                        onChanged: (value) {
                          if (value != null) {
                            setState(() => _setLevel(value));
                            _saveView();
                          }
                        },
                      )),
                  IconButton(
                      onPressed: widget.onRefresh,
                      tooltip: tr(context, 'Refresh', '刷新'),
                      icon: const Icon(Icons.refresh)),
                ]),
              ),
              if (years.isNotEmpty)
                Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Align(
                        alignment: Alignment.centerLeft,
                        child: SizedBox(
                            width: 100,
                            child: DropdownButtonFormField<int>(
                              key: ValueKey('year_$_year'),
                              initialValue: _year ?? 0,
                              isExpanded: true,
                              decoration: InputDecoration(
                                  labelText: tr(context, 'Year', '年级'),
                                  border: const OutlineInputBorder(),
                                  isDense: true),
                              items: [
                                DropdownMenuItem(
                                    value: 0,
                                    child: Text(tr(context, 'All', '全部'))),
                                for (final year in years)
                                  DropdownMenuItem(
                                      value: year, child: Text('Y$year'))
                              ],
                              onChanged: (value) {
                                setState(
                                    () => _year = value == 0 ? null : value);
                                _saveView();
                              },
                            )))),
              if (_query.isNotEmpty)
                Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                  child: Align(
                      alignment: Alignment.centerLeft,
                      child: matches.isEmpty
                          ? Text(tr(context, 'No search results', '没有搜索结果'))
                          : Wrap(
                              spacing: 8,
                              runSpacing: 4,
                              children: matches
                                  .take(12)
                                  .map((node) => Semantics(
                                      button: true,
                                      label: node.id,
                                      excludeSemantics: true,
                                      onTap: () => _select(node, toggle: false),
                                      child: ActionChip(
                                          label: Text(node.id),
                                          tooltip: node.title,
                                          onPressed: () =>
                                              _select(node, toggle: false))))
                                  .toList())),
                ),
              const SizedBox(height: 8),
              Expanded(
                  child: _tree.nodes.isEmpty
                      ? Center(
                          child: Text(
                              tr(context, 'No knowledge points yet', '暂无知识点')))
                      : _graph()),
              if (selected != null)
                SizedBox(
                  height: math.min(260, constraints.maxHeight * .35),
                  child: ColoredBox(
                    color:
                        Theme.of(context).colorScheme.surfaceContainerHighest,
                    child: ListView(
                        controller: _detailsScroll,
                        padding: const EdgeInsets.all(12),
                        children: [
                          for (final node in _details(selected))
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 4),
                              child: Material(
                                color: _color(node),
                                borderRadius: BorderRadius.circular(6),
                                child: InkWell(
                                  onTap: node.id == 'math' || node.isPlaceholder
                                      ? () => _select(node)
                                      : () {
                                          _select(node, toggle: false);
                                          widget.onOpen(node);
                                        },
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                        vertical: 6, horizontal: 8),
                                    decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(6),
                                        border: Border.all(
                                            color: _selected == node.id
                                                ? Colors.orange
                                                : Colors.transparent,
                                            width: 2)),
                                    child: Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          SizedBox(
                                              width: 65,
                                              child: Text(
                                                  node.id == 'math'
                                                      ? ''
                                                      : node.id,
                                                  style: const TextStyle(
                                                      fontWeight:
                                                          FontWeight.w600))),
                                          Expanded(
                                              child: Text(node.id == 'math'
                                                  ? node.title
                                                  : node.rawLine.replaceFirst(
                                                      RegExp(r'^\S+\s*'), ''))),
                                          const SizedBox(width: 8),
                                          Text(
                                              '${(_percent[node.id] ?? 0).round()}%'),
                                        ]),
                                  ),
                                ),
                              ),
                            ),
                        ]),
                  ),
                ),
            ]));
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _saveView();
    _horizontalScroll.dispose();
    _verticalScroll.dispose();
    _detailsScroll.dispose();
    _composition.dispose();
    _search.dispose();
    _searchFocus.dispose();
    super.dispose();
  }
}

class _TreeEdges extends CustomPainter {
  _TreeEdges(this.graph, this.renderer, this.color);

  final Graph graph;
  final TreeEdgeRenderer renderer;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (final edge in graph.edges) {
      renderer.renderEdge(canvas, edge, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _TreeEdges oldDelegate) => true;
}
