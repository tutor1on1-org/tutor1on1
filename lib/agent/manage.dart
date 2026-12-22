import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../ui/widgets/action_indicators.dart';
import 'api.dart';
import 'app.dart';
import 'study.dart';
import 'author.dart';

class Field {
  const Field(this.keyName, this.label,
      {this.value = '',
      this.secret = false,
      this.lines = 1,
      this.number = false,
      this.options});
  final String keyName, label, value;
  final bool secret, number;
  final int lines;
  final List<String>? options;
}

Future<Json?> fields(
    BuildContext context, String title, List<Field> fields) async {
  final controls = {
    for (final f in fields)
      f.keyName: TextEditingController(
          text: f.options != null && !f.options!.contains(f.value)
              ? f.options!.first
              : f.value)
  };
  final result = await showDialog<Json>(
      context: context,
      builder: (context) => AlertDialog(
              title: Text(title),
              content: SizedBox(
                  width: 520,
                  child: SingleChildScrollView(
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                    for (final f in fields)
                      Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: f.options == null
                              ? TextField(
                                  controller: controls[f.keyName],
                                  obscureText: f.secret,
                                  maxLines: f.secret ? 1 : f.lines,
                                  keyboardType:
                                      f.number ? TextInputType.number : null,
                                  decoration:
                                      InputDecoration(labelText: f.label))
                              : DropdownButtonFormField<String>(
                                  initialValue: f.options!.contains(f.value)
                                      ? f.value
                                      : f.options!.first,
                                  decoration:
                                      InputDecoration(labelText: f.label),
                                  items: f.options!
                                      .map((s) => DropdownMenuItem(
                                          value: s, child: Text(s)))
                                      .toList(),
                                  onChanged: (s) =>
                                      controls[f.keyName]!.text = s!))
                  ]))),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: Text(tr(context, 'Cancel', '取消'))),
                FilledButton(
                    onPressed: () {
                      final out = <String, dynamic>{};
                      for (final f in fields) {
                        final s = controls[f.keyName]!.text;
                        out[f.keyName] = f.number ? (num.tryParse(s) ?? 0) : s;
                      }
                      Navigator.pop(context, out);
                    },
                    child: Text(tr(context, 'Save', '保存')))
              ]));
  for (final c in controls.values) {
    c.dispose();
  }
  return result;
}

Future<List<int>?> chooseSubjects(BuildContext context, AgentApi api,
    {List<int> selected = const []}) async {
  final labels =
      objects(await api.request('GET', '/subject-labels', auth: false));
  if (!context.mounted) return null;
  final chosen = selected.toSet();
  return showDialog<List<int>>(
      context: context,
      builder: (context) => StatefulBuilder(
          builder: (context, update) => AlertDialog(
                  title: Text(tr(context, 'Subjects', '科目')),
                  content: SizedBox(
                      width: 420,
                      child: SingleChildScrollView(
                          child:
                              Column(mainAxisSize: MainAxisSize.min, children: [
                        for (final label in labels)
                          CheckboxListTile(
                              title: Text(text(label['name'])),
                              value: chosen
                                  .contains(integer(label['subject_label_id'])),
                              onChanged: (value) => update(() {
                                    if (value == true) {
                                      chosen.add(
                                          integer(label['subject_label_id']));
                                    } else {
                                      chosen.remove(
                                          integer(label['subject_label_id']));
                                    }
                                  }))
                      ]))),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(context),
                        child: Text(tr(context, 'Cancel', '取消'))),
                    FilledButton(
                        onPressed: () =>
                            Navigator.pop(context, chosen.toList()),
                        child: Text(tr(context, 'Save', '保存')))
                  ])));
}

class RecoveryPage extends StatelessWidget {
  const RecoveryPage({super.key, required this.api});
  final AgentApi api;
  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(title: Text(tr(context, 'Password recovery', '找回密码'))),
      body: ListView(padding: const EdgeInsets.all(24), children: [
        ListTile(
            title: Text(tr(context, 'Request recovery email', '发送找回密码邮件')),
            onTap: () => act(context, () async {
                  final v = await fields(
                      context,
                      tr(context, 'Recovery email', '恢复邮箱'),
                      [Field('email', tr(context, 'Email', '邮箱'))]);
                  if (v == null) return;
                  await api.post('/auth/request-recovery', v, auth: false);
                  if (context.mounted)
                    await showDialog<void>(
                        context: context,
                        builder: (c) => AlertDialog(
                                content: Text(tr(
                                    c,
                                    'If the address is registered, recovery instructions will be sent.',
                                    '如该邮箱已注册，将收到恢复说明。')),
                                actions: [
                                  TextButton(
                                      onPressed: () => Navigator.pop(c),
                                      child: const Text('OK'))
                                ]));
                })),
        ListTile(
            title: Text(tr(context, 'Reset with recovery code', '使用恢复码重置')),
            onTap: () => act(context, () async {
                  final v = await fields(
                      context, tr(context, 'Reset password', '重置密码'), [
                    Field('email', tr(context, 'Email', '邮箱')),
                    Field(
                        'recovery_token', tr(context, 'Recovery code', '恢复码')),
                    Field('new_password', tr(context, 'New password', '新密码'),
                        secret: true)
                  ]);
                  if (v != null) {
                    await api.post('/auth/reset-password', v, auth: false);
                    if (context.mounted) Navigator.pop(context);
                  }
                })),
      ]));
}

