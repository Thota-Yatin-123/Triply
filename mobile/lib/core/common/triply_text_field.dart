import 'package:material_ui/material_ui.dart';

import '../theme/triply_tokens.dart';

/// Standard Triply text input. Look and feel come from the theme's
/// `InputDecorationTheme`; this adds a consistent leading icon and sensible
/// defaults. Use it inside a `Form` like a normal `TextFormField`.
class TriplyTextField extends StatelessWidget {
  const TriplyTextField({
    required this.controller,
    required this.label,
    this.icon,
    this.suffix,
    this.validator,
    this.onChanged,
    this.onSubmitted,
    this.keyboardType,
    this.textInputAction,
    this.textCapitalization = TextCapitalization.none,
    this.autofillHints,
    this.autovalidateMode,
    this.obscureText = false,
    this.autocorrect = true,
    super.key,
  });

  final TextEditingController controller;
  final String label;
  final IconData? icon;
  final Widget? suffix;
  final FormFieldValidator<String>? validator;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final TextCapitalization textCapitalization;
  final Iterable<String>? autofillHints;
  final AutovalidateMode? autovalidateMode;
  final bool obscureText;
  final bool autocorrect;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: controller,
      style: TriplyType.body,
      keyboardType: keyboardType,
      textInputAction: textInputAction,
      textCapitalization: textCapitalization,
      autofillHints: autofillHints,
      autovalidateMode: autovalidateMode,
      obscureText: obscureText,
      autocorrect: obscureText ? false : autocorrect,
      enableSuggestions: !obscureText,
      validator: validator,
      onChanged: onChanged,
      onFieldSubmitted: onSubmitted,
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: icon == null ? null : Icon(icon, size: TriplyIconSize.md),
        suffixIcon: suffix,
      ),
    );
  }
}

/// A [TriplyTextField] for passwords, with its own show/hide toggle.
class TriplyPasswordField extends StatefulWidget {
  const TriplyPasswordField({
    required this.controller,
    this.label = 'Password',
    this.validator,
    this.onChanged,
    this.onSubmitted,
    this.textInputAction,
    this.autofillHints = const [AutofillHints.password],
    this.autovalidateMode,
    super.key,
  });

  final TextEditingController controller;
  final String label;
  final FormFieldValidator<String>? validator;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final TextInputAction? textInputAction;
  final Iterable<String>? autofillHints;
  final AutovalidateMode? autovalidateMode;

  @override
  State<TriplyPasswordField> createState() => _TriplyPasswordFieldState();
}

class _TriplyPasswordFieldState extends State<TriplyPasswordField> {
  bool _obscure = true;

  @override
  Widget build(BuildContext context) {
    return TriplyTextField(
      controller: widget.controller,
      label: widget.label,
      icon: Icons.lock_outline_rounded,
      obscureText: _obscure,
      validator: widget.validator,
      onChanged: widget.onChanged,
      onSubmitted: widget.onSubmitted,
      textInputAction: widget.textInputAction,
      autofillHints: widget.autofillHints,
      autovalidateMode: widget.autovalidateMode,
      suffix: IconButton(
        tooltip: _obscure ? 'Show password' : 'Hide password',
        onPressed: () => setState(() => _obscure = !_obscure),
        icon: Icon(
          _obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined,
        ),
      ),
    );
  }
}
