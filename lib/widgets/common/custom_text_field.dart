import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// A reusable, opinionated TextFormField used across the app (login, signup, forms).
///
/// Features:
/// - `isPassword` toggles an internal obscure-text visibility button.
/// - Accepts an external controller or uses an internal one.
/// - Optional clear button when `showClearButton` is true.
/// - Uses `TextFormField` so it integrates with `Form`/`GlobalKey<FormState>`.
class CustomTextField extends StatefulWidget {
  const CustomTextField({
    Key? key,
    this.controller,
    this.initialValue,
    this.label,
    this.hintText,
    this.isPassword = false,
    this.keyboardType = TextInputType.text,
    this.textInputAction = TextInputAction.next,
    this.focusNode,
    this.validator,
    this.onChanged,
    this.onFieldSubmitted,
    this.prefixIcon,
    this.suffixIcon,
    this.enabled = true,
    this.maxLength,
    this.maxLines = 1, // 👈 added here
    this.autofocus = false,
    this.contentPadding,
    this.filled,
    this.fillColor,
    this.borderRadius,
    this.showClearButton = true,
    this.autofillHints,
  }) : super(key: key);

  final TextEditingController? controller;
  final String? initialValue;
  final String? label;
  final String? hintText;
  final bool isPassword;
  final TextInputType keyboardType;
  final TextInputAction textInputAction;
  final FocusNode? focusNode;
  final FormFieldValidator<String>? validator;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onFieldSubmitted;
  final Widget? prefixIcon;
  final Widget? suffixIcon;
  final bool enabled;
  final int? maxLength;
  final int? maxLines; // 👈 added here
  final bool autofocus;
  final EdgeInsetsGeometry? contentPadding;
  final bool? filled;
  final Color? fillColor;
  final BorderRadius? borderRadius;
  final bool showClearButton;
  final Iterable<String>? autofillHints;

  @override
  State<CustomTextField> createState() => _CustomTextFieldState();
}

class _CustomTextFieldState extends State<CustomTextField> {
  late final TextEditingController _controller;
  late bool _ownsController;
  late bool _obscureText;
  bool _showClear = false;

  @override
  void initState() {
    super.initState();
    _ownsController = widget.controller == null;
    _controller =
        widget.controller ??
        TextEditingController(text: widget.initialValue ?? '');
    _obscureText = widget.isPassword;
    _showClear = _controller.text.isNotEmpty;
    _controller.addListener(_handleControllerChanged);
  }

  void _handleControllerChanged() {
    final hasText = _controller.text.isNotEmpty;
    if (hasText != _showClear) {
      setState(() => _showClear = hasText);
    }
  }

  @override
  void dispose() {
    _controller.removeListener(_handleControllerChanged);
    if (_ownsController) {
      _controller.dispose();
    }
    super.dispose();
  }

  void _toggleObscure() {
    setState(() => _obscureText = !_obscureText);
  }

  void _clearField() {
    _controller.clear();
    widget.onChanged?.call('');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final radius = widget.borderRadius ?? BorderRadius.circular(8);

    Widget? suffix;

    if (widget.isPassword) {
      suffix = IconButton(
        icon: Icon(_obscureText ? Icons.visibility_off : Icons.visibility),
        onPressed: _toggleObscure,
        tooltip: _obscureText ? 'Show password' : 'Hide password',
      );
    } else if (widget.showClearButton && _showClear) {
      suffix = IconButton(
        icon: const Icon(Icons.clear),
        onPressed: _clearField,
        tooltip: 'Clear',
      );
    } else {
      suffix = widget.suffixIcon;
    }

    return TextFormField(
      controller: _controller,
      initialValue: widget.controller == null ? widget.initialValue : null,
      obscureText: _obscureText,
      keyboardType: widget.keyboardType,
      textInputAction: widget.textInputAction,
      focusNode: widget.focusNode,
      validator: widget.validator,
      onChanged: widget.onChanged,
      onFieldSubmitted: widget.onFieldSubmitted,
      maxLength: widget.maxLength,
      maxLines: widget.maxLines, // 👈 now wired in
      autofocus: widget.autofocus,
      enabled: widget.enabled,
      autofillHints:
          widget.autofillHints?.toList() ??
          (widget.isPassword ? const <String>[AutofillHints.password] : null),
      decoration: InputDecoration(
        labelText: widget.label,
        hintText: widget.hintText,
        prefixIcon: widget.prefixIcon,
        suffixIcon: suffix,
        isDense: true,
        filled: widget.filled ?? true,
        fillColor:
            widget.fillColor ??
            theme.inputDecorationTheme.fillColor ??
            theme.cardColor,
        contentPadding:
            widget.contentPadding ??
            const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: radius,
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: radius,
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: radius,
          borderSide: BorderSide(width: 1.5),
        ),
      ),
    );
  }
}