# Triply

Triply is a travel companion app for keeping trip details and travel documents organised in one place. The project is being built with Flutter and Supabase.

## Current features

- Account authentication and password recovery
- Home screen for viewing saved journeys
- My Trips view with upcoming, ongoing and completed trip groupings
- Ticket scanning and QR-data parsing
- Review and edit extracted ticket details before saving
- Trip cards and a calendar view
- Profile and groups sections

Ticket scanning is designed to turn supported ticket data into a draft that can be checked and corrected before it is saved.

## Tech stack

- **App:** Flutter and Dart
- **Backend services:** Supabase
- **Authentication and data access:** Supabase Flutter client
- **Ticket scanning:** `mobile_scanner`

## Repository structure

```text
Triply/
└── mobile/
    ├── lib/
    │   ├── core/
    │   └── features/
    ├── assets/
    └── pubspec.yaml
```

The Flutter application is maintained in the `mobile/` directory.

## Run locally

### Requirements

- Flutter SDK compatible with the Dart SDK constraint in `mobile/pubspec.yaml`
- A configured Supabase project

### Start the app

```bash
cd mobile
flutter pub get
flutter run \
  --dart-define=TRIPLY_SUPABASE_URL=https://YOUR_PROJECT_REF.supabase.co \
  --dart-define=TRIPLY_SUPABASE_PUBLISHABLE_KEY=YOUR_PUBLISHABLE_KEY
```

Get both values from your Supabase project's API settings. The publishable key is intended for client-side use. Never pass a Supabase service-role key to Flutter or include it in a mobile build.

The app requires the corresponding Supabase project and database configuration to be available for authentication and trip data.

## Development checks

Run the Flutter tests from the mobile directory:

```bash
cd mobile
flutter test
```

---

Triply is an ongoing project exploring mobile app development, authentication, data modelling and practical travel workflows.
