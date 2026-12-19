# DumaBuy for Windows

Everything on DumaBuy that isn't ordering food: Restaurant Hub for restaurants,
Operations for administrators, Work for companies and schools, and Catering.
People see only the workspaces their account has. Customers order on the web and
Android apps. Flutter, talking to the DumaBuy API.

## Running it

You need Flutter 3.41 or newer, and Visual Studio with "Desktop development
with C++".

```sh
flutter pub get
flutter run -d windows                                         # local API, http://localhost:8000
flutter run -d windows --dart-define=API_URL=https://example.com # another API
flutter analyze
flutter test
```

A build for real users must name the hosted API with `API_URL`.

## Layout

- `lib/data`: calling the API, and who is signed in
- `lib/screens`: sign-in, the hub with its sidebar, what each workspace offers
  (`workspaces.dart`), and the sections
- `lib/widgets`, `lib/theme`: shared pieces and colours

## Rules

- The API decides what a member may do. Roles only decide what is offered.
- Nothing is made up: a section the API has no data for says so.
- Menu changes send the record's `version`. If someone else changed it first,
  nothing is overwritten and the form offers the latest version.
- Only reads are ever tried again by themselves.
- Money is whole tambala in the API and kwacha on screen.
