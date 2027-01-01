import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../data/api.dart';
import '../../data/session.dart';
import '../../theme/swivt_theme.dart';
import '../../widgets/common.dart';
import '../../widgets/forms.dart';
import '../../widgets/live.dart';
import '../../widgets/skeleton.dart';

/// The user's applications to add a restaurant, and starting a new one.
class Applications extends StatelessWidget {
  const Applications({super.key});

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    return ApiView(
      skeleton: const [
        PartHeading('Applications', actions: [Bone(width: 140)]),
        SkeletonRows(count: 2),
      ],
      load: () => session.list('restaurant-applications'),
      builder: (context, applications, reload) {
        Future<void> open(Json a) async {
          await showSwivtDialog<void>(
            context,
            title: a['business_name'] as String,
            builder: (_) => _Application(a['id'] as int),
          );
          reload();
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PartHeading(
              'Applications',
              actions: [
                PrimaryAction(
                  label: 'Add restaurant',
                  onTap: () async {
                    final created = await showSwivtDialog<Json>(
                      context,
                      title: 'Add a restaurant',
                      builder: (_) => const _ApplicationForm(),
                    );
                    if (created != null && context.mounted) await open(created);
                  },
                ),
              ],
            ),
            RowsPanel(
              empty: 'No applications.',
              rows: [
                for (final a in applications)
                  LiveRow(
                    title: a['business_name'] as String,
                    subtitle: [
                      a['address'],
                      a['city'],
                    ].where((x) => x != null).join(', '),
                    trailing: [applicationStatus(a)],
                    onTap: () => open(a),
                  ),
              ],
            ),
          ],
        );
      },
    );
  }
}

StatusLabel applicationStatus(Json application) =>
    StatusLabel(switch (application['status']) {
      'submitted' => 'In review',
      'draft' => 'Not sent yet',
      final s => words('$s'),
    }, good: application['status'] == 'approved');

/// Starts an application, or edits [application]. Closes with the saved one.
class _ApplicationForm extends StatefulWidget {
  const _ApplicationForm([this.application]);
  final Json? application;

  @override
  State<_ApplicationForm> createState() => _ApplicationFormState();
}

class _ApplicationFormState extends State<_ApplicationForm> with ApiForm {
  late final _fields = {
    for (final f in [
      'business_name',
      'registration_number',
      'tax_number',
      'contact_phone',
      'contact_email',
      'city',
      'address',
      'description',
    ])
      f: TextEditingController(text: '${widget.application?[f] ?? ''}'),
    for (final f in ['name', 'address', 'latitude', 'longitude'])
      'branch_$f': TextEditingController(
        text: '${(widget.application?['branch'] as Map?)?[f] ?? ''}',
      ),
  };

  @override
  void dispose() {
    for (final c in _fields.values) {
      c.dispose();
    }
    super.dispose();
  }

  SwivtInput _input(
    String field,
    String label,
    int max, {
    bool optional = true,
    String? hint,
    int lines = 1,
    String? Function(String?)? check,
  }) => SwivtInput(
    label: label,
    controller: _fields[field],
    hint: hint,
    optional: optional,
    maxLines: lines,
    validator: (v) => maxLength(max)(v) ?? check?.call(v),
  );

  SwivtInput _degrees(
    String field,
    String other,
    String label,
    double limit,
    String hint,
  ) =>
      _input(field, label, 20, hint: hint, check: (v) {
        if (v!.trim().isEmpty) {
          return _fields[other]!.text.trim().isEmpty
              ? null
              : 'Add both, or neither';
        }
        final n = double.tryParse(v.trim());
        return n == null || n.abs() > limit
            ? 'Enter a number such as $hint'
            : null;
      });

  Future<void> _save() async {
    Json? saved;
    await send(() async {
      final id = widget.application?['id'];
      final reply = await SessionScope.read(context).call(
        id == null ? 'POST' : 'PATCH',
        'restaurant-applications${id == null ? '' : '/$id'}',
        {for (final f in _fields.entries) f.key: textOrNull(f.value)},
      );
      saved = reply['data'] as Json;
    }, then: () => Navigator.of(context).pop(saved));
  }

