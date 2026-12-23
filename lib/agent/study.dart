import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:uuid/uuid.dart';
import '../services/text_composition_guard.dart';
import '../ui/widgets/course_markdown_view.dart';
import '../ui/widgets/static_progress_indicator.dart';
import 'course_tree.dart';
import 'api.dart';
import 'app.dart';

class CoursePage extends StatefulWidget {
  const CoursePage(
      {super.key, required this.api, required this.courseId, this.studentId});
  final AgentApi api;
  final int courseId;
  final int? studentId;
  @override
  State<CoursePage> createState() => _CoursePageState();
}

class _CoursePageState extends State<CoursePage> with WidgetsBindingObserver {
  late Future<List<dynamic>> _data;
  bool _openingTopic = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _data = _load();
  }

  Future<List<dynamic>> _load() => Future.wait([
        widget.api.get(
            '/learning/courses/${widget.courseId}?student_id=${widget.studentId ?? 0}'),
        widget.api.mistakes(
            '/learning/mistakes?course_id=${widget.courseId}&student_id=${widget.studentId ?? 0}'),
      ]);

  void _refresh() {
    if (mounted) setState(() => _data = _load());
  }

  Future<void> _openTopic(Json course, String kp, String title) async {
    if (_openingTopic) return;
    setState(() => _openingTopic = true);
    try {
      await act(context, () async {
        final readOnly = integer(course['student_id']) != widget.api.userId;
        final Widget page;
        if (readOnly) {
          page = KnowledgePage(
              api: widget.api, course: course, kp: kp, title: title);
        } else {
          final sessions = await widget.api.sessions(
              '/learning/sessions?course_id=${widget.courseId}&kp_key=$kp&student_id=${widget.api.userId}');
          // The API returns newest activity first. Prefer an actual conversation
          // over unused records left by opening a topic in earlier versions.
          final started = sessions.where((session) =>
              integer(session['revision']) > 0 ||
              (session['state'] as Json?)?['imported'] == true ||
              text(session['pending_turn_id']).isNotEmpty);
          final session = sessions.isEmpty
              ? await widget.api.post('/learning/sessions', {
                  'course_id': widget.courseId,
                  'kp_key': kp,
                }) as Json
              : started.isNotEmpty
                  ? started.first
                  : sessions.first;
          page =
              ConversationPage(api: widget.api, sessionId: text(session['id']));
        }
        if (!mounted) return;
        await Navigator.push<void>(
            context, MaterialPageRoute(builder: (_) => page));
        _refresh();
      });
    } finally {
      if (mounted) setState(() => _openingTopic = false);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<List<dynamic>>(
        future: _data,
        builder: (context, snapshot) {
          final course = snapshot.data?.first as Json?;
          return Scaffold(
            appBar: AppBar(
              title: Text(course == null
                  ? tr(context, 'Skill tree', '知识树')
                  : text(course['title'])),
              actions: [
                TextButton.icon(
                  onPressed: () async {
                    await Navigator.push<void>(
                        context,
                        MaterialPageRoute(
                            builder: (_) => MistakesPage(
                                api: widget.api,
                                courseId: widget.courseId,
                                studentId: widget.studentId)));
                    _refresh();
                  },
                  icon: const Icon(Icons.book_outlined),
                  label: Text(tr(context, 'Mistake Book', '错题本')),
                )
              ],
            ),
            body: snapshot.hasError
                ? ErrorPane(snapshot.error!, retry: _refresh)
                : course == null
                    ? const Center(child: StaticLoadingIndicator())
                    : Stack(children: [
                        CourseTree(
                          key: ValueKey(
                              '${widget.api.userId}:${widget.courseId}:${course['bundle_version_id']}:${course['student_id']}'),
                          course: course,
                          viewerId: widget.api.userId,
                          mistakes: objects(snapshot.data![1]),
                          onRefresh: _refresh,
                          onOpen: (node) =>
                              _openTopic(course, node.id, node.title),
                        ),
                        if (_openingTopic)
                          const Positioned.fill(
                              child: ColoredBox(
                                  color: Color(0x80FFFFFF),
                                  child:
                                      Center(child: StaticLoadingIndicator()))),
                      ]),
          );
        },
      );
}

class KnowledgePage extends StatelessWidget {
  const KnowledgePage(
      {super.key,
      required this.api,
      required this.course,
      required this.kp,
      required this.title});
  final AgentApi api;
  final Json course;
  final String kp, title;
  bool get readOnly => integer(course['student_id']) != api.userId;
  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(title: Text('$kp  $title')),
      body: RemotePage(
          load: () => api.sessions(
              '/learning/sessions?course_id=${course['id']}&kp_key=$kp&student_id=${course['student_id']}'),
          builder: (context, data, refresh) {
            final sessions = objects(data);
            return ListView(padding: const EdgeInsets.all(20), children: [
              if (!readOnly)
                FilledButton.icon(
                    onPressed: () => act(context, () async {
                          final session = await api.post('/learning/sessions', {
                            'course_id': course['id'],
                            'kp_key': kp
                          }) as Json;
                          if (context.mounted)
                            await Navigator.push<void>(
                                context,
                                MaterialPageRoute(
                                    builder: (_) => ConversationPage(
                                        api: api,
                                        sessionId: text(session['id']))));
                          refresh();
                        }),
                    icon: const Icon(Icons.add),
                    label: Text(tr(context, 'New conversation', '新对话'))),
              const SizedBox(height: 20),
              for (final session in sessions)
                Card(
                    child: ListTile(
                        title: Text(text(session['title']).isEmpty
                            ? title
                            : text(session['title'])),
                        subtitle: Text(text(session['updated_at'])),
                        trailing: Icon(session['pending_turn_id'] != null
                            ? Icons.hourglass_top
                            : Icons.chevron_right),
                        onTap: () async {
                          await Navigator.push<void>(
                              context,
                              MaterialPageRoute(
                                  builder: (_) => ConversationPage(
                                      api: api,
                                      sessionId: text(session['id']),
                                      readOnly: readOnly)));
                          refresh();
                        })),
              if (sessions.isEmpty)
                Text(tr(context, 'No saved conversations yet.', '尚无保存的对话。')),
            ]);
          }));
}

