import 'dart:async';
import 'package:uuid/uuid.dart';
import 'package:flutter/material.dart';
import '../ui/widgets/course_markdown_view.dart';
import 'api.dart';
import 'app.dart';
import 'manage.dart';

class AuthorPage extends StatelessWidget {
  const AuthorPage(
      {super.key,
      required this.api,
      required this.courseId,
      required this.title});
  final AgentApi api;
  final int courseId;
  final String title;
  @override
  Widget build(BuildContext context) => ApiListPage(
      api: api,
      title: title,
      path: '/learning/drafts?course_id=$courseId',
      titleFor: (v) => '${tr(context, 'Draft', '草稿')} · ${v['updated_at']}',
      subtitleFor: (v) => '${tr(context, 'Revision', '修订')} ${v['revision']}',
      header: (context, refresh) => FilledButton.icon(
          onPressed: () => act(context, () async {
                final draft = await api
                    .post('/learning/drafts', {'course_id': courseId}) as Json;
                if (context.mounted)
                  await Navigator.push<void>(
                      context,
                      MaterialPageRoute(
                          builder: (_) =>
                              DraftPage(api: api, id: text(draft['id']))));
                refresh();
              }),
          icon: const Icon(Icons.add),
          label:
              Text(tr(context, 'New draft from latest course', '从最新课程创建草稿'))),
      actions: (context, v, refresh) => [
            TextButton(
                onPressed: () =>
                    openPage(context, DraftPage(api: api, id: text(v['id']))),
                child: Text(tr(context, 'Open draft', '打开草稿')))
          ]);
}

class DraftPage extends StatefulWidget {
  const DraftPage({super.key, required this.api, required this.id});
  final AgentApi api;
  final String id;
  @override
  State<DraftPage> createState() => _DraftPageState();
}