class AccountPage extends StatelessWidget {
  const AccountPage({super.key, required this.api});
  final AgentApi api;
  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(title: Text(tr(context, 'Account', '账户'))),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        ListTile(
            title: Text(text(api.profile?['username'])),
            subtitle: Text(text(api.profile?['email']))),
        ListTile(
            title: Text(tr(context, 'Tutor settings', '导师设置')),
            onTap: () => openPage(context, SettingsPage(api: api))),
        ListTile(
            title: Text(tr(context, 'Change password', '修改密码')),
            onTap: () => act(context, () async {
                  final v = await fields(
                      context, tr(context, 'Change password', '修改密码'), [
                    Field('current_password',
                        tr(context, 'Current password', '当前密码'),
                        secret: true),
                    Field('new_password', tr(context, 'New password', '新密码'),
                        secret: true)
                  ]);
                  if (v != null) await api.post('/auth/change-password', v);
                })),
        ListTile(
            title: Text(tr(context, 'Recovery email', '恢复邮箱')),
            onTap: () => act(context, () async {
                  final v = await fields(
                      context, tr(context, 'Recovery email', '恢复邮箱'), [
                    Field('email', tr(context, 'Email', '邮箱'),
                        value: text(api.profile?['email'])),
                    Field('current_password',
                        tr(context, 'Current password', '当前密码'),
                        secret: true)
                  ]);
                  if (v != null) await api.post('/account/recovery-email', v);
                })),
        ListTile(
            title: Text(tr(context, 'Signed-in devices', '登录设备')),
            onTap: () => openPage(
                context,
                ApiListPage(
                    api: api,
                    title: tr(context, 'Devices', '设备'),
                    path: '/account/devices',
                    titleFor: (v) => text(v['device_name']),
                    subtitleFor: (v) =>
                        '${v['platform']} · ${v['last_seen_at']}',
                    actions: (context, v, refresh) => [
                          TextButton(
                              onPressed: () => act(context, () async {
                                    if (await confirm(
                                        context,
                                        tr(context, 'Remove this device?',
                                            '移除此设备？'))) {
                                      await api.post(
                                          '/account/devices/${Uri.encodeComponent(text(v['device_key']))}/delete',
                                          {});
                                      refresh();
                                    }
                                  }),
                              child: Text(tr(context, 'Remove', '移除')))
                        ]))),
        ListTile(
            title: Text(tr(context, 'Enrollments and requests', '已加入课程与申请')),
            onTap: () => openPage(context, EnrollmentPage(api: api))),
      ]));
}

