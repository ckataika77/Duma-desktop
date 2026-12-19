import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../data/api.dart';
import '../../data/session.dart';
import '../../theme/swivt_theme.dart';
import '../../widgets/common.dart';
import '../../widgets/forms.dart';
import '../../widgets/live.dart';
import '../../widgets/skeleton.dart';
import 'application.dart';

/// Restaurants asking to join DumaBuy, for an administrator to decide on.
class ReviewApplications extends StatelessWidget {
  const ReviewApplications({super.key});

  @override
  Widget build(BuildContext context) => SearchList(
        path: 'admin/restaurant-applications',
        hint: 'Business or applicant’s email',
        statuses: const {
          'In review': 'submitted',
          'Sent back': 'changes_requested',
          'Approved': 'approved',
          'Rejected': 'rejected',
          'Withdrawn': 'withdrawn',
          'All': null,
        },
        empty: 'No applications here.',
        row: (a, open) => LiveRow(
          title: a['business_name'] as String,
          subtitle: [
            (a['applicant'] as Map?)?['name'],
            a['city'],
            if (a['submitted_at'] != null) 'sent ${whenText(a['submitted_at'])}',
          ].nonNulls.join(' · '),
          trailing: [applicationStatus(a)],
          onTap: open,
        ),
        detail: (id, back) => _Review(id, back),
      );
}

class _Review extends StatelessWidget {
  const _Review(this.id, this.onBack);
  final int id;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    final path = 'admin/restaurant-applications/$id';
    return ApiView(
      skeleton: const [
        Align(
            alignment: Alignment.centerLeft, child: Bone(width: 150)),
        SizedBox(height: 16),
        OpsToolbar(title: 'The application', actions: [Bone(width: 80)]),
        SizedBox(height: 24),
        SkeletonRows(count: 3, status: false),
        SizedBox(height: 28),
        PartHeading('Documents needed'),
        SkeletonRows(count: 3),
      ],
      load: () => session.one(path),
      builder: (context, a, reload) {
        final open = a['status'] == 'submitted';
        final name = a['business_name'] as String;
        final applicant = a['applicant'] as Map? ?? const {};
        final requirements =
            (a['requirements'] as List? ?? const []).cast<Json>();
        final documents = [
          for (final d in (a['documents'] as List? ?? const []).cast<Json>())
            if (d['status'] == 'live') d,
        ];
        final told = a['rejection_reason'] ?? a['review_note'];

        Future<void> ask(String rest, String field,
            {required String title,
            required String text,
            required String action,
            required String done,
            String label = 'Reason'}) async {
          if (await askWhy(context,
              title: title,
              text: text,
              action: action,
              done: done,
              label: label,
              request: (why) =>
                  session.call('POST', '$path$rest', {field: why}))) {
            reload();
          }
        }

        Future<void> dialog(String title, Widget form) async {
          if (await showSwivtDialog<bool>(context,
                  title: title, builder: (_) => form) ==
              true) {
            reload();
          }
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            BackLink('All applications', onBack),
            OpsToolbar(title: name, actions: [applicationStatus(a)]),
            const SizedBox(height: 8),
            Text(
                [
                  applicant['name'],
                  applicant['email'] ?? applicant['phone'],
                ].nonNulls.join(' · '),
                style: sans(14, color: SwivtColors.text3)),
            const SizedBox(height: 24),
            if (told != null) ...[
              InlineNotice('You told them: $told'),
              const SizedBox(height: 16),
            ],
            Panel(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 10),
              child: ApplicationFacts(a),
            ),
            const SizedBox(height: 28),
            PartHeading('Documents needed', actions: [
              if (open)
                OutlineAction(
                  label: 'Ask for another',
                  icon: LucideIcons.plus,
                  onTap: () => dialog('Ask for a document', _AskForm(path)),
                ),
            ]),
            RowsPanel(empty: 'Nothing was asked for.', rows: [
              for (final r in requirements)
                LiveRow(
                  title: r['title'] as String,
                  subtitle: [
                    r['is_required'] == true ? 'Required' : 'Optional',
                    r['note'],
                    r['waiver_reason'],
                  ].nonNulls.join(' · '),
                  trailing: [
                    StatusLabel(words(r['status'] as String),
                        good: r['status'] != 'outstanding'),
                    if (open && r['status'] == 'outstanding') ...[
                      if (documents.isNotEmpty)
                        OutlineAction(
                          label: 'Accept a document',
                          onTap: () => dialog(r['title'] as String,
                              _AcceptForm(path, r, documents)),
                        ),
                      OutlineAction(
                        label: 'Waive',
                        onTap: () => ask(
                            '/requirements/${r['id']}/waive', 'reason',
                            title: 'Do without “${r['title']}”?',
                            text:
                                'The application can be approved without it. Your reason is kept on record.',
                            action: 'Waive',
                            done: 'Requirement waived'),
                      ),
                    ],
                  ],
                ),
            ]),
            const SizedBox(height: 28),
            const PartHeading('Sent by the applicant'),
            RowsPanel(empty: 'No documents yet.', rows: [
              for (final d in documents)
                LiveRow(
                  title: d['original_name'] as String,
                  subtitle: whenText(d['uploaded_at']),
                  trailing: [
                    OutlineAction(
                        label: 'Open',
                        onTap: () => viewDocument(
                            context,
                            '$path/documents/${d['id']}/download',
                            d['original_name'] as String)),
                    if (open)
                      OutlineAction(
                        label: 'Reject',
                        onTap: () => ask(
                            '/documents/${d['id']}/reject', 'reason',
                            title: 'Reject ${d['original_name']}?',
                            text:
                                'The applicant sees your reason and can send another.',
                            action: 'Reject document',
                            done: 'Document rejected'),
                      ),
                  ],
                ),
            ]),
            if (open) ...[
              const SizedBox(height: 28),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  PrimaryAction(
                    label: 'Approve',
                    icon: null,
                    onTap: () async {
                      if (await confirm(context,
                              title: 'Approve $name?',
                              text:
                                  'This creates the restaurant with its first branch and makes the applicant its owner.',
                              action: 'Approve') &&
                          context.mounted &&
                          await act(context,
                              () => session.call('POST', '$path/approve'),
                              done: '$name approved')) {
                        reload();
                      }
                    },
                  ),
                  OutlineAction(
                    label: 'Ask for changes',
                    onTap: () => ask('/request-changes', 'review_note',
                        title: 'Ask for changes',
                        text: 'The applicant can edit and send it again.',
                        action: 'Send back',
                        done: 'Sent back to the applicant',
                        label: 'What needs changing'),
                  ),
                  OutlineAction(
                    label: 'Reject application',
                    onTap: () => ask('/reject', 'reason',
                        title: 'Reject $name?',
                        text:
                            'This ends the application. The applicant sees your reason.',
                        action: 'Reject',
                        done: 'Application rejected'),
                  ),
                ],
              ),
            ],
          ],
        );
      },
    );
  }
}