class _DraftPageState extends State<DraftPage> {
  int epoch = 0;
  String? selected;
  String? turnId;
  Timer? timer;
  Object? error;
  Json? retryGeneration;
  void refresh() {
    if (mounted) setState(() => epoch++);
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  Future<void> poll() async {
    try {
      final turn = await widget.api.get('/learning/actions/$turnId') as Json;
      if (!mounted) return;
      if (turn['status'] == 'completed') {
        setState(() => turnId = null);
        refresh();
      } else if (turn['status'] == 'interrupted' ||
          turn['status'] == 'cancelled') {
        setState(() {
          error = turn['error'];
          turnId = null;
        });
      } else {
        timer = Timer(const Duration(seconds: 3), poll);
      }
    } catch (e) {
      if (mounted) setState(() => error = e);
    }
  }

  Future<void> generate() async {
    if (retryGeneration == null) return;
    try {
      final turn = await widget.api.post(
          '/learning/drafts/${widget.id}/generate', retryGeneration!) as Json;
      if (!mounted) return;
      setState(() {
        turnId = text(turn['id']);
        retryGeneration = null;
        error = null;
      });
      poll();
    } catch (e) {
      if (mounted) setState(() => error = e);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(title: Text(tr(context, 'Course draft', '课程草稿'))),
      body: RemotePage(
          key: ValueKey(epoch),
          load: () async {
            final value =
                await widget.api.get('/learning/drafts/${widget.id}') as Json;
            final pending = objects(value['actions'] ?? [])
                .where((a) => [
                      'accepted',
                      'running',
                      'result_ready',
                      'cancel_requested'
                    ].contains(a['status']))
                .firstOrNull;
            if (pending != null && turnId == null && mounted) {
              turnId = text(pending['id']);
              timer = Timer(const Duration(seconds: 3), poll);
            }
            return value;
          },
          builder: (context, data, reload) {
            final result = data as Json;
            final draft = result['draft'] as Json;
            final published =
                (draft['data'] as Json)['published_version'] != null;
            final files =
                (result['files'] as Json).map((k, v) => MapEntry(k, text(v)));
            final names = files.keys.where((n) => n.endsWith('.txt')).toList()
              ..sort();
            selected = names.contains(selected) ? selected : names.firstOrNull;
            final content = selected == null ? '' : files[selected]!;
            final proposals =
                objects((draft['data'] as Json)['proposals'] ?? []);
            return ListView(padding: const EdgeInsets.all(20), children: [
              Text(tr(
                  context,
                  published
                      ? 'This draft has been published. Create a new draft for further changes.'
                      : 'Review changes before publishing a new course version. Saved drafts are available on your other devices.',
                  published
                      ? '此草稿已发布。如需继续修改，请创建新草稿。'
                      : '发布新课程版本前请检查修改。已保存草稿可在其他设备查看。')),
              const SizedBox(height: 16),
              DropdownButtonFormField<String>(
                  initialValue: selected,
                  isExpanded: true,
                  items: names
                      .map((n) => DropdownMenuItem(
                          value: n,
                          child: Text(n, overflow: TextOverflow.ellipsis)))
                      .toList(),
                  onChanged: (name) => setState(() => selected = name),
                  decoration: InputDecoration(
                      labelText: tr(context, 'Course document', '课程文档'))),
              const SizedBox(height: 16),
              Wrap(spacing: 12, runSpacing: 10, children: [
                OutlinedButton(
                    onPressed: published
                        ? null
                        : () => act(context, () async {
                              final nodes = objects(result['nodes']);
                              final choice = await fields(
                                  context,
                                  tr(context, 'New content or question bank',
                                      '新建内容或题库'),
                                  [
                                    Field('kp',
                                        tr(context, 'Knowledge point', '知识点'),
                                        options: nodes
                                            .map((n) => text(n['id']))
                                            .toList()),
                                    Field(
                                        'type',
                                        tr(
                                            context,
                                            'Content / question difficulty',
                                            '内容 / 题目难度'),
                                        value: 'lecture',
                                        options: const [
                                          'lecture',
                                          'easy',
                                          'medium',
                                          'hard'
                                        ])
                                  ]);
                              if (choice == null) return;
                              final toc = files.keys.firstWhere(
                                  (n) => n.endsWith('contents.txt'));
                              final prefix = toc.substring(
                                  0, toc.length - 'contents.txt'.length);
                              final name =
                                  '$prefix${choice['kp']}_${choice['type']}.txt';
                              if (files.containsKey(name)) {
                                setState(() => selected = name);
                                return;
                              }
                              await widget.api
                                  .post('/learning/drafts/${widget.id}/edit', {
                                'revision': draft['revision'],
                                'file': name,
                                'content': '',
                                'operation': 'replace'
                              });
                              selected = name;
                              refresh();
                            }),
                    child: Text(tr(
                        context, 'New content / question bank', '新建内容 / 题库'))),
                OutlinedButton(
                    onPressed: selected == null || published
                        ? null
                        : () => act(context, () async {
                              final v = await fields(context,
                                  tr(context, 'Edit document', '编辑文档'), [
                                Field('content', tr(context, 'Content', '内容'),
                                    value: content, lines: 18)
                              ]);
                              if (v != null) {
                                await widget.api.post(
                                    '/learning/drafts/${widget.id}/edit', {
                                  'revision': draft['revision'],
                                  'file': selected,
                                  'content': v['content'],
                                  'operation': 'replace'
                                });
                                refresh();
                              }
                            }),
                    child: Text(tr(context, 'Edit text', '编辑文本'))),
                OutlinedButton(
                    onPressed: selected == null || turnId != null || published
                        ? null
                        : () => act(context, () async {
                              final nodes = objects(result['nodes']);
                              final options =
                                  nodes.map((n) => text(n['id'])).toList();
                              final inferred = RegExp(r'(\d+(?:\.\d+)*)')
                                  .firstMatch(selected!)
                                  ?.group(1);
                              final v = await fields(context,
                                  tr(context, 'AI edit content', 'AI 编辑内容'), [
                                Field('kp_key',
                                    tr(context, 'Knowledge point', '知识点'),
                                    value: inferred ?? options.first,
                                    options: options),
                                Field(
                                    'text',
                                    tr(
                                        context,
                                        'Describe the content or questions to generate',
                                        '描述要生成的内容或题目'),
                                    lines: 6)
                              ]);
                              if (v != null) {
                                retryGeneration = {
                                  'id': const Uuid().v4(),
                                  'revision': draft['revision'],
                                  'file': selected,
                                  ...v
                                };
                                await generate();
                              }
                            }),
                    child: Text(tr(context, 'AI edit content', 'AI 编辑内容'))),
                FilledButton(
                    onPressed: turnId != null || published
                        ? null
                        : () => act(context, () async {
                              if (await confirm(
                                  context,
                                  tr(
                                      context,
                                      'Publish these reviewed changes as a new course version? Existing conversations keep their original version.',
                                      '将已检查的修改发布为新课程版本？现有对话保留原有版本。'))) {
                                await widget.api.post(
                                    '/learning/drafts/${widget.id}/publish',
                                    {'revision': draft['revision']});
                                if (context.mounted) Navigator.pop(context);
                              }
                            }),
                    child: Text(tr(context, 'Publish changes', '发布修改'))),
              ]),
              TextButton.icon(
                  onPressed: turnId != null
                      ? null
                      : () => act(context, () async {
                            if (!await confirm(
                                context,
                                tr(
                                    context,
                                    'Delete this draft and its authoring conversations? Published course versions remain available.',
                                    '删除此草稿及其编辑对话？已发布课程版本仍可使用。'))) return;
                            await widget.api.post(
                                '/learning/drafts/${widget.id}/delete',
                                {'revision': draft['revision']});
                            if (context.mounted) Navigator.pop(context);
                          }),
                  icon: const Icon(Icons.delete_outline),
                  label: Text(tr(context, 'Delete draft', '删除草稿'))),
              if (turnId != null)
                Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(tr(
                        context,
                        'Generating a proposal. Your current course has not changed.',
                        '正在生成修改建议。当前课程尚未改变。'))),
              if (error != null)
                ErrorPane(error!,
                    retry: retryGeneration != null
                        ? generate
                        : turnId == null
                            ? refresh
                            : poll),
              const SizedBox(height: 24),
              Text(tr(context, 'Current draft', '当前草稿'),
                  style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 12),
              CourseMarkdownView(content: content),
              for (final proposal
                  in proposals.where((p) => p['file'] == selected))
                Card(
                    child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                  tr(
                                      context,
                                      'Proposed content — review before applying',
                                      '建议内容——应用前请检查'),
                                  style:
                                      Theme.of(context).textTheme.titleMedium),
                              const SizedBox(height: 12),
                              CourseMarkdownView(
                                  content: text(proposal['content'])),
                              Wrap(spacing: 12, children: [
                                for (final operation in ['add', 'replace'])
                                  TextButton(
                                      onPressed: published
                                          ? null
                                          : () => act(context, () async {
                                                await widget.api.post(
                                                    '/learning/drafts/${widget.id}/edit',
                                                    {
                                                      'revision':
                                                          draft['revision'],
                                                      'file': selected,
                                                      'content':
                                                          proposal['content'],
                                                      'operation': operation
                                                    });
                                                refresh();
                                              }),
                                      child: Text(operation == 'add'
                                          ? tr(context, 'Add', '添加')
                                          : tr(context, 'Replace', '替换')))
                              ])
                            ]))),
            ]);
          }));
}

