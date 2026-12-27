import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../data/api.dart';
import '../../data/session.dart';
import '../../widgets/ask.dart';
import '../../widgets/common.dart';
import '../../widgets/forms.dart';
import '../../widgets/lists.dart';
import '../../widgets/live.dart';
import '../../widgets/skeleton.dart';
import 'deliveries.dart';
import 'rider_money.dart';

const vehicleNames = {
  'on_foot': 'On foot',
  'bicycle': 'Bicycle',
  'motorcycle': 'Motorbike',
  'car': 'Car',
};

const _papers = {
  'national_id': 'National ID',
  'photo': 'Photo of the rider',
  'driving_licence': 'Driving licence',
  'vehicle_registration': 'Vehicle registration',
  'insurance': 'Insurance',
};

const _riderStatuses = {
  'pending': 'To review',
  'approved': 'Approved',
  'suspended': 'Suspended',
  'rejected': 'Rejected',
};

const _paperStatuses = {
  'pending': 'To check',
  'accepted': 'Accepted',
  'rejected': 'Rejected',
  'removed': 'Replaced',
};

/// What happened to a rider, for the names that don't explain themselves.
const _riderEvents = {
  'submitted': 'Sent the application',
  'returned': 'Sent back to the applicant',
  'document_added': 'Added a document',
  'document_opened': 'Document opened',
  'document_expiring': 'Told that a document runs out',
  'document_deleted': 'Document deleted',
};

const riderSkeleton = [
  Align(alignment: Alignment.centerLeft, child: Bone(width: 130)),
  SizedBox(height: 16),
  OpsToolbar(title: 'A rider', actions: [Bone(width: 80)]),
  SizedBox(height: 24),
  SkeletonRows(count: 4, status: false),
];

Widget _riderStatus(Json r) =>
    StatusLabel(_riderStatuses[r['status']] ?? words(r['status'] as String),
        good: r['status'] == 'approved');

/// A part of a page with its heading.
Widget part(String title, String empty, List<Widget> rows,
        {List<Widget> actions = const []}) =>
    Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PartHeading(title, actions: actions),
        RowsPanel(empty: empty, rows: rows),
      ],
    );

/// People asking to deliver, and those who do.
class OperationsRiders extends StatelessWidget {
  const OperationsRiders({super.key});

  @override
  Widget build(BuildContext context) => QueryList(
        tabs: const {
          'To review': 'admin/riders?status=pending',
          'Approved': 'admin/riders?status=approved',
          'Papers running out': 'admin/riders?documents=expiring',
          'Suspended': 'admin/riders?status=suspended',
          'Rejected': 'admin/riders?status=rejected',
          'All': 'admin/riders',
        },
        intro:
            'Compare what someone wrote with their documents before you approve them. The one who has waited longest comes first.',
        empty: 'No riders here.',
        row: (r, open, _) => LiveRow(
          title: r['display_name'] as String,
          subtitle: [
            vehicleNames[r['vehicle_type']] ??
                words(r['vehicle_type'] as String),
            '${r['area']}, ${r['city']}',
            'sent ${whenText(r['submitted_at'])}',
          ].join(' · '),
          trailing: [_riderStatus(r)],
          onTap: open,
        ),
        detail: (r, back) => RiderDetail(r['reference'] as String, back),
      );
}

/// One rider: who they are, their documents, their work and their money.
class RiderDetail extends StatefulWidget {
  const RiderDetail(this.reference, this.onBack, {super.key});
  final String reference;
  final VoidCallback onBack;

  @override
  State<RiderDetail> createState() => _RiderDetailState();
}

class _RiderDetailState extends State<RiderDetail> {
  /// The delivery or case being looked at, over the rider.
  Widget Function(VoidCallback back)? _over;

  void _open(Widget Function(VoidCallback back) page) =>
      setState(() => _over = page);

