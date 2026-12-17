import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core/common/triply_feedback.dart';
import 'features/scanner/ticket_scanner_screen.dart';
import 'core/common/triply_bottom_nav.dart';
import 'features/auth/auth_screen.dart';
import 'features/auth/reset_password_screen.dart';
import 'core/theme/triply_theme.dart';
import 'features/trips/trip_card.dart';

const supabaseUrl = 'https://qntzntrumqprtyljfair.supabase.co';
const supabasePublishableKey = 'sb_publishable_7n3MqBzs0xRGHGSXDjR5eQ_hnsTZMwz';
const authRedirectUrl = 'com.triply.app://auth-callback';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Supabase.initialize(
    url: supabaseUrl,
    publishableKey: supabasePublishableKey,
    authOptions: const FlutterAuthClientOptions(
      authFlowType: AuthFlowType.pkce,
    ),
  );

  runApp(const TriplyApp());
}

final supabase = Supabase.instance.client;

class TriplyApp extends StatelessWidget {
  const TriplyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Triply',
      debugShowCheckedModeBanner: false,
      theme: buildTriplyTheme(),
      builder: (context, child) => TriplySystemUi(
        child: TriplyFeedbackHost(child: child ?? const SizedBox.shrink()),
      ),
      home: const AuthGate(),
    );
  }
}

class AuthGate extends StatefulWidget {
  const AuthGate({super.key});

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  late final StreamSubscription<AuthState> _subscription;
  bool _recoveringPassword = false;

  @override
  void initState() {
    super.initState();

    _subscription = supabase.auth.onAuthStateChange.listen(
      (state) {
        if (!mounted) return;

        if (state.event == AuthChangeEvent.passwordRecovery) {
          setState(() => _recoveringPassword = true);
        } else if (state.event == AuthChangeEvent.signedOut) {
          setState(() => _recoveringPassword = false);
        } else {
          setState(() {});
        }
      },
      onError: (Object error, StackTrace stackTrace) {
        debugPrint('Authentication stream error: $error');
      },
    );
  }

  @override
  void dispose() {
    _subscription.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_recoveringPassword) {
      return ResetPasswordScreen(
        onComplete: () {
          setState(() => _recoveringPassword = false);
        },
      );
    }

    if (supabase.auth.currentSession != null) {
      return const AccountScreen();
    }

    return const AuthScreen();
  }
}

class AccountScreen extends StatefulWidget {
  const AccountScreen({super.key});

  @override
  State<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends State<AccountScreen> {
  int _selectedIndex = 0;
  String _tripFilter = 'Total Trips';

  static const Color _canvas = Color(0xFFEEF6FB);
  static const Color _navy = Color(0xFF18364D);
  static const Color _muted = Color(0xFF8297A5);
  static const Color _blue = Color(0xFFB8DCEF);

  Future<void> _signOut() async {
    try {
      await supabase.auth.signOut();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Sign out failed. Please try again.')),
      );
    }
  }