class ConversationPage extends StatefulWidget {
  const ConversationPage(
      {super.key,
      required this.api,
      required this.sessionId,
      this.readOnly = false,
      this.mistakeIds = const []});
  final AgentApi api;
  final String sessionId;
  final bool readOnly;
  final List<String> mistakeIds;
  @override
  State<ConversationPage> createState() => _ConversationPageState();
}

class _ConversationPageState extends State<ConversationPage>
    with WidgetsBindingObserver {
  Json? session;
  List<Json> messages = [];
  Json preferences = {};
  Json? retryAction;
  Json? outgoingAction;
  Object? error;
  bool loading = true, sending = false, loadingOlder = false;
  final input = TextEditingController();
  final inputFocus = FocusNode();
  late final TextCompositionGuard inputComposition;
  final conversationScroll = ScrollController();
  Timer? poll;
  int loadEpoch = 0;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    inputComposition = TextCompositionGuard(
        isFocused: () => inputFocus.hasFocus, onEnd: () {});
    reload();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    poll?.cancel();
    inputComposition.dispose();
    inputFocus.dispose();
    input.dispose();
    conversationScroll.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) reload();
  }

  void scrollToLatest() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && conversationScroll.hasClients) {
        conversationScroll.jumpTo(conversationScroll.position.maxScrollExtent);
      }
    });
  }

  Future<void> reload() async {
    final epoch = ++loadEpoch;
    poll?.cancel();
    try {
      final result = await Future.wait([
        widget.api.get('/learning/sessions/${widget.sessionId}'),
        widget.api.get('/learning/settings')
      ]);
      if (!mounted || epoch != loadEpoch) return;
      final nextSession = result[0] as Json;
      final nextMessages = objects(nextSession['messages']);
      final progress = nextSession['progress'] as Json? ?? {};
      final justPassed = session != null &&
          (session!['progress'] as Json?)?['lit'] != true &&
          progress['lit'] == true;
      final hasNewMessages = nextMessages.isNotEmpty &&
          (messages.isEmpty || nextMessages.last['id'] != messages.last['id']);
      setState(() {
        session = nextSession;
        messages = nextMessages;
        if (outgoingAction != null &&
            messages.any((message) =>
                message['role'] == 'user' &&
                (message['detail'] as Json?)?['turn_id'] ==
                    outgoingAction!['id'])) {
          outgoingAction = null;
          retryAction = null;
        } else if (retryAction != null &&
            nextSession['pending_turn_id'] == retryAction!['id']) {
          retryAction = null;
        }
        preferences = ((result[1] as Json)['data'] as Json?) ?? {};
        error = null;
        loading = false;
      });
      if (hasNewMessages) scrollToLatest();
      if (justPassed && !widget.readOnly) showPassed(progress);
      if (text(session!['pending_turn_id']).isNotEmpty)
        poll = Timer(const Duration(seconds: 3), reload);
    } catch (e) {
      if (mounted && epoch == loadEpoch)
        setState(() {
          error = e;
          loading = false;
        });
    }
  }

  Future<void> send(String action) async {
    if (session == null || sending) return;
    final state = session!['state'] as Json;
    final isRetry = retryAction != null;
    final command = retryAction ??
        {
          'id': const Uuid().v4(),
          'session_id': widget.sessionId,
          'revision': session!['revision'],
          'action': action,
          'text': input.text.trim(),
          'question_id': action == 'answer' ? state['question_id'] : null,
          'model': preferences['model'] ?? widget.api.defaultModel,
          'effort': preferences['effort'] ?? widget.api.defaultEffort,
          'mistake_ids': widget.mistakeIds
        };
    setState(() {
      sending = true;
      error = null;
      retryAction = command;
      outgoingAction = command;
      if (!isRetry) input.clear();
    });
    scrollToLatest();
    try {
      await widget.api.post('/learning/actions', command);
      if (!mounted) return;
      retryAction = null;
      await reload();
    } catch (e) {
      // Keep the same action ID for an uncertain transport result. Reopening
      // the conversation also discovers any action the server already accepted.
      if (!mounted) return;
      setState(() {
        error = e;
        if (e is ApiError && e.status >= 400 && e.status < 500) {
          retryAction = null;
          outgoingAction = null;
          if (input.text.isEmpty) input.text = text(command['text']);
        }
      });
    } finally {
      if (mounted) setState(() => sending = false);
    }
  }

  void showPassed(Json progress) {
    showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (context) => AlertDialog(
                title: Text(tr(context, 'Knowledge point passed', '知识点已通过')),
                content: Text(tr(
                    context,
                    'Congratulations. You passed this knowledge point.\n\n'
                        'Easy correct: ${integer(progress['easy_passed_count'])}\n'
                        'Medium correct: ${integer(progress['medium_passed_count'])}\n'
                        'Hard correct: ${integer(progress['hard_passed_count'])}',
                    '恭喜，你已通过此知识点。\n\n'
                        '简单题答对：${integer(progress['easy_passed_count'])}\n'
                        '中等题答对：${integer(progress['medium_passed_count'])}\n'
                        '难题答对：${integer(progress['hard_passed_count'])}')),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: Text(tr(context, 'Close', '关闭')))
                ]));
  }

  void sendInput() {
    if (session == null ||
        sending ||
        retryAction != null ||
        text(session!['pending_turn_id']).isNotEmpty ||
        input.text.trim().isEmpty) return;
    final state = session!['state'] as Json;
    send(state['question_id'] != null && state['question_finished'] != true
        ? 'answer'
        : 'learn');
  }

  KeyEventResult composerKey(FocusNode node, KeyEvent event) {
    if (event.logicalKey != LogicalKeyboardKey.enter &&
        event.logicalKey != LogicalKeyboardKey.numpadEnter) {
      return KeyEventResult.ignored;
    }
    final keys = HardwareKeyboard.instance;
    // Enter must still commit Chinese IME text; Shift+Enter keeps a new line.
    if (inputComposition.isComposing ||
        input.value.composing.isValid && !input.value.composing.isCollapsed ||
        keys.isShiftPressed ||
        keys.isAltPressed) return KeyEventResult.ignored;
    if (!keys.isControlPressed &&
        !keys.isMetaPressed &&
        preferences['enter_to_send'] != true) return KeyEventResult.ignored;
    if (event is KeyDownEvent) sendInput();
    return KeyEventResult.handled;
  }

  Future<void> older() async {
    if (messages.isEmpty) return;
    setState(() => loadingOlder = true);
    try {
      final data = objects(await widget.api.get(
          '/learning/sessions/${widget.sessionId}/messages?before=${messages.first['ordinal']}'));
      if (mounted) setState(() => messages = [...data, ...messages]);
    } catch (e) {
      if (mounted) setState(() => error = e);
    } finally {
      if (mounted) setState(() => loadingOlder = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = session?['state'] as Json? ?? {};
    final progress = session?['progress'] as Json? ?? {};
    final rule = session?['pass_rule'] as Json? ?? {};
    final progressLabel = '${integer(progress['easy_passed_count'])}/'
        '${integer(progress['medium_passed_count'])}/'
        '${integer(progress['hard_passed_count'])}/'
        '${integer(progress['percent'])}%';
    final pending = sending || text(session?['pending_turn_id']).isNotEmpty;
    final visibleMessages = [
      ...messages,
      if (outgoingAction != null && text(outgoingAction!['text']).isNotEmpty)
        <String, dynamic>{
          'role': 'user',
          'content': outgoingAction!['text'],
          'detail': {'turn_id': outgoingAction!['id']},
        },
    ];
    final interrupted = state['requires_continuation'] == true;
    final answering =
        state['question_id'] != null && state['question_finished'] != true;
    return Scaffold(
        appBar: AppBar(
            title: Text(session == null
                ? tr(context, 'Conversation', '对话')
                : text(session!['title'])),
            actions: [
              if (session != null)
                IconButton(
                    icon: const Icon(Icons.history),
                    tooltip: tr(context, 'History', '历史对话'),
                    onPressed: () => openPage(
                        context,
                        KnowledgePage(
                            api: widget.api,
                            course: {
                              'id': session!['course_id'],
                              'student_id': session!['user_id'],
                            },
                            kp: text(session!['kp_key']),
                            title: text(session!['title'])))),
              if (session != null)
                IconButton(
                    icon: const Icon(Icons.delete_outline),
                    tooltip: tr(context, 'Delete conversation', '删除对话'),
                    onPressed: () => act(context, () async {
                          if (await confirm(
                              context,
                              tr(
                                  context,
                                  'Delete this conversation permanently? Saved progress is retained.',
                                  '永久删除此对话？学习进度会保留。'))) {
                            await widget.api.post(
                                '/learning/sessions/${widget.sessionId}/delete',
                                {});
                            if (context.mounted) Navigator.pop(context);
                          }
                        })),
              IconButton(
                  onPressed: reload,
                  tooltip: tr(context, 'Refresh', '刷新'),
                  icon: const Icon(Icons.refresh))
            ]),
        body: loading
            ? const Center(child: StaticLoadingIndicator())
            : session == null
                ? ErrorPane(error ?? 'Conversation unavailable', retry: reload)
                : Column(children: [
                    if (error != null)
                      Padding(
                          padding: const EdgeInsets.all(12),
                          child: Row(children: [
                            Expanded(
                                child: SelectableText('$error',
                                    style: TextStyle(
                                        color: Theme.of(context)
                                            .colorScheme
                                            .error))),
                            TextButton(
                                onPressed: retryAction == null
                                    ? reload
                                    : () => send(text(retryAction!['action'])),
                                child: Text(tr(context, 'Retry', '重试')))
                          ])),
                    Expanded(
                        child: ListView(
                            controller: conversationScroll,
                            padding: const EdgeInsets.all(20),
                            children: [
                          ExpansionTile(
                              initiallyExpanded: messages.isEmpty,
                              title:
                                  Text(tr(context, 'Course material', '课程资料')),
                              children: [
                                Padding(
                                    padding: const EdgeInsets.all(16),
                                    child: RemotePage(
                                        load: () => widget.api.get(
                                            '/learning/courses/${session!['course_id']}/lecture/${session!['kp_key']}?bundle_version_id=${session!['bundle_version_id']}&student_id=${session!['user_id']}'),
                                        builder: (context, data, refresh) =>
                                            CourseMarkdownView(
                                                content: text(
                                                    (data as Json)['text']))))
                              ]),
                          if (messages.isNotEmpty &&
                              integer(messages.first['ordinal']) > 1)
                            TextButton(
                                onPressed: loadingOlder ? null : older,
                                child: Text(tr(context, 'Load earlier messages',
                                    '加载较早消息'))),
                          for (final message in visibleMessages)
                            Padding(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 12),
                                child: Card(
                                    color: message['role'] == 'user'
                                        ? Theme.of(context)
                                            .colorScheme
                                            .surfaceContainerHighest
                                        : null,
                                    child: Padding(
                                        padding: const EdgeInsets.all(18),
                                        child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                  message['role'] == 'user'
                                                      ? tr(context, 'You', '你')
                                                      : 'Agent Tutor',
                                                  style: const TextStyle(
                                                      fontWeight:
                                                          FontWeight.bold)),
                                              const SizedBox(height: 10),
                                              CourseMarkdownView(
                                                  content: text(message[
                                                              'content'])
                                                          .isEmpty
                                                      ? text((message['detail']
                                                          as Json?)?['action'])
                                                      : text(
                                                          message['content']))
                                            ])))),
                        ])),
                    if (pending)
                      Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 8),
                          child: Row(children: [
                            const StaticLoadingIndicator(),
                            const SizedBox(width: 8),
                            Expanded(
                                child: Text(tr(context, 'Waiting…', '等待中……'))),
                            if (!widget.readOnly &&
                                text(session?['pending_turn_id']).isNotEmpty)
                              TextButton(
                                  onPressed: () => act(context, () async {
                                        await widget.api.post(
                                            '/learning/actions/${session!['pending_turn_id']}/cancel',
                                            {});
                                        await reload();
                                      }),
                                  child: Text(
                                      tr(context, 'Cancel request', '取消请求'))),
                          ])),
                    if (interrupted)
                      Padding(
                          padding: const EdgeInsets.all(20),
                          child: Column(children: [
                            Text(tr(
                                context,
                                'This conversation is preserved. Start a continuation to keep studying.',
                                '此对话已保留。请创建后续对话继续学习。')),
                            if (!widget.readOnly)
                              FilledButton(
                                  onPressed: () => act(context, () async {
                                        final next = await widget.api
                                            .post('/learning/sessions', {
                                          'course_id': session!['course_id'],
                                          'kp_key': session!['kp_key'],
                                          'previous_id': widget.sessionId
                                        }) as Json;
                                        if (context.mounted)
                                          Navigator.pushReplacement(
                                              context,
                                              MaterialPageRoute<void>(
                                                  builder: (_) =>
                                                      ConversationPage(
                                                          api: widget.api,
                                                          sessionId: text(
                                                              next['id']))));
                                      }),
                                  child: Text(
                                      tr(context, 'Continue studying', '继续学习')))
                          ])),
                    if (!widget.readOnly && !interrupted)
                      SafeArea(
                          top: false,
                          child: Padding(
                              padding: const EdgeInsets.all(12),
                              child: Column(children: [
                                SingleChildScrollView(
                                    scrollDirection: Axis.horizontal,
                                    child: Row(children: [
                                      for (final pair in [
                                        ['learn', 'Learn', '讲解'],
                                        ['easier', 'Easier', '简单些'],
                                        ['question', 'Question', '出题'],
                                        ['harder', 'Harder', '难一些']
                                      ])
                                        Padding(
                                            padding:
                                                const EdgeInsets.only(right: 4),
                                            child: OutlinedButton(
                                                style: OutlinedButton.styleFrom(
                                                    padding:
                                                        const EdgeInsets.symmetric(
                                                            horizontal: 8),
                                                    minimumSize:
                                                        const Size(0, 36),
                                                    tapTargetSize:
                                                        MaterialTapTargetSize
                                                            .shrinkWrap,
                                                    textStyle: const TextStyle(
                                                        fontSize: 14)),
                                                onPressed: pending ||
                                                        retryAction != null
                                                    ? null
                                                    : () => send(pair[0]),
                                                child: Text(tr(context, pair[1],
                                                    pair[2])))),
                                      Tooltip(
                                          message: tr(
                                              context,
                                              'Easy / Medium / Hard correct / Progress\n'
                                                  'Weights: ${rule['easy_weight'] ?? 0.25} / '
                                                  '${rule['medium_weight'] ?? 0.5} / '
                                                  '${rule['hard_weight'] ?? 1}; '
                                                  'pass threshold: ${rule['pass_threshold'] ?? 1}',
                                              '简单 / 中等 / 难题答对数 / 进度\n'
                                                  '权重：${rule['easy_weight'] ?? 0.25} / '
                                                  '${rule['medium_weight'] ?? 0.5} / '
                                                  '${rule['hard_weight'] ?? 1}；'
                                                  '通过阈值：${rule['pass_threshold'] ?? 1}'),
                                          child: Text(progressLabel,
                                              style: TextStyle(
                                                  fontSize: 14,
                                                  color: progress['lit'] == true
                                                      ? Colors.green.shade700
                                                      : null,
                                                  fontWeight:
                                                      FontWeight.bold))),
                                    ])),
                                const SizedBox(height: 10),
                                Row(
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      Expanded(
                                          child: Focus(
                                              onKeyEvent: composerKey,
                                              child: TextField(
                                                  controller: input,
                                                  focusNode: inputFocus,
                                                  minLines: 1,
                                                  maxLines: 6,
                                                  enabled: !pending,
                                                  decoration: InputDecoration(
                                                      labelText: answering
                                                          ? tr(
                                                              context,
                                                              'Your answer or question',
                                                              '回答或提问')
                                                          : tr(
                                                              context,
                                                              'Ask about this topic',
                                                              '就此知识点提问'),
                                                      border:
                                                          const OutlineInputBorder())))),
                                      const SizedBox(width: 10),
                                      FilledButton(
                                          onPressed:
                                              pending || retryAction != null
                                                  ? null
                                                  : sendInput,
                                          child:
                                              Text(tr(context, 'Send', '发送')))
                                    ]),
                              ]))),
                  ]));
  }
}