  @override
  Widget build(BuildContext context) {
    if (_over case final page?) return page(() => setState(() => _over = null));
    final session = SessionScope.of(context);
    final path = 'admin/riders/${widget.reference}';
    return ApiView(
      skeleton: riderSkeleton,
      load: () => session.one(path),
      builder: (context, r, reload) {
        final status = r['status'];
        final name = r['display_name'] as String;
        final vehicle = r['vehicle'] as Map;
        final documents = (r['documents'] as List).cast<Json>();
        final left = (r['documents_to_accept'] as List).cast<String>();
        final hold = r['legal_hold'] as Map?;

        /// Asks why, sends it, and reads the rider again.
        Future<void> because(String step,
            {required String title,
            required String text,
            required String action,
            required String done}) async {
          if (await askWhy(context,
              title: title,
              text: text,
              action: action,
              done: done,
              request: (why) => strongly(
                  context,
                  () =>
                      session.call('POST', '$path/$step', {'reason': why})))) {
            await reload();
          }
        }

        Future<void> approve() async {
          if (await askFor(context,
              title: 'Approve $name?',
              text:
                  'Type the number on their national ID. DumaBuy keeps only a fingerprint of it, so that nobody rides under two names. They can start straight away.',
              action: 'Approve',
              done: '$name can ride',
              fields: [
                Ask('national_id_number', 'National ID number',
                    max: 64,
                    valid: (v) => RegExp(r'[A-Za-z0-9]').allMatches(v).length < 4
                        ? 'Enter the number as it is on the ID'
                        : null),
              ],
              request: (a) => strongly(
                  context, () => session.call('POST', '$path/approve', a)))) {
            await reload();
          }
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            BackLink('Back', widget.onBack),
            OpsToolbar(kicker: 'Rider', title: name, actions: [_riderStatus(r)]),
            const SizedBox(height: 16),
            if (hold != null) ...[
              InlineNotice(
                  'Legal hold since ${whenText(hold['since'])}: ${hold['reason']}\nNothing about this rider is deleted while it lasts.'),
              const SizedBox(height: 16),
            ],
            if (r['is_account_active'] == false) ...[
              const InlineNotice(
                  'Their DumaBuy account is switched off, so they can’t ride.'),
              const SizedBox(height: 16),
            ],
            if (status == 'pending' && left.isNotEmpty) ...[
              InlineNotice(
                  'Still to accept before you can approve them: ${left.map((d) => _papers[d] ?? words(d)).join(', ')}.'),
              const SizedBox(height: 16),
            ],
            Buttons([
              if (status == 'pending') ...[
                if (left.isEmpty)
                  PrimaryAction(
                      label: 'Approve',
                      icon: LucideIcons.check,
                      onTap: approve),
                OutlineAction(
                  label: 'Ask for changes',
                  onTap: () => because('return',
                      title: 'Send it back?',
                      text:
                          'They can change the application and send it again. They see your reason.',
                      action: 'Send back',
                      done: 'Sent back to the applicant'),
                ),
                OutlineAction(
                  label: 'Reject',
                  onTap: () => because('reject',
                      title: 'Reject $name?',
                      text: 'They see your reason.',
                      action: 'Reject',
                      done: 'Application rejected'),
                ),
              ],
              if (status == 'approved')
                OutlineAction(
                  label: 'Suspend',
                  onTap: () => because('suspend',
                      title: 'Suspend $name?',
                      text:
                          'They go offline and get no more orders. If they are on the way to a restaurant, another rider is found. They see your reason, and can still see what they earned.',
                      action: 'Suspend',
                      done: '$name is suspended'),
                ),
              if (status == 'suspended')
                PrimaryAction(
                  label: 'Let them ride again',
                  icon: LucideIcons.check,
                  onTap: () => because('reactivate',
                      title: 'Let $name ride again?',
                      text: 'They can go online again straight away.',
                      action: 'Let them ride',
                      done: '$name can ride again'),
                ),
              OutlineAction(
                label: hold == null ? 'Start a legal hold' : 'End the legal hold',
                onTap: () => hold == null
                    ? because('legal-hold',
                        title: 'Start a legal hold?',
                        text:
                            'Nothing about this rider is deleted until someone ends it. Use it when a dispute or an investigation needs the records.',
                        action: 'Start the hold',
                        done: 'Legal hold started')
                    : because('legal-hold/end',
                        title: 'End the legal hold?',
                        text:
                            'Their documents are then deleted when their time is up, like anyone else’s.',
                        action: 'End the hold',
                        done: 'Legal hold ended'),
              ),
            ]),
            const SizedBox(height: 24),
            Parts([
              Facts({
                'Name on the ID': r['legal_name'] as String?,
                'Date of birth':
                    dayText(DateTime.parse(r['date_of_birth'] as String)),
                'Lives in': '${r['area']}, ${r['city']}',
                'Vehicle': [
                  vehicleNames[vehicle['type']] ?? vehicle['type'],
                  vehicle['registration'],
                ].nonNulls.join(', '),
                'Now': status != 'approved'
                    ? null
                    : r['is_busy'] == true
                        ? 'On a delivery'
                        : words(r['availability'] as String),
                'Sent': whenText(r['submitted_at']),
                'Decided': whenText(r['decided_at']),
                'You told them': r['reason'] as String?,
              }),
              _documents(session, path, r, documents, reload),
              if (status == 'approved' || status == 'suspended') ...[
                RiderEarnings(widget.reference, name, _open),
                _RiderDeliveries(widget.reference, _open),
              ],
              part('What happened', 'Nothing recorded yet.', [
                for (final e in (r['history'] as List).cast<Json>().reversed)
                  NoteRow(
                      _riderEvents[e['event']] ?? words(e['event'] as String), [
                    [
                      e['administrator'] ?? words(e['actor'] as String),
                      whenText(e['occurred_at']),
                      if (e['details'] case {'type': final String type})
                        _papers[type] ?? words(type),
                    ].join(', '),
                    e['reason'] as String?,
                  ]),
              ]),
            ]),
          ],
        );
      },
    );
  }

  Widget _documents(Session session, String path, Json rider,
      List<Json> documents, Future<void> Function() reload) {
    final reviewing = rider['status'] == 'pending';
    final renewing =
        rider['status'] == 'approved' || rider['status'] == 'suspended';
    return part('Documents', 'No documents.', [
      for (final d in documents)
        if (_papers[d['type']] ?? words(d['type'] as String) case final title)
          NoteRow(title, [
            [
              'Sent ${whenText(d['uploaded_at'])}',
              if (d['expires_on'] case final String day)
                '${d['is_expired'] == true ? 'ran out' : 'valid until'} ${dayText(DateTime.parse(day))}',
            ].join(' · '),
            if (d['rejection_reason'] case final String why) 'Rejected: $why',
            if (d['is_used_by_another_rider'] == true)
              'Another rider sent this very same file. Look closely before you accept it.',
          ], trailing: [
            StatusLabel(
                d['is_expired'] == true && d['status'] == 'accepted'
                    ? 'Ran out'
                    : _paperStatuses[d['status']] ??
                        words(d['status'] as String),
                good: d['status'] == 'accepted' && d['is_expired'] != true),
            OutlineAction(
              label: 'Open',
              onTap: () => viewDocument(
                  context,
                  '$path/documents/${d['reference']}/download',
                  '${d['type']}.${_extension(d['mime_type'])}'),
            ),
            if (d['status'] == 'pending' && (reviewing || renewing))
              OutlineAction(
                label: 'Accept',
                onTap: () async {
                  await act(
                      context,
                      () => session.call('POST',
                          '$path/documents/${d['reference']}/accept'),
                      done: '$title accepted');
                  await reload();
                },
              ),
            if ((d['status'] == 'pending' && (reviewing || renewing)) ||
                (d['status'] == 'accepted' && reviewing))
              OutlineAction(
                label: 'Reject',
                onTap: () async {
                  if (await askWhy(context,
                      title: 'Reject this document?',
                      text: reviewing
                          ? 'They see your reason once you send the application back.'
                          : 'They see your reason and can send another.',
                      action: 'Reject document',
                      done: '$title rejected',
                      request: (why) => session.call(
                          'POST',
                          '$path/documents/${d['reference']}/reject',
                          {'reason': why}))) {
                    await reload();
                  }
                },
              ),
          ]),
    ]);
  }
}