  void _showScanMessage() {
    Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => const TicketScannerScreen()));
  }

  @override
  Widget build(BuildContext context) {
    final user = supabase.auth.currentUser;
    final metadata = user?.userMetadata ?? <String, dynamic>{};
    final firstName = (metadata['first_name'] as String?)?.trim() ?? '';
    final storedLastName = (metadata['last_name'] as String?)?.trim() ?? '';
    final fullName = (metadata['full_name'] as String?)?.trim() ?? '';
    final legacyNameParts = fullName
        .split(RegExp(r'\s+'))
        .where((part) => part.isNotEmpty)
        .toList();
    final greetingName = [
      firstName,
      storedLastName.isNotEmpty
          ? storedLastName
          : (firstName.isEmpty && legacyNameParts.isNotEmpty
                ? legacyNameParts.last
                : ''),
    ].where((part) => part.isNotEmpty).join(' ');
    final profileName = [
      firstName,
      storedLastName,
    ].where((part) => part.isNotEmpty).join(' ');

    return Scaffold(
      backgroundColor: _canvas,
      appBar: AppBar(
        backgroundColor: _canvas,
        foregroundColor: _navy,
        elevation: 0,
        title: Text(
          _selectedIndex == 0
              ? 'Triply'
              : _selectedIndex == 1
              ? 'My Trips'
              : 'Profile',
          style: const TextStyle(
            fontSize: 23,
            fontWeight: FontWeight.bold,
            color: _navy,
          ),
        ),
      ),
      body: _selectedIndex == 0
          ? _buildHome(greetingName)
          : _selectedIndex == 1
          ? _buildMyTrips()
          : _buildProfile(
              profileName.isNotEmpty
                  ? profileName
                  : (fullName.isNotEmpty ? fullName : null),
              user?.email ?? '',
            ),
      bottomNavigationBar: TriplyBottomNav(
        selectedIndex: _selectedIndex,
        onSelected: (index) => setState(() => _selectedIndex = index),
        onScan: _showScanMessage,
      ),
    );
  }

  Widget _buildMyTrips() {
    final now = DateTime.now();

    final trips = <Map<String, dynamic>>[
      {
        'from': 'Vellore',
        'to': 'Chennai',
        'days': -1,
        'hour': 8,
        'minute': 30,
        'transport': 'Train',
        'icon': Icons.train_outlined,
        'status': 'ongoing',
      },
      {
        'from': 'Chennai',
        'to': 'Bengaluru',
        'days': 3,
        'hour': 6,
        'minute': 15,
        'transport': 'Train',
        'icon': Icons.train_outlined,
        'status': 'upcoming',
      },
      {
        'from': 'Vellore',
        'to': 'Chennai',
        'days': 7,
        'hour': 9,
        'minute': 30,
        'transport': 'Bus',
        'icon': Icons.directions_bus_outlined,
        'status': 'upcoming',
      },
      {
        'from': 'Chennai',
        'to': 'Hyderabad',
        'days': 12,
        'hour': 14,
        'minute': 20,
        'transport': 'Flight',
        'icon': Icons.flight_outlined,
        'status': 'upcoming',
      },
      {
        'from': 'Bengaluru',
        'to': 'Mumbai',
        'days': 20,
        'hour': 8,
        'minute': 45,
        'transport': 'Flight',
        'icon': Icons.flight_outlined,
        'status': 'upcoming',
      },
      {
        'from': 'Chennai',
        'to': 'Coimbatore',
        'days': 34,
        'hour': 22,
        'minute': 10,
        'transport': 'Train',
        'icon': Icons.train_outlined,
        'status': 'upcoming',
      },
      {
        'from': 'Vellore',
        'to': 'Bengaluru',
        'days': 51,
        'hour': 7,
        'minute': 0,
        'transport': 'Bus',
        'icon': Icons.directions_bus_outlined,
        'status': 'upcoming',
      },
      {
        'from': 'Chennai',
        'to': 'Delhi',
        'days': 75,
        'hour': 10,
        'minute': 15,
        'transport': 'Flight',
        'icon': Icons.flight_outlined,
        'status': 'upcoming',
      },
      {
        'from': 'Chennai',
        'to': 'Pondicherry',
        'days': -8,
        'hour': 11,
        'minute': 0,
        'transport': 'Bus',
        'icon': Icons.directions_bus_outlined,
        'status': 'completed',
      },
      {
        'from': 'Bengaluru',
        'to': 'Chennai',
        'days': -25,
        'hour': 18,
        'minute': 30,
        'transport': 'Train',
        'icon': Icons.train_outlined,
        'status': 'completed',
      },
    ];

    for (final trip in trips) {
      trip['departure'] = DateTime(
        now.year,
        now.month,
        now.day + (trip['days'] as int),
        trip['hour'] as int,
        trip['minute'] as int,
      );
    }

    final ongoingTrips = trips
        .where((trip) => trip['status'] == 'ongoing')
        .toList();

    final upcomingTrips =
        trips.where((trip) => trip['status'] == 'upcoming').toList()..sort(
          (a, b) => (a['departure'] as DateTime).compareTo(
            b['departure'] as DateTime,
          ),
        );

    final completedTrips =
        trips.where((trip) => trip['status'] == 'completed').toList()..sort(
          (a, b) => (b['departure'] as DateTime).compareTo(
            a['departure'] as DateTime,
          ),
        );

    final allTrips = [...completedTrips, ...upcomingTrips]
      ..sort(
        (a, b) =>
            (a['departure'] as DateTime).compareTo(b['departure'] as DateTime),
      );

    final filteredTrips = switch (_tripFilter) {
      'Upcoming' => upcomingTrips,
      'Completed' => completedTrips,
      _ => allTrips,
    };

    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        const Text(
          'All your journeys in one place.',
          style: TextStyle(fontSize: 15, color: _muted),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: const Color(0xFFDDEFF8),
            borderRadius: BorderRadius.circular(20),
          ),
          child: const Text(
            'SAMPLE DATA · PREVIEW',
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w600,
              color: _navy,
              letterSpacing: 0.5,
            ),
          ),
        ),
        const SizedBox(height: 20),
        Row(
          children: [
            Expanded(
              child: _summaryCard(
                icon: Icons.luggage_outlined,
                value: '${allTrips.length}',
                label: 'Total Trips',
                selected: _tripFilter == 'Total Trips',
                onTap: () => setState(() => _tripFilter = 'Total Trips'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _summaryCard(
                icon: Icons.event_available_outlined,
                value: '${upcomingTrips.length}',
                label: 'Upcoming',
                selected: _tripFilter == 'Upcoming',
                onTap: () => setState(() => _tripFilter = 'Upcoming'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _summaryCard(
                icon: Icons.check_circle_outline,
                value: '${completedTrips.length}',
                label: 'Completed',
                selected: _tripFilter == 'Completed',
                onTap: () => setState(() => _tripFilter = 'Completed'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 24),
        if (ongoingTrips.isNotEmpty) ...[
          const Text(
            'Currently travelling',
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.bold,
              color: _navy,
            ),
          ),
          const SizedBox(height: 12),
          ...ongoingTrips.map(
            (trip) => Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _buildTripCard(trip, featured: true),
            ),
          ),
          const SizedBox(height: 12),
        ],
        Text(
          _tripFilter,
          style: const TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.bold,
            color: _navy,
          ),
        ),
        const SizedBox(height: 12),
        if (filteredTrips.isEmpty)
          const Text(
            'No trips in this category yet.',
            style: TextStyle(fontSize: 14, color: _muted),
          )
        else
          ...filteredTrips.map(
            (trip) => Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _buildTripCard(trip),
            ),
          ),
      ],
    );
  }

  Widget _buildHome(String? name) {
    final now = DateTime.now();
    final hour = now.hour;

    final greeting = hour < 12
        ? 'Good morning'
        : hour < 17
        ? 'Good afternoon'
        : 'Good evening';

    final displayName = name?.trim().isNotEmpty == true
        ? name!.trim()
        : 'Traveller';

    final trips = <Map<String, dynamic>>[
      {
        'from': 'Chennai',
        'to': 'Bengaluru',
        'days': 3,
        'hour': 6,
        'minute': 15,
        'transport': 'Train',
        'icon': Icons.train_outlined,
      },
      {
        'from': 'Vellore',
        'to': 'Chennai',
        'days': 7,
        'hour': 9,
        'minute': 30,
        'transport': 'Bus',
        'icon': Icons.directions_bus_outlined,
      },
      {
        'from': 'Chennai',
        'to': 'Hyderabad',
        'days': 12,
        'hour': 14,
        'minute': 20,
        'transport': 'Flight',
        'icon': Icons.flight_outlined,
      },
      {
        'from': 'Bengaluru',
        'to': 'Mumbai',
        'days': 20,
        'hour': 8,
        'minute': 45,
        'transport': 'Flight',
        'icon': Icons.flight_outlined,
      },
      {
        'from': 'Chennai',
        'to': 'Coimbatore',
        'days': 34,
        'hour': 22,
        'minute': 10,
        'transport': 'Train',
        'icon': Icons.train_outlined,
      },
      {
        'from': 'Vellore',
        'to': 'Bengaluru',
        'days': 51,
        'hour': 7,
        'minute': 0,
        'transport': 'Bus',
        'icon': Icons.directions_bus_outlined,
      },
      {
        'from': 'Chennai',
        'to': 'Delhi',
        'days': 75,
        'hour': 10,
        'minute': 15,
        'transport': 'Flight',
        'icon': Icons.flight_outlined,
      },
    ];

    for (final trip in trips) {
      trip['departure'] = DateTime(
        now.year,
        now.month,
        now.day + trip['days'] as int,
        trip['hour'] as int,
        trip['minute'] as int,
      );
    }

    trips.sort(
      (a, b) =>
          (a['departure'] as DateTime).compareTo(b['departure'] as DateTime),
    );

    final upcomingTrips = trips.where((trip) {
      final departure = trip['departure'] as DateTime;
      return departure.isAfter(now) &&
          departure.difference(now) <= const Duration(days: 60);
    }).toList();

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 8),

          Text(
            '$greeting,',
            style: const TextStyle(fontSize: 17, color: _muted),
          ),
          const SizedBox(height: 4),

          Text(
            displayName,
            style: const TextStyle(
              fontSize: 29,
              fontWeight: FontWeight.bold,
              color: _navy,
            ),
          ),
          const SizedBox(height: 8),

          const Text(
            'Ready for your next journey?',
            style: TextStyle(fontSize: 15, color: _muted),
          ),

          const SizedBox(height: 28),

          Row(
            children: [
              const Text(
                'Upcoming trips',
                style: TextStyle(
                  fontSize: 21,
                  fontWeight: FontWeight.bold,
                  color: _navy,
                ),
              ),
              const Spacer(),
              Text(
                '${upcomingTrips.length} trips',
                style: const TextStyle(color: _muted, fontSize: 13),
              ),
            ],
          ),

          const SizedBox(height: 8),

          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: const Color(0xFFDDEFF8),
              borderRadius: BorderRadius.circular(20),
            ),
            child: const Text(
              'SAMPLE DATA · PREVIEW',
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w600,
                color: _navy,
                letterSpacing: 0.5,
              ),
            ),
          ),

          const SizedBox(height: 18),

          if (upcomingTrips.isNotEmpty) ...[
            _buildHomeTripCard(upcomingTrips.first, featured: true),

            if (upcomingTrips.length > 1) ...[
              const SizedBox(height: 28),
              const Text(
                'Coming up next',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                  color: _navy,
                ),
              ),
              const SizedBox(height: 14),

              ...upcomingTrips
                  .skip(1)
                  .take(3)
                  .map(
                    (trip) => Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: _buildHomeTripCard(trip),
                    ),
                  ),

              if (upcomingTrips.length > 4) ...[
                const SizedBox(height: 4),
                Center(
                  child: TextButton.icon(
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => Scaffold(
                            backgroundColor: _canvas,
                            appBar: AppBar(
                              title: const Text('Upcoming trips'),
                              backgroundColor: _canvas,
                              foregroundColor: _navy,
                            ),
                            body: ListView.separated(
                              padding: const EdgeInsets.all(20),
                              itemCount: upcomingTrips.length,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(height: 12),
                              itemBuilder: (context, index) =>
                                  _buildHomeTripCard(upcomingTrips[index]),
                            ),
                          ),
                        ),
                      );
                    },
                    label: Text(
                      'View all ${upcomingTrips.length} upcoming trips >',
                    ),
                  ),
                ),
              ],
            ],
          ] else
            const Text('No upcoming trips.'),
        ],
      ),
    );
  }

  /// Home's ticket-style trip card. My Trips keeps using [_buildTripCard].
  Widget _buildHomeTripCard(
    Map<String, dynamic> trip, {
    bool featured = false,
  }) {
    return TripCard(trip: TripCardData.fromMap(trip), featured: featured);
  }

  Widget _summaryCard({
    required IconData icon,
    required String value,
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFFDDEFF8) : Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: selected ? const Color(0xFF769BB2) : Colors.transparent,
          ),
        ),
        child: Column(
          children: [
            Icon(icon, size: 23, color: const Color(0xFF527D9B)),
            const SizedBox(height: 10),
            Text(
              value,
              style: const TextStyle(
                fontSize: 23,
                fontWeight: FontWeight.bold,
                color: _navy,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              label,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 11, color: _muted),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTripCard(Map<String, dynamic> trip, {bool featured = false}) {
    return _buildHomeTripCard(trip, featured: featured);
  }

  Widget _buildProfile(String? name, String email) {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 20),
          const CircleAvatar(
            radius: 38,
            backgroundColor: _blue,
            child: Icon(Icons.person_outline, size: 40, color: _navy),
          ),
          const SizedBox(height: 18),
          Text(
            name?.isNotEmpty == true ? name! : 'Triply User',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 21,
              fontWeight: FontWeight.w600,
              color: _navy,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            email,
            textAlign: TextAlign.center,
            style: const TextStyle(color: _muted),
          ),
          const SizedBox(height: 36),
          OutlinedButton.icon(
            onPressed: _signOut,
            icon: const Icon(Icons.logout),
            label: const Text('Sign out'),
            style: OutlinedButton.styleFrom(
              foregroundColor: _navy,
              minimumSize: const Size.fromHeight(52),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
