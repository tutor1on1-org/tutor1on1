import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import '../app_theme.dart';
import '../ui/widgets/static_progress_indicator.dart';
import 'api.dart';
import 'study.dart';
import 'manage.dart';

String tr(BuildContext context, String en, String zh) =>
    Localizations.localeOf(context).languageCode == 'zh' ? zh : en;

class AgentApp extends StatefulWidget {
  const AgentApp({super.key, this.api});
  final AgentApi? api;
  @override
  State<AgentApp> createState() => _AgentAppState();
}

class _AgentAppState extends State<AgentApp> with WidgetsBindingObserver {
  late final AgentApi api = widget.api ?? AgentApi();
  bool loading = true;
  Object? error;
  Locale? locale;
  Timer? heartbeat;
  int heartbeatUser = 0;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    api.addListener(_changed);
    _restore();
    heartbeat = Timer.periodic(const Duration(minutes: 1), (_) => _heartbeat());
  }

  void _changed() {
    if (api.userId != heartbeatUser) {
      heartbeatUser = api.userId;
      _heartbeat();
    }
    if (mounted) setState(() {});
  }

  Future<void> _heartbeat() async {
    try {
      await api.heartbeat();
    } catch (_) {
      /* The next heartbeat retries; learning API errors remain visible. */
    }
  }

  Future<void> _restore({bool initial = true}) async {
    setState(() {
      if (initial) loading = true;
      error = null;
    });
    try {
      await api.restore();
    } catch (e) {
      error = e;
    }
    if (mounted) setState(() => loading = false);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !loading)
      _restore(initial: false);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    api.removeListener(_changed);
    heartbeat?.cancel();
    if (widget.api == null) api.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
        key: ValueKey('account-${api.accountEpoch}'),
        title: 'Agent Tutor',
        theme: buildTutor1on1Theme(),
        locale: locale,
        supportedLocales: const [Locale('en'), Locale('zh')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: loading
            ? const Scaffold(body: Center(child: StaticLoadingIndicator()))
            : error != null
                ? Scaffold(body: ErrorPane(error!, retry: _restore))
                : api.signedIn
                    ? HomePage(
                        key: ValueKey(api.userId),
                        api: api,
                        language: () => setState(() => locale =
                            locale?.languageCode == 'zh'
                                ? const Locale('en')
                                : const Locale('zh')))
                    : SignInPage(api: api),
      );
}

class ErrorPane extends StatelessWidget {
  const ErrorPane(this.error, {super.key, this.retry});
  final Object error;
  final VoidCallback? retry;
  @override
  Widget build(BuildContext context) => Center(
      child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            SelectableText(error.toString(), textAlign: TextAlign.center),
            if (retry != null)
              TextButton.icon(
                  onPressed: retry,
                  icon: const Icon(Icons.refresh),
                  label: Text(tr(context, 'Retry', '重试'))),
          ])));
}

class RemotePage extends StatefulWidget {
  const RemotePage({super.key, required this.load, required this.builder});
  final Future<dynamic> Function() load;
  final Widget Function(BuildContext, dynamic, VoidCallback) builder;
  @override
  State<RemotePage> createState() => _RemotePageState();
}

class _RemotePageState extends State<RemotePage> with WidgetsBindingObserver {
  late Future<dynamic> data;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    data = widget.load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void refresh() {
    if (mounted) setState(() => data = widget.load());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) refresh();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<dynamic>(
      future: data,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done)
          return const Center(child: StaticLoadingIndicator());
        if (snapshot.hasError)
          return ErrorPane(snapshot.error!, retry: refresh);
        return widget.builder(context, snapshot.data, refresh);
      });
}

Future<void> act(BuildContext context, Future<void> Function() action,
    {VoidCallback? done}) async {
  try {
    await action();
    if (context.mounted) done?.call();
  } catch (e) {
    if (context.mounted)
      await showDialog<void>(
          context: context,
          builder: (context) => AlertDialog(
                  title: Text(tr(context, 'Unable to complete', '未能完成')),
                  content: SelectableText('$e'),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(context),
                        child: const Text('OK'))
                  ]));
  }
}