class SettingsPage extends StatelessWidget {
  const SettingsPage(
      {super.key,
      required this.api,
      this.courseId = 0,
      this.studentId = 0,
      this.kind = 'preferences'});
  final AgentApi api;
  final int courseId, studentId;
  final String kind;
  String get path =>
      '/learning/settings?course_id=$courseId&student_id=$studentId&kind=$kind';
  Widget _promptTemplates(
      BuildContext context, Json response, VoidCallback refresh) {
    final settings = response['data'] as Json;
    final effective = response['effective'] as Json;
    final labels = {
      'shared': tr(context, 'Shared instructions', '通用指令'),
      'learn': tr(context, 'Learn', '讲解'),
      'review_init': tr(context, 'Review init', '出题'),
      'review_cont': tr(context, 'Review continue', '回答反馈'),
    };
    Future<void> save(String name, String content) async {
      await api.post(path, {
        'revision': response['revision'],
        'data': {...settings, name: content}
      });
      refresh();
    }

    return ListView(padding: const EdgeInsets.all(24), children: [
      Text(tr(
          context,
          'Instructions apply to new conversations. Use default restores the inherited instruction or bundled default.',
          '指令适用于新对话。使用默认将恢复继承的指令或内置默认指令。')),
      const SizedBox(height: 16),
      for (final name in labels.keys)
        ExpansionTile(
          key: PageStorageKey('prompt-$name'),
          title: Text(labels[name]!),
          subtitle: Text(text(settings[name]).trim().isNotEmpty
              ? tr(context, 'Custom', '自定义')
              : courseId == 0 && studentId == 0
                  ? tr(context, 'Default', '默认')
                  : tr(context, 'Inherited', '继承')),
          childrenPadding: const EdgeInsets.all(12),
          children: [
            Wrap(spacing: 8, runSpacing: 8, children: [
              ElevatedButton(
                onPressed: () => act(context, () async {
                  final edited = await fields(context, labels[name]!, [
                    Field(name, tr(context, 'Template', '模板'),
                        value: text(effective[name]), lines: 12)
                  ]);
                  if (edited != null) await save(name, text(edited[name]));
                }),
                child: Text(tr(context, 'Edit', '编辑')),
              ),
              TextButton(
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (context) => AlertDialog(
                    title: Text(labels[name]!),
                    content: SizedBox(
                      width: 640,
                      child: SingleChildScrollView(
                        child: SelectableText(text(effective[name])),
                      ),
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(context),
                        child: Text(tr(context, 'Close', '关闭')),
                      ),
                    ],
                  ),
                ),
                child: Text(tr(context, 'Preview', '预览')),
              ),
              TextButton(
                onPressed: () => act(context, () => save(name, '')),
                child: Text(tr(context, 'Use default', '使用默认')),
              ),
            ]),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: SelectableText(text(effective[name]),
                  key: PageStorageKey('prompt-text-$name')),
            ),
          ],
        ),
    ]);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(
          title: Text(kind == 'prompts'
              ? tr(context, 'Tutor instructions', '导师指令')
              : kind == 'pass_rule'
                  ? tr(context, 'Pass rules', '通过规则')
                  : kind == 'profile'
                      ? tr(context, 'Student context', '学生背景')
                      : tr(context, 'Tutor settings', '导师设置'))),
      body: RemotePage(
          load: () => api.get(path),
          builder: (context, data, refresh) {
            final v = data as Json;
            final settings = v['data'] as Json;
            if (kind == 'prompts') {
              return _promptTemplates(context, v, refresh);
            }
            final names = kind == 'pass_rule'
                ? [
                    'easy_weight',
                    'medium_weight',
                    'hard_weight',
                    'pass_threshold'
                  ]
                : kind == 'profile'
                    ? [
                        'grade_level',
                        'reading_level',
                        'preferred_language',
                        'interests',
                        'preferred_tone',
                        'preferred_pace',
                        'preferred_format',
                        'support_notes'
                      ]
                    : ['model', 'effort'];
            final labels = {
              'easy_weight': tr(context, 'Easy answer weight', '简单题权重'),
              'medium_weight': tr(context, 'Medium answer weight', '中等题权重'),
              'hard_weight': tr(context, 'Hard answer weight', '难题权重'),
              'pass_threshold': tr(context, 'Pass threshold', '通过阈值'),
              'grade_level': tr(context, 'Grade level', '年级'),
              'reading_level': tr(context, 'Reading level', '阅读水平'),
              'preferred_language': tr(context, 'Preferred language', '偏好语言'),
              'interests': tr(context, 'Interests', '兴趣'),
              'preferred_tone': tr(context, 'Tone', '语气'),
              'preferred_pace': tr(context, 'Pace', '节奏'),
              'preferred_format': tr(context, 'Format', '形式'),
              'support_notes': tr(context, 'Support notes', '辅助说明'),
              'preferences_text': tr(context, 'Learning preferences', '学习偏好'),
              'language': tr(context, 'Language', '语言'),
              'learning_goals': tr(context, 'Learning goals', '学习目标'),
              'model': tr(context, 'Model', '模型'),
              'effort': tr(context, 'Reasoning effort', '推理强度')
            };
            final effective = v['effective'] as Json? ?? {};
            return ListView(padding: const EdgeInsets.all(24), children: [
              if (kind == 'preferences')
                SwitchListTile(
                    title: Text(tr(context, 'Enter to send', '按 Enter 发送')),
                    subtitle: Text(tr(
                        context,
                        'Off: Ctrl+Enter to send. Shift+Enter always inserts a new line.',
                        '关闭时按 Ctrl+Enter 发送。Shift+Enter 始终换行。')),
                    value: settings['enter_to_send'] == true,
                    onChanged: (value) => act(context, () async {
                          await api.post(path, {
                            'revision': v['revision'],
                            'data': {...settings, 'enter_to_send': value}
                          });
                          refresh();
                        })),
              for (final name in names)
                ListTile(
                    title: Text(labels[name]!),
                    subtitle: Text(
                        text(settings[name]).isEmpty
                            ? (effective.containsKey(name)
                                ? '${text(effective[name])} (${tr(context, 'inherited', '继承')})'
                                : tr(context, 'Default', '默认'))
                            : text(settings[name]),
                        maxLines: null),
                    onTap: () => act(context, () async {
                          final edited = await fields(context, labels[name]!, [
                            Field(name, labels[name]!,
                                value: text(settings[name]).isNotEmpty
                                    ? text(settings[name])
                                    : name == 'model'
                                        ? 'gpt-5.6-luna'
                                        : name == 'effort'
                                            ? 'max'
                                            : '',
                                lines: kind == 'profile' ? 4 : 1,
                                number: kind == 'pass_rule',
                                options: name == 'model'
                                    ? [
                                        'gpt-5.6-luna',
                                        'gpt-5.6-sol',
                                        'gpt-5.6-terra'
                                      ]
                                    : name == 'effort'
                                        ? [
                                            'low',
                                            'medium',
                                            'high',
                                            'xhigh',
                                            'max'
                                          ]
                                        : null)
                          ]);
                          if (edited != null) {
                            await api.post(path, {
                              'revision': v['revision'],
                              'data': {...settings, ...edited}
                            });
                            refresh();
                          }
                        })),
            ]);
          }));
}

