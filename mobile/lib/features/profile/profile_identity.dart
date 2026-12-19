import 'package:supabase_flutter/supabase_flutter.dart';

/// Everything the Profile screen shows about *who* the user is, derived from
/// the authenticated Supabase user. Nothing here is placeholder data.
class ProfileIdentity {
  const ProfileIdentity({
    required this.firstName,
    required this.lastName,
    required this.phone,
    required this.displayName,
    required this.initials,
    required this.email,
    required this.providers,
    this.avatarUrl,
  });

  final String firstName;
  final String lastName;
  final String phone;
  final String displayName;

  /// Empty when no name or email is available (the UI then shows an icon).
  final String initials;
  final String email;
  final String? avatarUrl;

  /// Sign-in providers on the account, e.g. {'google'} or {'email'}.
  final Set<String> providers;

  bool get usesGoogle => providers.contains('google');
  bool get usesPassword => providers.contains('email');

  /// "Google", "Email & password", "Google + Email & password", ...
  String get providerLabel {
    final names = <String>[
      if (usesGoogle) 'Google',
      if (usesPassword) 'Email & password',
      for (final p in providers)
        if (p != 'google' && p != 'email') _capitalise(p),
    ];
    return names.isEmpty ? 'Email & password' : names.join(' + ');
  }

  /// Short label for the header chip.
  String get providerChipLabel {
    if (usesGoogle && usesPassword) return 'Google & email account';
    if (usesGoogle) return 'Google account';
    if (usesPassword) return 'Email account';
    return '$providerLabel account';
  }

  static String _capitalise(String value) =>
      value.isEmpty ? value : value[0].toUpperCase() + value.substring(1);

  factory ProfileIdentity.fromUser(
    User? user, {
    String? fallbackName,
    String fallbackEmail = '',
  }) {
    final meta = user?.userMetadata ?? const <String, dynamic>{};
    String read(String key) => (meta[key] ?? '').toString().trim();

    var first = read('first_name');
    var last = read('last_name');

    // Google (and older Triply) accounts only have a single full name.
    if (first.isEmpty && last.isEmpty) {
      final full = read('full_name').isNotEmpty
          ? read('full_name')
          : read('name');
      final source = full.isNotEmpty ? full : (fallbackName ?? '').trim();
      final parts = source
          .split(RegExp(r'\s+'))
          .where((part) => part.isNotEmpty)
          .toList();
      if (parts.isNotEmpty) {
        first = parts.first;
        last = parts.skip(1).join(' ');
      }
    }

    final email = (user?.email ?? fallbackEmail).trim();

    var display = [first, last].where((p) => p.isNotEmpty).join(' ');
    if (display.isEmpty) {
      display = email.contains('@') ? email.split('@').first : email;
    }

    String letter(String value) => value.isEmpty
        ? ''
        : String.fromCharCode(value.runes.first).toUpperCase();

    final initials = (first.isNotEmpty && last.isNotEmpty)
        ? '${letter(first)}${letter(last)}'
        : letter(first.isNotEmpty ? first : display);

    final app = user?.appMetadata ?? const <String, dynamic>{};
    final provider = (app['provider'] ?? 'email').toString();
    final list = app['providers'];
    final providers = <String>{
      if (list is List) ...list.map((e) => e.toString()),
      provider,
    };

    final avatarRaw = read('avatar_url').isNotEmpty
        ? read('avatar_url')
        : read('picture');
    final avatarUri = Uri.tryParse(avatarRaw);
    final hasAvatar =
        avatarUri != null &&
        (avatarUri.scheme == 'https' || avatarUri.scheme == 'http') &&
        avatarUri.host.isNotEmpty;

    return ProfileIdentity(
      firstName: first,
      lastName: last,
      phone: read('phone'),
      displayName: display.isEmpty ? 'Traveller' : display,
      initials: initials,
      email: email,
      providers: providers,
      avatarUrl: hasAvatar ? avatarRaw : null,
    );
  }
}
