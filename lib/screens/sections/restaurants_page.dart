import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../data/session.dart';
import '../../theme/swivt_theme.dart';
import '../../widgets/common.dart';
import '../../widgets/forms.dart';
import '../../widgets/live.dart';
import '../../widgets/skeleton.dart';
import 'application.dart';

/// The user's restaurants, joining one, and applying to add another. DumaBuy
/// reviews an application before the restaurant can take orders.
class RestaurantsPage extends StatelessWidget {
  const RestaurantsPage({super.key});

  Future<void> _leave(BuildContext context, MyRestaurant r) async {
    if (!await confirm(context,
        title: 'Leave ${r.name}?',
        text: 'You lose access until someone invites you again.',
        action: 'Leave restaurant')) {
      return;
    }
    if (!context.mounted) return;
    final session = SessionScope.read(context);
    if (await act(
        context, () => session.call('POST', 'restaurants/${r.id}/leave'),
        done: 'You left ${r.name}')) {
      await session.refresh();
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    final mine = session.restaurants;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OpsToolbar(title: 'Your restaurants', actions: [
          OutlineAction(
            label: 'Join with a code',
            onTap: () async {
              if (await showSwivtDialog<bool>(context,
                      title: 'Join a team',
                      builder: (_) => const _JoinForm()) ==
                  true) {
                await session.refresh();
              }
            },
          ),
        ]),
        const SizedBox(height: 25),
        if (session.restaurantsError != null) ...[
          Row(
            children: [
              Expanded(child: InlineError(session.restaurantsError!)),
              const SizedBox(width: 12),
              OutlineAction(label: 'Try again', onTap: session.refresh),
            ],
          ),
          const SizedBox(height: 16),
        ],
        if (mine == null && session.restaurantsError == null)
          const Skeleton([
            SkeletonRows(
                count: 2, leading: Icon(LucideIcons.store, size: 18)),
          ])
        else if (mine != null)
          RowsPanel(
            empty:
                'You have no restaurants yet. Add one below, or join one with a code.',
            rows: [
              for (final r in mine)
                LiveRow(
                  leading: const Icon(LucideIcons.store,
                      size: 18, color: SwivtColors.text3),
                  title: r.name,
                  subtitle: words(r.role),
                  trailing: [
                    if (r.id == session.restaurant?.id)
                      Text('Working on this one',
                          style: sans(12, color: SwivtColors.text3))
                    else
                      OutlineAction(
                          label: 'Work on this one',
                          onTap: () => session.choose(r.id)),
                    StatusLabel(words(r.status), good: r.status == 'active'),
                    IconAction(LucideIcons.logOut, 'Leave ${r.name}',
                        () => _leave(context, r)),
                  ],
                ),
            ],
          ),
        const SizedBox(height: 32),
        const Applications(),
      ],
    );
  }
}

class _JoinForm extends StatefulWidget {
  const _JoinForm();

  @override
  State<_JoinForm> createState() => _JoinFormState();
}

class _JoinFormState extends State<_JoinForm> with ApiForm {
  final _code = TextEditingController();

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ProductForm(
        formKey: formKey,
        children: [
          const FormIntro(
              'Enter the code from your invitation. It must have been sent to this account’s verified email or phone.'),
          SwivtInput(
              label: 'Invitation code', controller: _code, autofocus: true),
          if (error != null) InlineError(error!),
          FormSubmit(
            label: 'Join',
            busy: busy,
            onPressed: () => send(() => SessionScope.read(context).call('POST',
                'me/invitations/accept', {'token': _code.text.trim()})),
          ),
        ],
      );
}