class ApiListPage extends StatelessWidget {
  const ApiListPage(
      {super.key,
      required this.api,
      required this.title,
      required this.path,
      required this.titleFor,
      this.subtitleFor,
      this.actions,
      this.header});
  final AgentApi api;
  final String title, path;
  final String Function(Json) titleFor;
  final String Function(Json)? subtitleFor;
  final List<Widget> Function(BuildContext, Json, VoidCallback)? actions;
  final Widget Function(BuildContext, VoidCallback)? header;
  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(title: Text(title)),
      body: RemotePage(
          load: () => api.get(path),
          builder: (context, data, refresh) {
            final rows = objects(data);
            return ListView(padding: const EdgeInsets.all(20), children: [
              Row(children: [
                Expanded(
                    child: header?.call(context, refresh) ??
                        const SizedBox.shrink()),
                IconButton(onPressed: refresh, icon: const Icon(Icons.refresh))
              ]),
              if (rows.isEmpty) Text(tr(context, 'No entries.', '暂无记录。')),
              for (final v in rows)
                Card(
                    child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              PendingCountBadge(
                                  count: v['status'] == 'pending' ? 1 : 0,
                                  child: Text(titleFor(v),
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleMedium)),
                              if (subtitleFor != null) Text(subtitleFor!(v)),
                              if (actions != null)
                                Wrap(
                                    spacing: 10,
                                    runSpacing: 6,
                                    children: actions!(context, v, refresh))
                            ])))
            ]);
          }));
}

class MarketplacePage extends StatelessWidget {
  const MarketplacePage({super.key, required this.api});
  final AgentApi api;
  @override
  Widget build(BuildContext context) => ApiListPage(
      api: api,
      title: tr(context, 'Find courses', '寻找课程'),
      path: '/catalog/courses',
      titleFor: (v) => text(v['subject']),
      subtitleFor: (v) => '${v['teacher_name']}\n${v['description']}',
      actions: (context, v, refresh) => [
            TextButton(
                onPressed: () => act(context, () async {
                      final form = await fields(context,
                          tr(context, 'Request enrollment', '申请加入课程'), [
                        Field('message',
                            tr(context, 'Message to teacher', '给教师的留言'),
                            lines: 3)
                      ]);
                      if (form != null) {
                        await api.post('/enrollment-requests', {
                          'course_id': v['course_id'],
                          'teacher_id': v['teacher_id'],
                          ...form
                        });
                        refresh();
                      }
                    }),
                child: Text(tr(context, 'Request enrollment', '申请加入')))
          ]);
}

class EnrollmentPage extends StatelessWidget {
  const EnrollmentPage({super.key, required this.api});
  final AgentApi api;
  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(title: Text(tr(context, 'Enrollments', '课程报名'))),
      body: ListView(children: [
        ListTile(
            title: Text(tr(context, 'Enrollment requests', '报名申请')),
            onTap: () => openPage(
                context,
                ApiListPage(
                    api: api,
                    title: tr(context, 'Enrollment requests', '报名申请'),
                    path: '/enrollment-requests',
                    titleFor: (v) => text(v['course_subject']),
                    subtitleFor: (v) => text(v['status'])))),
        ListTile(
            title: Text(tr(context, 'Quit requests', '退课申请')),
            onTap: () => openPage(
                context,
                ApiListPage(
                    api: api,
                    title: tr(context, 'Quit requests', '退课申请'),
                    path: '/enrollments/quit-requests',
                    titleFor: (v) => text(v['course_subject']),
                    subtitleFor: (v) => text(v['status'])))),
        RemotePage(
            load: () => api.get('/enrollments'),
            builder: (context, data, refresh) => Column(children: [
                  for (final v in objects(data))
                    ListTile(
                        title: Text(text(v['course_subject'])),
                        subtitle: Text(text(v['status'])),
                        trailing: TextButton(
                            onPressed: () => act(context, () async {
                                  final form = await fields(
                                      context,
                                      tr(context, 'Request to leave course',
                                          '申请退出课程'),
                                      [
                                        Field('reason',
                                            tr(context, 'Reason', '原因'),
                                            lines: 3)
                                      ]);
                                  if (form != null) {
                                    await api.post(
                                        '/enrollments/${v['enrollment_id']}/quit-request',
                                        form);
                                    refresh();
                                  }
                                }),
                            child: Text(tr(context, 'Leave course', '退课'))))
                ]))
      ]));
}