  @override
  Widget build(BuildContext context) => ProductForm(
    formKey: formKey,
    children: [
      const FormIntro(
        'This saves your details. DumaBuy reviews every new restaurant before it can take orders.',
      ),
      _input('business_name', 'Restaurant name', 150, optional: false),
      FormTwo(
        _input('registration_number', 'Registration number (optional)', 64),
        _input('tax_number', 'TPIN (optional)', 32),
      ),
      FormTwo(
        _input(
          'contact_phone',
          'Business phone',
          32,
          hint: '+265',
          check: (v) =>
              v!.trim().isEmpty && _fields['contact_email']!.text.trim().isEmpty
              ? 'Add a phone number or an email'
              : null,
        ),
        _input('contact_email', 'Business email', 255, check: validEmail),
      ),
      FormTwo(
        _input('city', 'City', 100, optional: false),
        _input(
          'branch_name',
          'First branch name (optional)',
          150,
          hint: 'Same as the restaurant',
        ),
      ),
      _input('address', 'Street address', 500, optional: false),
      _input(
        'branch_address',
        'First branch address (optional)',
        500,
        hint: 'Same as the restaurant',
      ),
      FormTwo(
        _degrees('branch_latitude', 'branch_longitude',
            'Branch latitude (optional)', 90, '-13.9626'),
        _degrees('branch_longitude', 'branch_latitude',
            'Branch longitude (optional)', 180, '33.7741'),
      ),
      const FormIntro(
        'Delivery needs the map position. In Google Maps, right-click the branch to copy it.',
      ),
      _input('description', 'About the restaurant (optional)', 2000, lines: 5),
      if (error != null) InlineError(error!),
      FormSubmit(label: 'Save', busy: busy, onPressed: _save),
    ],
  );
}

