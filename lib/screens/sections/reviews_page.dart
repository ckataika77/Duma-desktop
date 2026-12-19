import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../theme/swivt_theme.dart';
import '../../widgets/common.dart';
import '../../widgets/forms.dart';

const _reviews = [
  (
    'Tadala B.',
    'The harvest bowl was so fresh. Loved the dressing, and it arrived beautifully packed.'
  ),
  (
    'Mwayi G.',
    'Great chicken, generous portions. Would love a little more sauce next time.'
  ),
  ('Linda Z.', 'Our new office lunch favourite. Always reliable!'),
];

class ReviewsPage extends StatefulWidget {
  const ReviewsPage({super.key});

  @override
  State<ReviewsPage> createState() => _ReviewsPageState();
}

class _ReviewsPageState extends State<ReviewsPage> {
  final _replies = <int, String>{};

  Future<void> _reply(int i) async {
    final text = await showSwivtDialog<String>(
      context,
      title: 'Respond to a review',
      builder: (_) => const _ReplyForm(),
    );
    if (text != null) setState(() => _replies[i] = text);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Panel(
          padding: const EdgeInsets.all(32),
          child: Row(
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 130),
                child: Column(
                  children: [
                    const Icon(Icons.star_rounded,
                        size: 36, color: SwivtColors.ink),
                    Text('4.9',
                        style: sans(58,
                            weight: FontWeight.w500,
                            height: 1.15,
                            color: const Color(0xFF272522))),
                    Text('340+ customer reviews',
                        style: sans(12, color: SwivtColors.text3)),
                  ],
                ),
              ),
              const SizedBox(width: 36),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Good food gets people talking',
                        style: sans(26, weight: FontWeight.w500)),
                    const SizedBox(height: 12),
                    Text(
                        'Read feedback, celebrate your team and keep getting better',
                        style: sans(12,
                            color: SwivtColors.text3, height: 1.8)),
                  ],
                ),
              ),
            ],
          ),
        ),
        for (var i = 0; i < _reviews.length; i++) ...[
          const SizedBox(height: 25),
          _ReviewItem(
            name: _reviews[i].$1,
            body: _reviews[i].$2,
            daysAgo: i + 1,
            reply: _replies[i],
            onReply: () => _reply(i),
          ),
        ],
      ],
    );
  }
}

class _ReviewItem extends StatelessWidget {
  const _ReviewItem({
    required this.name,
    required this.body,
    required this.daysAgo,
    required this.reply,
    required this.onReply,
  });

  final String name;
  final String body;
  final int daysAgo;
  final String? reply;
  final VoidCallback onReply;

  @override
  Widget build(BuildContext context) {
    return Panel(
      padding: const EdgeInsets.all(28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _PersonAvatar(name[0]),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(name, style: sans(13, weight: FontWeight.w500)),
                    const SizedBox(height: 4),
                    Text('Verified order · $daysAgo days ago',
                        style: sans(12, color: SwivtColors.text3)),
                  ],
                ),
              ),
              Text('★★★★★',
                  style: sans(14,
                      color: SwivtColors.ink)),
            ],
          ),
          const SizedBox(height: 20),
          Text(body,
              style: sans(13, color: SwivtColors.text2, height: 1.9)),
          const SizedBox(height: 20),
          if (reply != null)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(20),
              decoration: const BoxDecoration(
                color: Color(0xFFF8F6F1),
                border: Border(
                    left: BorderSide(color: SwivtColors.lineStrong, width: 2)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Your response',
                      style: sans(12, weight: FontWeight.w500)),
                  const SizedBox(height: 10),
                  Text(reply!,
                      style: sans(12,
                          color: SwivtColors.text3, height: 1.8)),
                ],
              ),
            )
          else
            Tap(
              onTap: onReply,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('Reply to review',
                      style: sans(12,
                          weight: FontWeight.w500,
                          color: SwivtColors.ink)),
                  const SizedBox(width: 7),
                  const Icon(LucideIcons.arrowRight,
                      size: 14, color: SwivtColors.ink),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _ReplyForm extends StatefulWidget {
  const _ReplyForm();

  @override
  State<_ReplyForm> createState() => _ReplyFormState();
}

class _ReplyFormState extends State<_ReplyForm> {
  final _key = GlobalKey<FormState>();
  final _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ProductForm(
      formKey: _key,
      children: [
        const FormIntro(
            'Write a thoughtful, professional response. Responses stay within this demo'),
        SwivtInput(
          label: 'Your reply',
          controller: _text,
          maxLines: 6,
          validator: (v) => (v ?? '').trim().length < 5
              ? 'Please write at least 5 characters'
              : null,
        ),
        FormSubmit(
          label: 'Save demo response',
          onPressed: () {
            if (_key.currentState!.validate()) {
              Navigator.of(context).pop(_text.text.trim());
            }
          },
        ),
      ],
    );
  }
}

/// Circular initials avatar (`.person-avatar`).
class _PersonAvatar extends StatelessWidget {
  const _PersonAvatar(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Container(
        width: 36,
        height: 36,
        alignment: Alignment.center,
        decoration: const BoxDecoration(
            color: SwivtColors.raised, shape: BoxShape.circle),
        child: Text(text,
            style: sans(12,
                weight: FontWeight.w500, color: SwivtColors.text2)),
      );
}