class TeacherPage extends StatelessWidget {
  const TeacherPage({super.key, required this.api});
  final AgentApi api;
  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(title: Text(tr(context, 'Teaching', '教学管理'))),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        ListTile(
            title: Text(tr(context, 'Courses', '课程')),
            onTap: () => openPage(context, TeacherCoursesPage(api: api))),
        ListTile(
            title: Text(tr(context, 'Students and progress', '学生与学习进度')),
            onTap: () => openPage(
                context,
                ApiListPage(
                    api: api,
                    title: tr(context, 'Students', '学生'),
                    path: '/teacher/enrollments',
                    titleFor: (v) =>
                        '${v['student_username']} · ${v['course_subject']}',
                    subtitleFor: (v) => text(v['status']),
                    actions: (context, v, refresh) => [
                          TextButton(
                              onPressed: () => openPage(
                                  context,
                                  CoursePage(
                                      api: api,
                                      courseId: integer(v['course_id']),
                                      studentId: integer(
                                          v['student_remote_user_id']))),
                              child: Text(tr(
                                  context, 'Progress and history', '进度与历史'))),
                          for (final scope in ['course', 'global'])
                            for (final kind in [
                              'prompts',
                              'profile',
                              'pass_rule'
                            ])
                              TextButton(
                                  onPressed: () => openPage(
                                      context,
                                      SettingsPage(
                                          api: api,
                                          courseId: scope == 'global'
                                              ? 0
                                              : integer(v['course_id']),
                                          studentId: integer(
                                              v['student_remote_user_id']),
                                          kind: kind)),
                                  child: Text(
                                      '${scope == 'global' ? tr(context, 'All courses: ', '所有课程：') : ''}${kind == 'prompts' ? tr(context, 'Instructions', '指令') : kind == 'profile' ? tr(context, 'Student context', '学生背景') : tr(context, 'Pass rules', '通过规则')}'))
                        ]))),
        for (final pair in [
          ['enrollment-requests', tr(context, 'Enrollment requests', '报名申请')],
          ['quit-requests', tr(context, 'Quit requests', '退课申请')]
        ])
          ListTile(
              title: Text(pair[1]),
              onTap: () => openPage(
                  context,
                  ApprovalPage(
                      api: api, path: '/teacher/${pair[0]}', title: pair[1]))),
        ListTile(
            title: Text(tr(context, 'Study controls and devices', '学习控制与设备')),
            onTap: () => openPage(context, StudyControlsPage(api: api))),
        for (final kind in ['prompts', 'profile', 'pass_rule'])
          ListTile(
              title: Text(kind == 'prompts'
                  ? tr(context, 'Default tutor instructions', '默认导师指令')
                  : kind == 'profile'
                      ? tr(context, 'Default student context', '默认学生背景')
                      : tr(context, 'Default pass rules', '默认通过规则')),
              onTap: () =>
                  openPage(context, SettingsPage(api: api, kind: kind))),
      ]));
}