/// One application: its details, what DumaBuy asks for, and the next step.
class _Application extends StatelessWidget {
  const _Application(this.id);
  final int id;

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    final path = 'restaurant-applications/$id';
    return ApiView(
      skeleton: const [
        Align(
            alignment: Alignment.centerLeft,
            child: StatusLabel('In review', good: false)),
        SizedBox(height: 16),
        SkeletonRows(count: 3, status: false),
        SizedBox(height: 20),
        PartHeading('Your documents'),
        SkeletonRows(count: 2),
      ],
      load: () => session.one(path),
      builder: (context, a, reload) {
        final status = a['status'];
        final editable = status == 'draft' || status == 'changes_requested';
        final takesDocuments =
            status == 'submitted' || status == 'changes_requested';
        final documents = [
          for (final d in (a['documents'] as List).cast<Json>())
            if (d['status'] == 'live') d,
        ];
        Future<void> run(String method, String rest, String done) async {
          if (await act(
            context,
            () => session.call(method, '$path$rest'),
            done: done,
          )) {
            reload();
          }
        }

        Future<void> upload([Json? requirement]) async {
          final file = await pickFile(documentExtensions);
          if (file == null || !context.mounted) return;
          if (await act(
            context,
            () => session.upload('$path/documents', 'file', file, {
              if (requirement != null) 'requirement_id': '${requirement['id']}',
            }),
            done: 'Document sent',
          )) {
            reload();
          }
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Align(alignment: Alignment.centerLeft, child: applicationStatus(a)),
            const SizedBox(height: 16),
            for (final note in [a['review_note'], a['rejection_reason']])
              if (note != null) ...[
                InlineError('DumaBuy says: $note'),
                const SizedBox(height: 16),
              ],
            ApplicationFacts(a),
            if ((a['requirements'] as List).isNotEmpty) ...[
              const SizedBox(height: 14),
              const PartHeading('What DumaBuy needs'),
              RowsPanel(
                rows: [
                  for (final r in (a['requirements'] as List).cast<Json>())
                    _requirement(r, documents, takesDocuments, upload),
                ],
              ),
            ],
            if (documents.isNotEmpty || takesDocuments) ...[
              const SizedBox(height: 20),
              PartHeading(
                'Your documents',
                actions: [
                  if (takesDocuments)
                    OutlineAction(label: 'Upload another', onTap: upload),
                ],
              ),
              RowsPanel(
                empty: 'No documents yet. PDF or photo, up to 10 MB.',
                rows: [
                  for (final d in documents)
                    LiveRow(
                      title: d['original_name'] as String,
                      subtitle: 'Sent ${whenText(d['uploaded_at'])}',
                      trailing: [
                        IconAction(
                          LucideIcons.eye,
                          'Open ${d['original_name']}',
                          () => viewDocument(
                            context,
                            '$path/documents/${d['id']}/download',
                            d['original_name'] as String,
                          ),
                        ),
                        if (takesDocuments)
                          IconAction(
                            LucideIcons.trash2,
                            'Remove ${d['original_name']}',
                            () async {
                              if (!await confirm(context,
                                  title: 'Remove ${d['original_name']}?',
                                  text: 'DumaBuy no longer has it. To send it again you need the file.',
                                  action: 'Remove document',
                                  keep: 'Keep it')) {
                                return;
                              }
                              if (!context.mounted) return;
                              await run(
                                'DELETE',
                                '/documents/${d['id']}',
                                'Document removed',
                              );
                            },
                          ),
                      ],
                    ),
                ],
              ),
            ],
            if (editable && a['business_structure'] == null) ...[
              const SizedBox(height: 16),
              const FormIntro(
                'This can’t be sent for review yet: it needs a business type, and DumaBuy hasn’t opened that list to restaurants. Your details are saved.',
              ),
            ],
            if (editable || status == 'submitted') ...[
              const SizedBox(height: 20),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (editable && a['business_structure'] != null)
                    PrimaryAction(
                      label: 'Send for review',
                      icon: null,
                      onTap: () async {
                        if (!await confirm(context,
                            title: 'Send this for review?',
                            text: 'You can’t change your details while DumaBuy reviews them.',
                            action: 'Send for review',
                            keep: 'Not yet')) {
                          return;
                        }
                        if (!context.mounted) return;
                        await run('POST', '/submit', 'Sent for review');
                      },
                    ),
                  if (editable)
                    OutlineAction(
                      label: 'Edit details',
                      onTap: () async {
                        if (await showSwivtDialog<Json>(
                              context,
                              title: 'Edit details',
                              builder: (_) => _ApplicationForm(a),
                            ) !=
                            null) {
                          reload();
                        }
                      },
                    ),
                  OutlineAction(
                    label: 'Withdraw application',
                    onTap: () async {
                      if (await confirm(
                        context,
                        title: 'Withdraw this application?',
                        text:
                            'DumaBuy stops reviewing it. To try again you start a new one.',
                        action: 'Withdraw',
                      )) {
                        await run('POST', '/withdraw', 'Application withdrawn');
                      }
                    },
                  ),
                ],
              ),
            ],
          ],
        );
      },
    );
  }

  Widget _requirement(
    Json r,
    List<Json> documents,
    bool takesDocuments,
    Future<void> Function(Json) upload,
  ) {
    final sent = documents
        .where((d) => d['requirement_id'] == r['id'])
        .map((d) => d['original_name'])
        .join(', ');
    return LiveRow(
      title: r['title'] as String,
      subtitle: [
        r['is_required'] == true ? 'Required' : 'If you have it',
        if (r['note'] != null) '${r['note']}',
        if (sent.isNotEmpty) 'Sent: $sent',
      ].join(' · '),
      trailing: [
        if (r['status'] != 'outstanding')
          StatusLabel(words(r['status'] as String), good: true)
        else if (takesDocuments)
          OutlineAction(label: 'Upload', onTap: () => upload(r)),
      ],
    );
  }
}

/// What was filled in, as both the applicant and the reviewer see it.
class ApplicationFacts extends StatelessWidget {
  const ApplicationFacts(this.application, {super.key});
  final Json application;

  @override
  Widget build(BuildContext context) {
    final a = application;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (label, value) in [
          ('Business type', (a['business_structure'] as Map?)?['name']),
          ('Registration number', a['registration_number']),
          ('TPIN', a['tax_number']),
          ('Phone', a['contact_phone']),
          ('Email', a['contact_email']),
          ('City', a['city']),
          ('Address', a['address']),
          ('First branch', (a['branch'] as Map)['name']),
          ('Branch address', (a['branch'] as Map)['address']),
          if ((a['branch'] as Map)['latitude'] != null)
            (
              'Map position',
              '${(a['branch'] as Map)['latitude']}, ${(a['branch'] as Map)['longitude']}',
            ),
          ('About', a['description']),
        ])
          if (value != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 150,
                    child: Text(
                      label,
                      style: sans(16, color: SwivtColors.text3),
                    ),
                  ),
                  Expanded(child: Text('$value', style: sans(16, height: 1.4))),
                ],
              ),
            ),
      ],
    );
  }
}