Future<bool> confirm(BuildContext context, String message) async =>
    await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(content: Text(message), actions: [
              TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: Text(tr(context, 'Cancel', '取消'))),
              FilledButton(
                  onPressed: () => Navigator.pop(context, true),
                  child: Text(tr(context, 'Confirm', '确认')))
            ])) ??
    false;
void openPage(BuildContext context, Widget page) =>
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));

class SignInPage extends StatefulWidget {
  const SignInPage({super.key, required this.api});
  final AgentApi api;
  @override
  State<SignInPage> createState() => _SignInPageState();
}

class _SignInPageState extends State<SignInPage> {
  final username = TextEditingController(),
      password = TextEditingController(),
      email = TextEditingController(),
      display = TextEditingController();
  String mode = 'login';
  List<int> subjects = [];
  bool busy = false;
  Object? error;
  @override
  void dispose() {
    for (final c in [username, password, email, display]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> submit() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      if (mode == 'login') {
        await widget.api.login(username.text, password.text);
      } else {
        await widget.api.register(mode, {
          'username': username.text.trim(),
          'password': password.text,
          'email': email.text.trim(),
          if (mode == 'teacher') ...{
            'display_name': display.text.trim(),
            'contact_published': false,
            'subject_label_ids': subjects
          }
        });
      }
    } catch (e) {
      error = e;
    }
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
      body: Center(
          child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: SizedBox(
                  width: 440,
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text('Agent Tutor',
                            style: Theme.of(context).textTheme.headlineLarge),
                        const SizedBox(height: 12),
                        Text(tr(
                            context,
                            'Your courses, conversations and progress, wherever you sign in.',
                            '登录后即可继续课程、对话和学习进度。')),
                        if (widget.api.studyMode['effective_enabled'] == true)
                          ListTile(
                              leading: const Icon(Icons.schedule),
                              title: Text(tr(context, 'Study time', '学习时间')),
                              subtitle: Text(text(widget
                                  .api.studyMode['active_schedule_label']))),
                        const SizedBox(height: 28),
                        DropdownButtonFormField<String>(
                            initialValue: mode,
                            decoration: InputDecoration(
                                labelText: tr(context, 'Account', '账户')),
                            items: [
                              DropdownMenuItem(
                                  value: 'login',
                                  child: Text(tr(context, 'Sign in', '登录'))),
                              DropdownMenuItem(
                                  value: 'student',
                                  child: Text(tr(context,
                                      'Create student account', '创建学生账户'))),
                              DropdownMenuItem(
                                  value: 'teacher',
                                  child: Text(tr(
                                      context, 'Apply as a teacher', '申请教师账户')))
                            ],
                            onChanged:
                                busy ? null : (v) => setState(() => mode = v!)),
                        const SizedBox(height: 16),
                        TextField(
                            controller: username,
                            decoration: InputDecoration(
                                labelText: tr(context, 'Username', '用户名')),
                            autofillHints: const [AutofillHints.username]),
                        TextField(
                            controller: password,
                            obscureText: true,
                            decoration: InputDecoration(
                                labelText: tr(context, 'Password', '密码')),
                            onSubmitted: (_) {
                              if (!busy) submit();
                            }),
                        if (mode != 'login')
                          TextField(
                              controller: email,
                              decoration: InputDecoration(
                                  labelText:
                                      tr(context, 'Recovery email', '恢复邮箱'))),
                        if (mode == 'teacher')
                          TextField(
                              controller: display,
                              decoration: InputDecoration(
                                  labelText:
                                      tr(context, 'Teacher name', '教师名称'))),
                        if (mode == 'teacher')
                          OutlinedButton(
                              onPressed: () => act(context, () async {
                                    final chosen = await chooseSubjects(
                                        context, widget.api,
                                        selected: subjects);
                                    if (chosen != null && mounted)
                                      setState(() => subjects = chosen);
                                  }),
                              child: Text(tr(context,
                                  'Choose teaching subjects', '选择教学科目'))),
                        if (error != null)
                          Padding(
                              padding: const EdgeInsets.symmetric(vertical: 16),
                              child: SelectableText('$error',
                                  style: TextStyle(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .error))),
                        const SizedBox(height: 24),
                        FilledButton(
                            onPressed: busy ? null : submit,
                            child: Text(busy
                                ? tr(context, 'Please wait…', '请稍候…')
                                : tr(context, 'Continue', '继续'))),
                        TextButton(
                            onPressed: () => openPage(
                                context, RecoveryPage(api: widget.api)),
                            child:
                                Text(tr(context, 'Forgot password', '忘记密码'))),
                      ])))));
}