class TeacherCoursesPage extends StatelessWidget {
  const TeacherCoursesPage({super.key, required this.api});
  final AgentApi api;
  @override
  Widget build(BuildContext context) => ApiListPage(
      api: api,
      title: tr(context, 'Your courses', '我的课程'),
      path: '/teacher/courses',
      titleFor: (v) => text(v['subject']),
      subtitleFor: (v) =>
          '${v['description']}\n${v['visibility']} · ${v['approval_status']}',
      header: (context, refresh) => FilledButton.icon(
          onPressed: () => act(context, () async {
                final v = await fields(
                    context, tr(context, 'Create course', '创建课程'), [
                  Field('subject', tr(context, 'Course title', '课程名称')),
                  Field('grade', tr(context, 'Level', '级别')),
                  Field('description', tr(context, 'Description', '介绍'),
                      lines: 3)
                ]);
                if (v != null) {
                  if (!context.mounted) return;
                  final labels = await chooseSubjects(context, api);
                  if (labels == null) return;
                  await api.post(
                      '/teacher/courses', {...v, 'subject_label_ids': labels});
                  refresh();
                }
              }),
          icon: const Icon(Icons.add),
          label: Text(tr(context, 'Create course', '创建课程'))),
      actions: (context, v, refresh) => [
            TextButton(
                onPressed: () => act(context, () async {
                      final chosen = await chooseSubjects(context, api,
                          selected: objects(v['subject_labels'] ?? [])
                              .map((l) => integer(l['subject_label_id']))
                              .toList());
                      if (chosen != null) {
                        await api.post(
                            '/teacher/courses/${v['course_id']}/subject-labels',
                            {'subject_label_ids': chosen});
                        refresh();
                      }
                    }),
                child: Text(tr(context, 'Subjects', '科目'))),
            TextButton(
                onPressed: () => openPage(
                    context,
                    AuthorPage(
                        api: api,
                        courseId: integer(v['course_id']),
                        title: text(v['subject']))),
                child: Text(tr(context, 'Edit course', '编辑课程'))),
            TextButton(
                onPressed: () => act(context, () async {
                      final picked = await FilePicker.platform.pickFiles(
                          type: FileType.custom,
                          allowedExtensions: ['zip'],
                          withData: true);
                      if (picked == null) return;
                      final file = picked.files.single;
                      if (file.bytes == null)
                        throw StateError('Unable to read ZIP');
                      final bundle = await api.post(
                          '/teacher/courses/${v['course_id']}/bundles?course_name=${Uri.encodeComponent(text(v['subject']))}',
                          {}) as Json;
                      final preview = await api.upload(
                          '/bundles/preview?bundle_id=${bundle['bundle_id']}',
                          file.name,
                          file.bytes!) as Json;
                      if (!context.mounted) return;
                      final approved = await Navigator.push<bool>(
                          context,
                          MaterialPageRoute(
                              builder: (_) =>
                                  UploadReviewPage(preview: preview)));
                      if (approved != true) return;
                      await api.upload(
                          '/bundles/upload?bundle_id=${bundle['bundle_id']}&course_name=${Uri.encodeComponent(text(v['subject']))}&expected_base_version=${preview['base_version']}&expected_hash=${preview['hash']}',
                          file.name,
                          file.bytes!);
                      refresh();
                    }),
                child:
                    Text(tr(context, 'Upload course zip file', '上传课程 ZIP 文件'))),
            TextButton(
                onPressed: () => openPage(
                    context,
                    SettingsPage(
                        api: api,
                        courseId: integer(v['course_id']),
                        kind: 'prompts')),
                child: Text(tr(context, 'Instructions', '指令'))),
            TextButton(
                onPressed: () => act(context, () async {
                      final form = await fields(
                          context, tr(context, 'Course description', '课程介绍'), [
                        Field('description', tr(context, 'Description', '介绍'),
                            value: text(v['description']), lines: 6)
                      ]);
                      if (form != null) {
                        await api.post(
                            '/teacher/courses/${v['course_id']}/metadata',
                            form);
                        refresh();
                      }
                    }),
                child: Text(tr(context, 'Description', '介绍'))),
            TextButton(
                onPressed: () => act(context, () async {
                      final form = await fields(
                          context, tr(context, 'Visibility', '可见范围'), [
                        Field('visibility', tr(context, 'Visibility', '可见范围'),
                            value: text(v['visibility']),
                            options: ['private', 'public'])
                      ]);
                      if (form != null) {
                        await api.post(
                            '/teacher/courses/${v['course_id']}/publish', form);
                        refresh();
                      }
                    }),
                child: Text(tr(context, 'Publish', '发布'))),
            TextButton(
                onPressed: () => openPage(
                    context,
                    ApiListPage(
                        api: api,
                        title: tr(context, 'Course versions', '课程版本'),
                        path:
                            '/teacher/courses/${v['course_id']}/bundle-versions',
                        titleFor: (b) =>
                            '${tr(context, 'Version', '版本')} ${b['version']}',
                        subtitleFor: (b) => text(b['created_at']),
                        actions: (context, b, reload) => [
                              TextButton(
                                  onPressed: () => act(context, () async {
                                        final bytes = await api.download(
                                            '/bundles/download?bundle_version_id=${b['bundle_version_id']}');
                                        await FilePicker.platform.saveFile(
                                            dialogTitle: tr(
                                                context,
                                                'Export course ZIP',
                                                '导出课程 ZIP'),
                                            fileName:
                                                'course_${v['course_id']}_v${b['version']}.zip',
                                            bytes: bytes);
                                      }),
                                  child: Text(
                                      tr(context, 'Export ZIP', '导出 ZIP'))),
                              TextButton(
                                  onPressed: () => act(context, () async {
                                        if (await confirm(
                                            context,
                                            tr(
                                                context,
                                                'Delete this unused version? Versions used by conversations are protected.',
                                                '删除此未使用版本？对话使用的版本将受到保护。'))) {
                                          await api.post(
                                              '/teacher/courses/${v['course_id']}/bundle-versions/${b['bundle_version_id']}/delete',
                                              {});
                                          reload();
                                        }
                                      }),
                                  child: Text(tr(context, 'Delete', '删除')))
                            ])),
                child: Text(tr(context, 'Versions', '版本'))),
            TextButton(
                onPressed: () => act(context, () async {
                      if (await confirm(
                          context,
                          tr(
                              context,
                              'Delete this course and its learning records?',
                              '删除此课程及其学习记录？'))) {
                        await api.post(
                            '/teacher/courses/${v['course_id']}/delete', {});
                        refresh();
                      }
                    }),
                child: Text(tr(context, 'Delete', '删除'))),
          ]);
}

class ApprovalPage extends StatelessWidget {
  const ApprovalPage(
      {super.key, required this.api, required this.path, required this.title});
  final AgentApi api;
  final String path, title;
  @override
  Widget build(BuildContext context) => ApiListPage(
      api: api,
      title: title,
      path: path,
      titleFor: (v) => text(v['student_username'] ??
          v['teacher_display_name'] ??
          v['display_name'] ??
          v['username'] ??
          v['course_subject']),
      subtitleFor: (v) =>
          '${text(v['course_subject'] ?? v['subject'])}\n${text(v['message'] ?? v['reason'])}\n${text(v['status'])}',
      actions: (context, v, refresh) => [
            if (v['status'] == 'pending')
              for (final decision in ['approve', 'reject'])
                TextButton(
                    onPressed: () => act(context, () async {
                          await api
                              .post('$path/${v['request_id']}/$decision', {});
                          refresh();
                        }),
                    child: Text(decision == 'approve'
                        ? tr(context, 'Approve', '批准')
                        : tr(context, 'Reject', '拒绝')))
          ]);
}

