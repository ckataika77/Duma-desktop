import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../data/api.dart';
import '../../data/session.dart';
import '../../theme/swivt_theme.dart';
import '../../widgets/ask.dart';
import '../../widgets/common.dart';
import '../../widgets/lists.dart';
import '../../widgets/live.dart';

/// Where a restaurant's report of a review got to.
const _reports = {
  'open': 'Reported, waiting for DumaBuy',
  'dismissed': 'DumaBuy kept it after your report',
  'upheld': 'Hidden after your report',
};

/// A review with its scores, words and answer, and what can be done about it.
class _ReviewRow extends StatelessWidget {
  const _ReviewRow(this.review, this.actions, {this.admin = false});
  final Json review;
  final List<Widget> actions;
  final bool admin;

  @override
  Widget build(BuildContext context) {
    final rating = review['restaurant_rating'] as int;
    final delivery = review['delivery_rating'];
    final order = review['order'] as Map;
    final reply = review['reply'] as Map?;
    final report = review['report'] as Map?;
    final hidden = review['status'] == 'hidden';
    final quiet = sans(16, color: SwivtColors.text3, height: 1.5);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(LucideIcons.star,
                  size: 20, color: SwivtColors.accentInk),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                    '$rating out of 5 · ${review['author'] ?? 'A customer'}',
                    style: sans(17, weight: FontWeight.w500)),
              ),
              if (hidden) ...[
                const SizedBox(width: 12),
                const StatusLabel('Hidden',
                    good: false, icon: LucideIcons.eyeOff),
              ],
            ],
          ),
          const SizedBox(height: 4),
          Text(
              [
                if (admin) (review['restaurant'] as Map)['name'],
                (review['branch'] as Map)['name'],
                'Order ${order['display_code'] ?? order['reference']}',
                whenText(review['created_at']),
              ].join(' · '),
              style: quiet),
          Text(
              [
                'Food ${review['food_rating']} out of 5',
                if (delivery != null) 'Delivery $delivery out of 5',
              ].join(' · '),
              style: quiet),
          if (review['comment'] case final String comment) ...[
            const SizedBox(height: 10),
            SelectableText(comment, style: sans(17, height: 1.5)),
          ],
          if (reply != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: SwivtColors.raised,
                borderRadius: BorderRadius.circular(SwivtRadius.control),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(admin ? 'The restaurant’s reply' : 'Your reply',
                      style: sans(16, weight: FontWeight.w500)),
                  const SizedBox(height: 4),
                  SelectableText(reply['body'] as String,
                      style: sans(16, height: 1.5)),
                ],
              ),
            ),
          ],
          if (report != null) ...[
            const SizedBox(height: 10),
            Text(
                '${admin ? 'Reported by the restaurant' : _reports[report['status']] ?? 'Reported'}: ${report['reason']}',
                style: quiet),
          ],
          if (hidden && review['hidden_reason'] != null) ...[
            const SizedBox(height: 10),
            Text('Why it is hidden: ${review['hidden_reason']}', style: quiet),
          ],
          if (actions.isNotEmpty) ...[
            const SizedBox(height: 14),
            Buttons(actions),
          ],
        ],
      ),
    );
  }
}

/// What customers said about the restaurant. Members answer, and report what
/// breaks the rules; only DumaBuy can hide a review.
class RestaurantReviews extends StatelessWidget {
  const RestaurantReviews({super.key, required this.restaurant});
  final MyRestaurant restaurant;

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    final path = 'restaurants/${restaurant.id}/reviews';
    return QueryList(
      tabs: {
        'To answer': '$path?show=unanswered',
        'All': path,
        'Reported': '$path?show=reported',
        'Hidden': '$path?show=hidden',
      },
      intro:
          'Customers can review an order once they have it. Everyone can read the review and your reply.',
      empty: 'No reviews here.',
      row: (r, open, reload) {
        final one = '$path/${r['id']}';
        final reply = (r['reply'] as Map?)?['body'] as String?;
        return _ReviewRow(r, [
          OutlineAction(
            label: reply == null ? 'Reply' : 'Change reply',
            icon: LucideIcons.messageSquare,
            onTap: () async {
              await askFor(context,
                  title: reply == null ? 'Reply' : 'Change your reply',
                  text: 'Everyone who reads the review can see this.',
                  action: 'Post reply',
                  done: 'Reply posted',
                  fields: [
                    Ask('reply', 'Your reply', max: 1000, initial: reply),
                  ],
                  request: (a) => session.call(
                      'PUT', '$one/reply', {...a, 'version': r['version']}));
              await reload();
            },
          ),
          if (reply != null)
            OutlineAction(
              label: 'Remove reply',
              onTap: () async {
                if (!await confirm(context,
                        title: 'Remove your reply?',
                        text: 'Customers will no longer see it.',
                        action: 'Remove reply',
                        keep: 'Keep it') ||
                    !context.mounted) {
                  return;
                }
                await act(
                    context,
                    () => session.call('PUT', '$one/reply',
                        {'reply': null, 'version': r['version']}),
                    done: 'Reply removed');
                await reload();
              },
            ),
          if (r['report'] == null && r['status'] == 'visible')
            OutlineAction(
              label: 'Report',
              icon: LucideIcons.flag,
              onTap: () async {
                await askWhy(context,
                    title: 'Report this review',
                    text:
                        'DumaBuy looks at it and decides. Report a review that is abusive, false or about someone else, not one that is only unhappy. You can report it once.',
                    action: 'Report',
                    done: 'Reported to DumaBuy',
                    max: 500,
                    request: (why) =>
                        session.call('POST', '$one/report', {'reason': why}));
                await reload();
              },
            ),
        ]);
      },
    );
  }
}

/// Reviews restaurants reported, and every other, for DumaBuy to keep or hide.
class OperationsReviews extends StatelessWidget {
  const OperationsReviews({super.key});

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    return QueryList(
      tabs: const {
        'Reported': 'admin/reviews?show=reported',
        'All': 'admin/reviews',
        'Hidden': 'admin/reviews?show=hidden',
      },
      intro:
          'Hide a review only when it breaks the rules. A hidden review no longer counts in the restaurant’s rating.',
      empty: 'No reviews here.',
      row: (r, open, reload) {
        final one = 'admin/reviews/${r['id']}';
        Future<void> run(String what, String done) async {
          await act(context, () => session.call('POST', '$one/$what'),
              done: done);
          await reload();
        }

        return _ReviewRow(admin: true, r, [
          if (r['status'] == 'hidden')
            OutlineAction(
                label: 'Show again',
                icon: LucideIcons.eye,
                onTap: () => run('restore', 'The review shows again'))
          else
            OutlineAction(
              label: 'Hide',
              icon: LucideIcons.eyeOff,
              onTap: () async {
                await askWhy(context,
                    title: 'Hide this review',
                    text:
                        'Nobody but the customer and the restaurant will see it. The restaurant can read your reason.',
                    action: 'Hide review',
                    done: 'Review hidden',
                    max: 500,
                    request: (why) =>
                        session.call('POST', '$one/hide', {'reason': why}));
                await reload();
              },
            ),
          if ((r['report'] as Map?)?['status'] == 'open')
            OutlineAction(
                label: 'Keep it',
                icon: LucideIcons.check,
                onTap: () => run('dismiss-report', 'The review stays')),
        ]);
      },
    );
  }
}