String _extension(Object? mime) => switch (mime) {
      'application/pdf' => 'pdf',
      'image/png' => 'png',
      'image/webp' => 'webp',
      _ => 'jpg',
    };

/// The rider's latest deliveries.
class _RiderDeliveries extends StatelessWidget {
  const _RiderDeliveries(this.rider, this.onOpen);
  final String rider;
  final void Function(Widget Function(VoidCallback back)) onOpen;

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PartHeading('Latest deliveries'),
        ApiView(
          load: () =>
              session.call('GET', 'admin/deliveries?rider=$rider&per_page=10'),
          builder: (context, reply, _) => RowsPanel(
            empty: 'No deliveries yet.',
            rows: [
              for (final d in (reply['data'] as List).cast<Json>())
                DeliveryRow(d,
                    onTap: () => onOpen((back) =>
                        DeliveryDetail(d['reference'] as String, back))),
            ],
          ),
        ),
      ],
    );
  }
}

/// Who is working now, and how the last seven days went.
class RiderActivity extends StatelessWidget {
  const RiderActivity({super.key});

  @override
  Widget build(BuildContext context) => QueryList(
        tabs: const {
          'Online': 'admin/rider-activity?online=1',
          'All': 'admin/rider-activity',
        },
        intro:
            'The numbers are of the last seven days. Where a rider is shows only on a delivery, and looking is recorded.',
        empty: 'No riders are online.',
        row: (r, open, _) {
          final week = r['last_seven_days'] as Map;
          String count(String key, String one, String many) =>
              '${week[key]} ${week[key] == 1 ? one : many}';
          return LiveRow(
            title: r['display_name'] as String,
            subtitle: [
              [
                if (r['online_since'] != null)
                  'online since ${whenText(r['online_since'])}',
                if (r['last_position_at'] != null)
                  'last heard ${whenText(r['last_position_at'])}',
              ].join(' · '),
              [
                count('delivered', 'delivered', 'delivered'),
                count('failed', 'failed', 'failed'),
                count('released', 'given back', 'given back'),
                count('declined_or_expired', 'not taken', 'not taken'),
                count('interrupted', 'stopped', 'stopped'),
              ].join(' · '),
            ].where((line) => line.isNotEmpty).join('\n'),
            trailing: [
              StatusLabel(
                  r['current_delivery'] != null
                      ? 'On a delivery'
                      : words(r['availability'] as String),
                  good: r['availability'] != 'offline'),
            ],
            onTap: open,
          );
        },
        detail: (r, back) => RiderDetail(r['reference'] as String, back),
      );
}
