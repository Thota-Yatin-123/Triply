import 'package:google_sign_in/google_sign_in.dart';

class TriplyGoogleSignIn {
  TriplyGoogleSignIn._();

  static const String _webClientId =
      '364519128255-urjnvfrtdo2t4vb50rbs134fi0j46boq.apps.googleusercontent.com';

  static Future<void>? _initialization;

  static Future<void> ensureInitialized() {
    return _initialization ??= GoogleSignIn.instance.initialize(
      serverClientId: _webClientId,
    );
  }
}