class UploadReviewPage extends StatelessWidget {
  const UploadReviewPage({super.key, required this.preview});
  final Json preview;
  @override
  Widget build(BuildContext context) {
    final changes = objects(preview['changes']);
    return Scaffold(
        appBar:
            AppBar(title: Text(tr(context, 'Review course upload', '检查课程上传'))),
        body: ListView(padding: const EdgeInsets.all(20), children: [
          Text(tr(
              context,
              '${changes.length} documents added, changed or removed. Review the changes before uploading.',
              '共 ${changes.length} 个新增、修改或移除的文档。请检查后上传。')),
          for (final change in changes)
            Card(
                child: ExpansionTile(
                    title: Text(text(change['file'])),
                    subtitle: Text(text(change['kind'])),
                    children: [
                  Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(tr(context, 'Before', '修改前'),
                                style: Theme.of(context).textTheme.titleMedium),
                            SelectableText(text(change['before'])),
                            const Divider(),
                            Text(tr(context, 'After', '修改后'),
                                style: Theme.of(context).textTheme.titleMedium),
                            SelectableText(text(change['after'])),
                            if (change['truncated'] == true)
                              Text(tr(
                                  context,
                                  'Preview shortened. Check the complete document in your ZIP before confirming.',
                                  '预览已缩短。确认前请检查 ZIP 中的完整文档。')),
                          ]))
                ])),
          const SizedBox(height: 20),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(tr(context, 'Upload reviewed course', '上传已检查的课程'))),
        ]));
  }
}
