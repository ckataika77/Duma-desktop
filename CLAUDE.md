# DumaBuy for Windows

@README.md

The README has the commands, layout and main rules. The name is DumaBuy in
anything people see; `duma` and `swivt` stay in code. Customers order on the web
(`../Duma-web`) and Android (`../Duma-android`), never here.

## API

- The Laravel API is a separate repo (`../Duma_api`). Read it to learn routes
  and response shapes, never edit it from here. If it lacks something a screen
  needs, report the gap.
- Requests go through `Session` (`lib/data/session.dart`), which adds the token,
  and `Api` (`lib/data/api.dart`). Never hardcode the address in a screen. The
  hosted API is production: no test accounts or test data there.
- Amounts are whole tambala (`*_minor`, 100 = MWK 1). Show them with `moneyText`
  and take them with `MoneyInput`. Times arrive in UTC.
- A 409 `stale_resource` means someone else changed the record. `editRecord` and
  `ApiForm` already offer the latest version, so use them for new forms.
- An entry in `errors` isn't always text. `ApiException` falls back to `message`.
- Changes are never retried by themselves.
- Decisions about money and riders' rights need the administrator's password and a code from their
  authenticator app, which then count for ten minutes. `strongly` (`ask.dart`)
  asks for them.
- The local payment provider is a pretend one that never answers by itself, so a
  payment started there stays unpaid until it is settled by hand.
- Never run the API's own tests (`php artisan test`, `composer test`) against a
  local database in use: they empty it.

## Structure

- `lib/screens/workspaces.dart`: the sidebar. A section with `soon` has no API
  yet and is listed under Coming soon instead of having its own entry; remove
  `soon` when its endpoint exists.
- `Can` (`session.dart`) decides what a role is offered. The API doesn't send
  `abilities` yet, so they follow from the role; keep them in step with
  `RestaurantRole` in the API.
- `lib/widgets/live.dart` (`ApiView`, `ApiForm`, `editRecord`, `act`, `confirm`,
  `LiveRow`), `ask.dart` (`askFor`, `strongly`), `lists.dart` (`QueryList`, `Facts`),
  `forms.dart` and `common.dart`: shared pieces. Look there first.
- Colours come from `SwivtColors` and corners from `SwivtRadius`
  (`lib/theme/swivt_theme.dart`), matching the web app. Orange is for
  markers and soft fills; buttons are ink.
- The sidebar and window edge are one white frame, and the page is a rounded pane
  inside it. Things that belong together are joined (`Figures`, `RowsPanel`): 3px
  gaps, 28 outside and 4 inside. Cards have no outline; in a dialog they take the
  page's colour (`OnWhite`).
- The sidebar shrinks to icons (`Session.smallSidebar`), with names in tooltips.
- Older managers use this: text is 15 or larger with at least 7:1 contrast,
  buttons are about 48 high with words on them, and a colour never says
  something alone.

## Waiting for the API

- Payouts (riders' too), reports and catering have no endpoints.
- There is no single coupon to read, so a coupon someone else changed is opened
  again from the list. A coupon without `menu_item_ids` is for all food, so the
  form never sends an empty list when dishes are to be chosen.
- Nothing is pushed, so order screens ask again on a timer.
- A restaurant's order list can't be filtered by delivery or pickup, or sorted
  newest first, and there is no list of orders across all restaurants.
- There is no list of institutions for administrators, no list of business types
  for applicants, no hold state on an administrator's branches, and no ids in
  the public cuisine list.
- Google sign-in exists in the API but isn't built here.

Check `../Duma_api/routes/api.php` before relying on this list.

## Testing

`test/fakes.dart` stands in for the API, so passing tests don't prove a screen
works against the real one. Say which of the two was checked.
