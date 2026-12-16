import 'dart:async';

import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:file_picker/file_picker.dart';

import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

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
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF537B9D)),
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

enum AuthMode { signIn, signUp, forgotPassword }

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  AuthMode _mode = AuthMode.signIn;
  bool _obscurePassword = true;
  bool _busy = false;

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  String _friendlyError(Object error) {
    if (error is AuthException) {
      final message = error.message.toLowerCase();

      if (message.contains('email not confirmed')) {
        return 'Please verify your email before signing in.';
      }
      if (message.contains('invalid login credentials')) {
        return 'Incorrect email or password.';
      }
      if (message.contains('password')) {
        return error.message;
      }
      if (message.contains('network')) {
        return 'Network error. Check your internet connection.';
      }
      return error.message;
    }

    return 'Something went wrong. Please try again.';
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _busy = true);

    try {
      final email = _emailController.text.trim().toLowerCase();
      final password = _passwordController.text;

      switch (_mode) {
        case AuthMode.signIn:
          await supabase.auth.signInWithPassword(
            email: email,
            password: password,
          );
          break;

        case AuthMode.signUp:
          await supabase.auth.signUp(
            email: email,
            password: password,
            emailRedirectTo: authRedirectUrl,
            data: {'full_name': _nameController.text.trim()},
          );

          if (!mounted) return;
          _showMessage(
            'Registration submitted. Check your email for the verification link.',
          );
          setState(() => _mode = AuthMode.signIn);
          return;

        case AuthMode.forgotPassword:
          await supabase.auth.resetPasswordForEmail(
            email,
            redirectTo: authRedirectUrl,
          );

          if (!mounted) return;
          _showMessage(
            'If an account exists for this email, a password reset link has been sent.',
          );
          setState(() => _mode = AuthMode.signIn);
          return;
      }
    } catch (error) {
      _showMessage(_friendlyError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String get _title {
    switch (_mode) {
      case AuthMode.signIn:
        return 'Welcome back';
      case AuthMode.signUp:
        return 'Create account';
      case AuthMode.forgotPassword:
        return 'Reset password';
    }
  }

  String get _subtitle {
    switch (_mode) {
      case AuthMode.signIn:
        return 'Sign in to continue';
      case AuthMode.signUp:
        return 'Create your Triply account';
      case AuthMode.forgotPassword:
        return 'Enter your email to receive a reset link';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(28),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SizedBox(height: 32),
                    const Text(
                      'Triply',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 32,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 48),
                    Text(
                      _title,
                      style: Theme.of(context).textTheme.headlineMedium,
                    ),
                    const SizedBox(height: 8),
                    Text(_subtitle),
                    const SizedBox(height: 32),

                    if (_mode == AuthMode.signUp) ...[
                      TextFormField(
                        controller: _nameController,
                        textCapitalization: TextCapitalization.words,
                        decoration: const InputDecoration(
                          labelText: 'Full name',
                          border: OutlineInputBorder(),
                        ),
                        validator: (value) {
                          if (_mode != AuthMode.signUp) return null;
                          if (value == null || value.trim().isEmpty) {
                            return 'Enter your name';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 20),
                    ],

                    TextFormField(
                      controller: _emailController,
                      keyboardType: TextInputType.emailAddress,
                      autocorrect: false,
                      decoration: const InputDecoration(
                        labelText: 'Email address',
                        border: OutlineInputBorder(),
                      ),
                      validator: (value) {
                        if (value == null || value.trim().isEmpty) {
                          return 'Enter your email address';
                        }
                        if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$')
                            .hasMatch(value.trim())) {
                          return 'Enter a valid email address';
                        }
                        return null;
                      },
                    ),

                    if (_mode != AuthMode.forgotPassword) ...[
                      const SizedBox(height: 20),
                      TextFormField(
                        controller: _passwordController,
                        obscureText: _obscurePassword,
                        decoration: InputDecoration(
                          labelText: 'Password',
                          border: const OutlineInputBorder(),
                          suffixIcon: IconButton(
                            onPressed: () {
                              setState(() {
                                _obscurePassword = !_obscurePassword;
                              });
                            },
                            icon: Icon(
                              _obscurePassword
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined,
                            ),
                          ),
                        ),
                        validator: (value) {
                          if (value == null || value.isEmpty) {
                            return 'Enter your password';
                          }
                          if (_mode == AuthMode.signUp && value.length < 8) {
                            return 'Use at least 8 characters';
                          }
                          return null;
                        },
                      ),
                    ],

                    if (_mode == AuthMode.signIn)
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton(
                          onPressed: _busy
                              ? null
                              : () => setState(
                                  () => _mode = AuthMode.forgotPassword,
                                ),
                          child: const Text('Forgot password?'),
                        ),
                      ),

                    const SizedBox(height: 16),
                    SizedBox(
                      height: 52,
                      child: FilledButton(
                        onPressed: _busy ? null : _submit,
                        child: _busy
                            ? const SizedBox(
                                height: 22,
                                width: 22,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : Text(switch (_mode) {
                                AuthMode.signIn => 'Sign in',
                                AuthMode.signUp => 'Create account',
                                AuthMode.forgotPassword => 'Send reset link',
                              }),
                      ),
                    ),
                    const SizedBox(height: 24),

                    if (_mode != AuthMode.forgotPassword)
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            _mode == AuthMode.signIn
                                ? "Don't have an account? "
                                : 'Already have an account? ',
                          ),
                          TextButton(
                            onPressed: _busy
                                ? null
                                : () {
                                    setState(() {
                                      _mode = _mode == AuthMode.signIn
                                          ? AuthMode.signUp
                                          : AuthMode.signIn;
                                    });
                                  },
                            child: Text(
                              _mode == AuthMode.signIn
                                  ? 'Create account'
                                  : 'Sign in',
                            ),
                          ),
                        ],
                      )
                    else
                      TextButton(
                        onPressed: _busy
                            ? null
                            : () => setState(() => _mode = AuthMode.signIn),
                        child: const Text('Back to sign in'),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class ResetPasswordScreen extends StatefulWidget {
  const ResetPasswordScreen({required this.onComplete, super.key});

  final VoidCallback onComplete;

  @override
  State<ResetPasswordScreen> createState() => _ResetPasswordScreenState();
}

class _ResetPasswordScreenState extends State<ResetPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();

  bool _busy = false;
  bool _obscure = true;

  @override
  void dispose() {
    _passwordController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  Future<void> _updatePassword() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _busy = true);

    try {
      await supabase.auth.updateUser(
        UserAttributes(password: _passwordController.text),
      );

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Password updated successfully.')),
      );
      widget.onComplete();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            error is AuthException
                ? error.message
                : 'Could not update password.',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Set new password')),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(28),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Choose a new password',
                      style: Theme.of(context).textTheme.headlineMedium,
                    ),
                    const SizedBox(height: 28),
                    TextFormField(
                      controller: _passwordController,
                      obscureText: _obscure,
                      decoration: InputDecoration(
                        labelText: 'New password',
                        border: const OutlineInputBorder(),
                        suffixIcon: IconButton(
                          onPressed: () => setState(() => _obscure = !_obscure),
                          icon: Icon(
                            _obscure
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                          ),
                        ),
                      ),
                      validator: (value) {
                        if (value == null || value.length < 8) {
                          return 'Use at least 8 characters';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 20),
                    TextFormField(
                      controller: _confirmController,
                      obscureText: true,
                      decoration: const InputDecoration(
                        labelText: 'Confirm new password',
                        border: OutlineInputBorder(),
                      ),
                      validator: (value) {
                        if (value != _passwordController.text) {
                          return 'Passwords do not match';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 24),
                    SizedBox(
                      height: 52,
                      child: FilledButton(
                        onPressed: _busy ? null : _updatePassword,
                        child: _busy
                            ? const CircularProgressIndicator()
                            : const Text('Update password'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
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
    final name = user?.userMetadata?['full_name'] as String?;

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
          ? _buildHome(name)
          : _selectedIndex == 1
          ? _buildMyTrips()
          : _buildProfile(name, user?.email ?? ''),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerDocked,
      floatingActionButton: FloatingActionButton(
        onPressed: _showScanMessage,
        tooltip: 'Scan or upload ticket',
        backgroundColor: _blue,
        foregroundColor: _navy,
        elevation: 3,
        shape: const CircleBorder(),
        child: const Icon(Icons.document_scanner_outlined, size: 27),
      ),
      bottomNavigationBar: BottomAppBar(
        color: Colors.white,
        elevation: 8,
        shape: const CircularNotchedRectangle(),
        notchMargin: 9,
        child: SizedBox(
          height: 66,
          child: Row(
            children: [
              Expanded(
                child: _navItem(
                  icon: Icons.home_outlined,
                  label: 'Home',
                  selected: _selectedIndex == 0,
                  onTap: () => setState(() => _selectedIndex = 0),
                ),
              ),
              const Expanded(child: SizedBox()),
              const SizedBox(width: 64),
              Expanded(
                child: _navItem(
                  icon: Icons.luggage_outlined,
                  label: 'My Trips',
                  selected: _selectedIndex == 1,
                  onTap: () => setState(() => _selectedIndex = 1),
                ),
              ),
              Expanded(
                child: _navItem(
                  icon: Icons.person_outline,
                  label: 'Profile',
                  selected: _selectedIndex == 2,
                  onTap: () => setState(() => _selectedIndex = 2),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _navItem({
    required IconData icon,
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 24, color: selected ? _navy : _muted),
          const SizedBox(height: 3),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: selected ? FontWeight.w600 : FontWeight.normal,
              color: selected ? _navy : _muted,
            ),
          ),
        ],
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
            _buildTripCard(upcomingTrips.first, featured: true),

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
                      child: _buildTripCard(trip),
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
                                  _buildTripCard(upcomingTrips[index]),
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
    final departure = trip['departure'] as DateTime;

    final time =
        '${departure.hour.toString().padLeft(2, '0')}:'
        '${departure.minute.toString().padLeft(2, '0')}';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: featured ? const Color(0xFFDDEFF8) : Colors.white,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                trip['icon'] as IconData,
                size: 19,
                color: const Color(0xFF769BB2),
              ),
              if (featured) ...[
                const SizedBox(width: 8),
                Text(
                  trip['status'] == 'ongoing'
                      ? 'CURRENTLY TRAVELLING'
                      : 'YOUR NEXT TRIP',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: _navy,
                    letterSpacing: 0.6,
                  ),
                ),
              ],
              const Spacer(),
              Text(
                '${trip['transport']} · $time',
                style: const TextStyle(fontSize: 12, color: _muted),
              ),
            ],
          ),

          const SizedBox(height: 18),

          Text(
            _formatTripDate(departure),
            style: const TextStyle(fontSize: 14, color: _muted),
          ),

          const SizedBox(height: 18),

          Row(
            children: [
              Expanded(
                child: Text(
                  trip['from'] as String,
                  style: TextStyle(
                    fontSize: featured ? 22 : 18,
                    fontWeight: FontWeight.bold,
                    color: _navy,
                  ),
                ),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 10),
                child: Icon(
                  Icons.arrow_forward_rounded,
                  color: Color(0xFF769BB2),
                ),
              ),
              Expanded(
                child: Text(
                  trip['to'] as String,
                  textAlign: TextAlign.end,
                  style: TextStyle(
                    fontSize: featured ? 22 : 18,
                    fontWeight: FontWeight.bold,
                    color: _navy,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  String _formatTripDate(DateTime date) {
    const weekdays = [
      'Monday',
      'Tuesday',
      'Wednesday',
      'Thursday',
      'Friday',
      'Saturday',
      'Sunday',
    ];

    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];

    return '${weekdays[date.weekday - 1]}, '
        '${date.day} ${months[date.month - 1]} ${date.year}';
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

class TicketScannerScreen extends StatefulWidget {
  const TicketScannerScreen({super.key});

  @override
  State<TicketScannerScreen> createState() => _TicketScannerScreenState();
}

class _TicketScannerScreenState extends State<TicketScannerScreen> {
  late final MobileScannerController _cameraController =
      MobileScannerController(
        facing: CameraFacing.back,
        detectionSpeed: DetectionSpeed.normal,
      );

  bool _hasResult = false;
  bool _isPickingFile = false;
  String? _result;
  String? _fileName;
  bool _isBarcode = false;

  void _onDetect(BarcodeCapture capture) {
    if (_hasResult) return;

    for (final barcode in capture.barcodes) {
      final value = barcode.rawValue;

      if (value != null && value.trim().isNotEmpty) {
        setState(() {
          _hasResult = true;
          _isBarcode = true;
          _result = value.trim();
          _fileName = null;
        });
        return;
      }
    }
  }

  Future<void> _pickTicket() async {
    if (_isPickingFile) return;

    setState(() => _isPickingFile = true);

    try {
      final files = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['pdf', 'jpg', 'jpeg', 'png'],
      );

      if (!mounted) return;

      if (files.isNotEmpty) {
        setState(() {
          _hasResult = true;
          _isBarcode = false;
          _result = null;
          _fileName = files.first.name;
        });
      }
    } catch (error) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not select that file. Please try again.'),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isPickingFile = false);
      }
    }
  }

  void _scanAgain() {
    setState(() {
      _hasResult = false;
      _result = null;
      _fileName = null;
      _isBarcode = false;
    });
  }

  @override
  void dispose() {
    _cameraController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFEEF6FB),
      appBar: AppBar(
        backgroundColor: const Color(0xFFEEF6FB),
        foregroundColor: const Color(0xFF18364D),
        elevation: 0,
        title: const Text(
          'Add a ticket',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const Text(
              'Scan your ticket',
              style: TextStyle(
                fontSize: 23,
                fontWeight: FontWeight.bold,
                color: Color(0xFF18364D),
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Position your ticket QR code or barcode inside the camera.',
              style: TextStyle(fontSize: 14, color: Color(0xFF8297A5)),
            ),
            const SizedBox(height: 22),
            ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: SizedBox(
                height: 300,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    MobileScanner(
                      controller: _cameraController,
                      fit: BoxFit.cover,
                      onDetect: _onDetect,
                      placeholderBuilder: (context) => const ColoredBox(
                        color: Color(0xFF18364D),
                        child: Center(
                          child: CircularProgressIndicator(color: Colors.white),
                        ),
                      ),
                      errorBuilder: (context, error) => ColoredBox(
                        color: const Color(0xFF18364D),
                        child: Center(
                          child: Padding(
                            padding: const EdgeInsets.all(20),
                            child: Text(
                              'Camera unavailable: ${error.errorCode.name}',
                              textAlign: TextAlign.center,
                              style: const TextStyle(color: Colors.white),
                            ),
                          ),
                        ),
                      ),
                    ),
                    Center(
                      child: Container(
                        width: 230,
                        height: 170,
                        decoration: BoxDecoration(
                          border: Border.all(color: Colors.white, width: 3),
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                    ),
                    if (_hasResult)
                      Container(
                        color: const Color(0xFF18364D).withValues(alpha: 0.8),
                        child: const Center(
                          child: Icon(
                            Icons.check_circle_outline,
                            color: Colors.white,
                            size: 60,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            const Center(
              child: Text(
                'Camera scanning supports QR codes and barcodes.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, color: Color(0xFF8297A5)),
              ),
            ),
            const SizedBox(height: 24),
            if (_hasResult) ...[
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.check_circle,
                          color: Color(0xFF527D9B),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          _isBarcode ? 'Code detected' : 'Ticket selected',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF18364D),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    SelectableText(
                      _isBarcode ? _result! : _fileName!,
                      style: const TextStyle(
                        fontSize: 13,
                        color: Color(0xFF527D9B),
                      ),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Ticket detail extraction will be available in the next stage.',
                      style: TextStyle(fontSize: 12, color: Color(0xFF8297A5)),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: _scanAgain,
                  child: const Text('Scan another ticket'),
                ),
              ),
            ] else ...[
              const SizedBox(height: 8),
              const Row(
                children: [
                  Expanded(child: Divider(color: Color(0xFFD1DEE7))),
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: 16),
                    child: Text(
                      'OR',
                      style: TextStyle(
                        color: Color(0xFF8297A5),
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                      ),
                    ),
                  ),
                  Expanded(child: Divider(color: Color(0xFFD1DEE7))),
                ],
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: _isPickingFile ? null : _pickTicket,
                  icon: const Icon(Icons.upload_file_outlined),
                  label: Text(
                    _isPickingFile ? 'Opening files...' : 'Upload PDF or image',
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFF18364D),
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    side: const BorderSide(color: Color(0xFF769BB2)),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              const Center(
                child: Text(
                  'Supported formats: PDF, JPG, JPEG and PNG',
                  style: TextStyle(fontSize: 12, color: Color(0xFF8297A5)),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