class HomePage extends StatefulWidget {
  const HomePage({super.key, required this.api, required this.language});
  final AgentApi api;
  final VoidCallback language;
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final page = GlobalKey<_RemotePageState>();
  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(
          title: Text('Agent Tutor · ${widget.api.profile?['username']}'),
          actions: [
            IconButton(
                onPressed: widget.language,
                tooltip: 'English / 中文',
                icon: const Icon(Icons.translate)),
            IconButton(
                onPressed: () =>
                    openPage(context, AccountPage(api: widget.api)),
                tooltip: tr(context, 'Account', '账户'),
                icon: const Icon(Icons.person_outline)),
            IconButton(
                onPressed: () => act(context, widget.api.logout),
                tooltip: tr(context, 'Sign out', '退出登录'),
                icon: const Icon(Icons.logout))
          ]),
      body: RemotePage(
          key: page,
          load: () => widget.api.get('/learning/courses'),
          builder: (context, data, refresh) {
            final courses = objects(data);
            return RefreshIndicator(
                onRefresh: () async => refresh(),
                child: ListView(padding: const EdgeInsets.all(20), children: [
                  Wrap(spacing: 12, runSpacing: 10, children: [
                    FilledButton.tonalIcon(
                        onPressed: () =>
                            openPage(context, MarketplacePage(api: widget.api)),
                        icon: const Icon(Icons.school_outlined),
                        label: Text(tr(context, 'Find courses', '寻找课程'))),
                    OutlinedButton.icon(
                        onPressed: () =>
                            openPage(context, MistakesPage(api: widget.api)),
                        icon: const Icon(Icons.book_outlined),
                        label: Text(tr(context, 'Mistake Book', '错题本'))),
                    if (widget.api.profile?['is_teacher'] == true)
                      FilledButton.tonalIcon(
                          onPressed: () =>
                              openPage(context, TeacherPage(api: widget.api)),
                          icon: const Icon(Icons.edit_note),
                          label: Text(tr(context, 'Teaching', '教学管理'))),
                    if (widget.api.role == 'admin' ||
                        widget.api.profile?['can_moderate'] == true)
                      FilledButton.tonalIcon(
                          onPressed: () =>
                              openPage(context, AdminPage(api: widget.api)),
                          icon: const Icon(Icons.admin_panel_settings_outlined),
                          label: Text(tr(context, 'Administration', '管理'))),
                    IconButton(
                        onPressed: refresh,
                        tooltip: tr(context, 'Refresh', '刷新'),
                        icon: const Icon(Icons.refresh)),
                  ]),
                  const SizedBox(height: 28),
                  Text(tr(context, 'Your courses', '我的课程'),
                      style: Theme.of(context).textTheme.headlineSmall),
                  const SizedBox(height: 16),
                  if (widget.api.role.contains('pending'))
                    Text(tr(
                        context,
                        'Your teacher application is awaiting approval.',
                        '教师申请正在等待审核。')),
                  if (courses.isEmpty)
                    Padding(
                        padding: const EdgeInsets.symmetric(vertical: 28),
                        child: Text(tr(
                            context,
                            'No courses yet. Find a course to request enrollment.',
                            '尚未加入课程。请查找课程并申请加入。'))),
                  for (final course in courses)
                    Card(
                        child: ListTile(
                            contentPadding: const EdgeInsets.all(20),
                            title: Text(text(course['title'])),
                            subtitle: Text(
                                '${text(course['teacher_name'])}\n${text(course['description'])}'),
                            isThreeLine: true,
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () => openPage(
                                context,
                                CoursePage(
                                    api: widget.api,
                                    courseId: integer(course['id']))))),
                ]));
          }));
}