class AdminPage extends StatelessWidget {
  const AdminPage({super.key, required this.api});
  final AgentApi api;
  @override
  Widget build(BuildContext context) {
    final root = api.role == 'admin' ? '/admin' : '/subject-admin';
    return Scaffold(
        appBar: AppBar(title: Text(tr(context, 'Administration', '管理'))),
        body: ListView(children: [
          for (final pair in [
            [
              'teacher-registration-requests',
              tr(context, 'Teacher applications', '教师申请')
            ],
            ['course-upload-requests', tr(context, 'Course approvals', '课程审核')]
          ])
            ListTile(
                title: Text(pair[1]),
                onTap: () => openPage(
                    context,
                    ApprovalPage(
                        api: api, path: '$root/${pair[0]}', title: pair[1]))),
          if (api.role == 'admin') ...[
            ListTile(
                title: Text(tr(context, 'Users', '用户')),
                onTap: () => openPage(
                    context,
                    ApiListPage(
                        api: api,
                        title: tr(context, 'Users', '用户'),
                        path: '/admin/users',
                        titleFor: (v) => text(v['username']),
                        subtitleFor: (v) => '${v['role']} · ${v['status']}',
                        actions: (context, v, refresh) => [
                              TextButton(
                                  onPressed: () => act(context, () async {
                                        if (await confirm(
                                            context,
                                            tr(
                                                context,
                                                'Delete this account and its learning data?',
                                                '删除此账户及其学习数据？'))) {
                                          await api.post(
                                              '/admin/users/${v['user_id']}/delete',
                                              {});
                                          refresh();
                                        }
                                      }),
                                  child: Text(tr(context, 'Delete', '删除')))
                            ]))),
            ListTile(
                title: Text(
                    tr(context, 'Subject labels and moderators', '科目标签与管理员')),
                onTap: () => openPage(context, LabelsPage(api: api))),
          ],
        ]));
  }
}

class LabelsPage extends StatelessWidget {
  const LabelsPage({super.key, required this.api});
  final AgentApi api;
  @override
  Widget build(BuildContext context) => ApiListPage(
      api: api,
      title: tr(context, 'Subject labels', '科目标签'),
      path: '/admin/subject-labels',
      titleFor: (v) => text(v['name']),
      subtitleFor: (v) => v['is_active'] == true
          ? tr(context, 'Active', '已启用')
          : tr(context, 'Inactive', '未启用'),
      header: (context, refresh) => TextButton(
          onPressed: () => act(context, () async {
                final v = await fields(
                    context,
                    tr(context, 'Create label', '创建标签'),
                    [Field('name', tr(context, 'Name', '名称'))]);
                if (v != null) {
                  await api
                      .post('/admin/subject-labels', {...v, 'is_active': true});
                  refresh();
                }
              }),
          child: Text(tr(context, 'Create label', '创建标签'))),
      actions: (context, v, refresh) => [
            TextButton(
                onPressed: () => act(context, () async {
                      final f = await fields(
                          context, tr(context, 'Edit label', '编辑标签'), [
                        Field('name', tr(context, 'Name', '名称'),
                            value: text(v['name']))
                      ]);
                      if (f != null) {
                        await api.post(
                            '/admin/subject-labels/${v['subject_label_id']}',
                            {...f, 'is_active': v['is_active']});
                        refresh();
                      }
                    }),
                child: Text(tr(context, 'Edit', '编辑'))),
            TextButton(
                onPressed: () => act(context, () async {
                      await api.post(
                          '/admin/subject-labels/${v['subject_label_id']}', {
                        'name': v['name'],
                        'is_active': v['is_active'] != true
                      });
                      refresh();
                    }),
                child: Text(tr(context, 'Enable / disable', '启用 / 停用'))),
            TextButton(
                onPressed: () => act(context, () async {
                      final f = await fields(context,
                          tr(context, 'Assign subject moderator', '指定科目管理员'), [
                        Field('teacher_user_id',
                            tr(context, 'Teacher user ID', '教师用户 ID'),
                            number: true)
                      ]);
                      if (f != null) {
                        await api.post(
                            '/admin/subject-labels/${v['subject_label_id']}/subject-admins',
                            f);
                        refresh();
                      }
                    }),
                child: Text(tr(context, 'Assign moderator', '指定管理员'))),
            for (final a in objects(v['subject_admins'] ?? []))
              TextButton(
                  onPressed: () => act(context, () async {
                        await api.post(
                            '/admin/subject-labels/${v['subject_label_id']}/subject-admins/${a['teacher_user_id']}/delete',
                            {});
                        refresh();
                      }),
                  child:
                      Text('${tr(context, 'Remove', '移除')} ${a['username']}')),
          ]);
}