class MistakesPage extends StatefulWidget {
  const MistakesPage(
      {super.key, required this.api, this.courseId, this.studentId});
  final AgentApi api;
  final int? courseId, studentId;
  @override
  State<MistakesPage> createState() => _MistakesPageState();
}

class _MistakesPageState extends State<MistakesPage> {
  String status = 'open';
  bool get readOnly =>
      widget.studentId != null && widget.studentId != widget.api.userId;
  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(title: Text(tr(context, 'Mistake Book', '错题本'))),
      body: RemotePage(
          load: () => widget.api.mistakes(
              '/learning/mistakes?course_id=${widget.courseId ?? 0}&student_id=${widget.studentId ?? 0}'),
          builder: (context, data, refresh) {
            final items = objects(data)
                .where((m) => status == 'all' || m['status'] == status)
                .toList();
            return ListView(padding: const EdgeInsets.all(20), children: [
              Wrap(spacing: 12, children: [
                for (final s in ['open', 'dismissed', 'all'])
                  ChoiceChip(
                      label: Text(s == 'open'
                          ? tr(context, 'Open', '待复习')
                          : s == 'dismissed'
                              ? tr(context, 'Dismissed', '已忽略')
                              : tr(context, 'All', '全部')),
                      selected: status == s,
                      onSelected: (_) => setState(() => status = s)),
                IconButton(onPressed: refresh, icon: const Icon(Icons.refresh))
              ]),
              if (items.isEmpty)
                Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                        tr(context, 'No mistakes in this view.', '此视图暂无错题。'))),
              for (final m in items)
                Card(
                    child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('${m['kp_key']} · ${m['mistake_tag']}',
                                  style:
                                      Theme.of(context).textTheme.titleMedium),
                              const SizedBox(height: 8),
                              Text(text(m['question_excerpt'])),
                              Text(
                                  '${tr(context, 'Occurrences', '次数')}: ${m['occurrences']}'),
                              if (m['next_review_at'] != null)
                                Text(
                                    '${tr(context, 'Next review', '下次复习')}: ${m['next_review_at']}'),
                              Wrap(spacing: 10, children: [
                                TextButton(
                                    onPressed:
                                        text(m['source_session_id']).isEmpty
                                            ? null
                                            : () => openPage(
                                                context,
                                                ConversationPage(
                                                    api: widget.api,
                                                    sessionId: text(
                                                        m['source_session_id']),
                                                    readOnly: readOnly)),
                                    child: Text(
                                        tr(context, 'Open session', '打开对话'))),
                                if (!readOnly) ...[
                                  TextButton(
                                      onPressed: () => act(context, () async {
                                            final s = await widget.api.post(
                                                '/learning/sessions', {
                                              'course_id': m['course_id'] ??
                                                  widget.courseId,
                                              'kp_key': m['kp_key']
                                            }) as Json;
                                            if (context.mounted)
                                              openPage(
                                                  context,
                                                  ConversationPage(
                                                      api: widget.api,
                                                      sessionId: text(s['id']),
                                                      mistakeIds: [
                                                        text(m['id'])
                                                      ]));
                                          }),
                                      child: Text(tr(context, 'Review', '复习'))),
                                  TextButton(
                                      onPressed: () => act(context, () async {
                                            await widget.api.post(
                                                '/learning/mistakes/${m['id']}',
                                                {
                                                  'action':
                                                      status == 'dismissed'
                                                          ? 'restore'
                                                          : 'dismiss'
                                                });
                                            refresh();
                                          }),
                                      child: Text(status == 'dismissed'
                                          ? tr(context, 'Restore', '恢复')
                                          : tr(context, 'Dismiss', '忽略'))),
                                  TextButton(
                                      onPressed: () => act(context, () async {
                                            await widget.api.post(
                                                '/learning/mistakes/${m['id']}',
                                                {'action': 'snooze'});
                                            refresh();
                                          }),
                                      child: Text(
                                          tr(context, 'Tomorrow', '明天再复习'))),
                                ],
                              ])
                            ]))),
            ]);
          }));
}