class _AskForm extends StatefulWidget {
  const _AskForm(this.path);
  final String path;

  @override
  State<_AskForm> createState() => _AskFormState();
}

class _AskFormState extends State<_AskForm> with ApiForm {
  final _title = TextEditingController();
  final _note = TextEditingController();
  bool _required = true;

  @override
  void dispose() {
    _title.dispose();
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ProductForm(
        formKey: formKey,
        children: [
          SwivtInput(
              label: 'Document',
              controller: _title,
              autofocus: true,
              validator: maxLength(150)),
          SwivtInput(
              label: 'Note for the applicant (optional)',
              controller: _note,
              optional: true,
              maxLines: 5,
              validator: maxLength(1000)),
          Align(
            alignment: Alignment.centerLeft,
            child: SwivtSwitch('They can’t be approved without it', _required,
                (v) => setState(() => _required = v)),
          ),
          if (error != null) InlineError(error!),
          FormSubmit(
            label: 'Ask for it',
            busy: busy,
            onPressed: () => send(() => SessionScope.read(context)
                    .call('POST', '${widget.path}/requirements', {
                  'title': _title.text.trim(),
                  'note': textOrNull(_note),
                  'is_required': _required,
                })),
          ),
        ],
      );
}

/// Says which of the sent [documents] covers a requirement.
class _AcceptForm extends StatefulWidget {
  const _AcceptForm(this.path, this.requirement, this.documents);
  final String path;
  final Json requirement;
  final List<Json> documents;

  @override
  State<_AcceptForm> createState() => _AcceptFormState();
}

class _AcceptFormState extends State<_AcceptForm> with ApiForm {
  /// Numbered, since two files can have the same name.
  late final _names = {
    for (final (i, d) in widget.documents.indexed)
      '${i + 1}. ${d['original_name']}': d,
  };
  late String _chosen = _names.entries
          .where((e) => e.value['requirement_id'] == widget.requirement['id'])
          .firstOrNull
          ?.key ??
      _names.keys.first;

  @override
  Widget build(BuildContext context) => ProductForm(
        formKey: formKey,
        children: [
          SwivtSelect(
              label: 'Which document covers this?',
              value: _chosen,
              options: _names.keys.toList(),
              onChanged: (v) => setState(() => _chosen = v)),
          if (error != null) InlineError(error!),
          FormSubmit(
            label: 'Accept',
            busy: busy,
            onPressed: () => send(() => SessionScope.read(context).call(
                'POST',
                '${widget.path}/requirements/${widget.requirement['id']}/satisfy',
                {'document_id': _names[_chosen]!['id']})),
          ),
        ],
      );
}