class StudyControlsPage extends StatelessWidget {
  const StudyControlsPage({super.key, required this.api});
  final AgentApi api;
  @override
  Widget build(BuildContext context) => ApiListPage(
      api: api,
      title: tr(context, 'Study controls', '学习控制'),
      path: '/teacher/student-devices',
      titleFor: (v) => text(v['student_username']),
      subtitleFor: (v) => objects(v['devices'] ?? [])
          .map((d) =>
              '${d['device_name']} · ${d['online'] == true ? 'Online' : 'Offline'}')
          .join('\n'),
      header: (context, refresh) => TextButton(
          onPressed: () => act(context, () async {
                final v = await fields(
                    context,
                    tr(context, 'Teacher control PIN', '教师控制 PIN'),
                    [Field('control_pin', 'PIN', secret: true)]);
                if (v != null) {
                  await api.post('/teacher/control-pin', v);
                  refresh();
                }
              }),
          child: Text(tr(context, 'Set control PIN', '设置控制 PIN'))),
      actions: (context, v, refresh) => [
            for (final enabled in [true, false])
              TextButton(
                  onPressed: () => act(context, () async {
                        final f = await fields(
                            context,
                            tr(context, 'Confirm with control PIN', '输入控制 PIN'),
                            [Field('control_pin', 'PIN', secret: true)]);
                        if (f != null) {
                          await api.post(
                              '/teacher/students/${v['student_user_id']}/study-mode/override',
                              {...f, 'enabled': enabled});
                          refresh();
                        }
                      }),
                  child: Text(enabled
                      ? tr(context, 'Enable study mode', '启用学习模式')
                      : tr(context, 'Disable study mode', '停用学习模式'))),
            TextButton(
                onPressed: () => openPage(
                    context,
                    SchedulePage(
                        api: api, studentId: integer(v['student_user_id']))),
                child: Text(tr(context, 'Schedules', '时间安排'))),
          ]);
}

class SchedulePage extends StatelessWidget {
  const SchedulePage({super.key, required this.api, required this.studentId});
  final AgentApi api;
  final int studentId;
  String get path => '/teacher/students/$studentId/study-mode/schedules';
  @override
  Widget build(BuildContext context) => ApiListPage(
      api: api,
      title: tr(context, 'Study schedules', '学习时间安排'),
      path: path,
      titleFor: (v) => text(v['display_label']),
      subtitleFor: (v) => text(v['status']),
      header: (context, refresh) => Wrap(spacing: 12, children: [
            TextButton(
                onPressed: () => act(context, () async {
                      final v = await fields(context,
                          tr(context, 'Add one-time schedule', '添加单次安排'), [
                        Field(
                            'start',
                            tr(context, 'Local start (YYYY-MM-DD HH:mm)',
                                '本地开始时间（YYYY-MM-DD HH:mm）'),
                            value: DateTime.now().toString().substring(0, 16)),
                        Field(
                            'end',
                            tr(context, 'Local end (YYYY-MM-DD HH:mm)',
                                '本地结束时间（YYYY-MM-DD HH:mm）'),
                            value: DateTime.now()
                                .add(const Duration(hours: 1))
                                .toString()
                                .substring(0, 16)),
                        Field('control_pin', 'PIN', secret: true)
                      ]);
                      if (v == null) return;
                      await api.post(path, {
                        'mode': 'one_time',
                        'enabled': true,
                        'control_pin': v['control_pin'],
                        'start_at_utc': DateTime.parse(text(v['start']))
                            .toUtc()
                            .toIso8601String(),
                        'end_at_utc': DateTime.parse(text(v['end']))
                            .toUtc()
                            .toIso8601String(),
                        'timezone_name_snapshot': DateTime.now().timeZoneName,
                        'timezone_offset_snapshot_minutes':
                            DateTime.now().timeZoneOffset.inMinutes
                      });
                      refresh();
                    }),
                child: Text(tr(context, 'One-time schedule', '单次安排'))),
            TextButton(
                onPressed: () => act(context, () async {
                      final v = await fields(context,
                          tr(context, 'Add weekly schedule', '添加每周安排'), [
                        Field('local_weekday',
                            tr(context, 'Weekday (1–7)', '星期（1–7）'),
                            value: '1', number: true),
                        Field(
                            'start', tr(context, 'Start (HH:mm)', '开始（HH:mm）'),
                            value: '19:00'),
                        Field('end', tr(context, 'End (HH:mm)', '结束（HH:mm）'),
                            value: '20:00'),
                        Field('control_pin', 'PIN', secret: true)
                      ]);
                      if (v == null) return;
                      int minute(String s) {
                        final p = s.split(':');
                        if (p.length != 2) throw FormatException('Use HH:mm');
                        final h = int.parse(p[0]), m = int.parse(p[1]);
                        if (h < 0 || h > 23 || m < 0 || m > 59)
                          throw FormatException('Invalid time');
                        return h * 60 + m;
                      }

                      await api.post(path, {
                        'mode': 'weekly',
                        'enabled': true,
                        'control_pin': v['control_pin'],
                        'local_weekday': v['local_weekday'],
                        'local_start_minute_of_day': minute(text(v['start'])),
                        'local_end_minute_of_day': minute(text(v['end'])),
                        'timezone_name_snapshot': DateTime.now().timeZoneName,
                        'timezone_offset_snapshot_minutes':
                            DateTime.now().timeZoneOffset.inMinutes
                      });
                      refresh();
                    }),
                child: Text(tr(context, 'Weekly schedule', '每周安排'))),
          ]),
      actions: (context, v, refresh) => [
            TextButton(
                onPressed: () => act(context, () async {
                      final f = await fields(
                          context,
                          tr(context, 'Delete schedule', '删除安排'),
                          [Field('control_pin', 'PIN', secret: true)]);
                      if (f != null) {
                        await api.post('$path/${v['schedule_id']}/delete', f);
                        refresh();
                      }
                    }),
                child: Text(tr(context, 'Delete', '删除')))
          ]);
}
