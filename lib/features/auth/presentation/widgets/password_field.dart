import 'package:flutter/material.dart';

// Kolom password dengan tombol mata untuk menampilkan/menyembunyikan isi.
class PasswordField extends StatefulWidget {
  const PasswordField({
    super.key,
    required this.controller,
    required this.label,
    required this.validator,
    this.isNewPassword = false,
    this.enabled = true,
    this.onSubmitted,
    this.textInputAction = TextInputAction.done,
  });
  final TextEditingController controller;
  final String label;
  final FormFieldValidator<String> validator;
  final bool isNewPassword;
  final bool enabled;
  final VoidCallback? onSubmitted;
  final TextInputAction textInputAction;

  @override
  State<PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<PasswordField> {
  // _obscure = true artinya teks password disembunyikan.
  bool _obscure = true;
  @override
  Widget build(BuildContext context) => TextFormField(
    controller: widget.controller,
    enabled: widget.enabled,
    validator: widget.validator,
    obscureText: _obscure,
    autocorrect: false,
    enableSuggestions: false,
    autofillHints: [
      widget.isNewPassword ? AutofillHints.newPassword : AutofillHints.password,
    ],
    textInputAction: widget.textInputAction,
    onFieldSubmitted: (_) => widget.onSubmitted?.call(),
    decoration: InputDecoration(
      labelText: widget.label,
      prefixIcon: const Icon(Icons.lock_rounded),
      suffixIcon: IconButton(
        tooltip: _obscure
            ? 'Tampilkan ${widget.label.toLowerCase()}'
            : 'Sembunyikan ${widget.label.toLowerCase()}',
        onPressed: widget.enabled
            ? () => setState(() => _obscure = !_obscure)
            : null,
        icon: Icon(
          _obscure ? Icons.visibility_rounded : Icons.visibility_off_rounded,
        ),
      ),
    ),
  );
}
