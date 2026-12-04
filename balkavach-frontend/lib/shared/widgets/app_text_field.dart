import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../l10n/app_localizations.dart';

/// Label-above filled text field, matching the Stitch forms.
class AppTextField extends StatefulWidget {
  const AppTextField({
    required this.label,
    this.controller,
    this.hint,
    this.helper,
    this.trailingLabel,
    this.validator,
    this.keyboardType,
    this.textInputAction,
    this.autofillHints,
    this.obscure = false,
    this.showObscureToggle = false,
    this.showPasswordLabel,
    this.hidePasswordLabel,
    this.maxLength,
    this.maxLines = 1,
    this.minLines,
    this.inputFormatters,
    this.onFieldSubmitted,
    this.enabled = true,
    this.errorText,
    this.fieldKey,
    this.isRequired = false,
    super.key,
  });

  final String label;
  final TextEditingController? controller;
  final String? hint;
  final String? helper;
  final String? trailingLabel;
  final FormFieldValidator<String>? validator;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final Iterable<String>? autofillHints;
  final bool obscure;
  final bool showObscureToggle;
  final String? showPasswordLabel;
  final String? hidePasswordLabel;
  final int? maxLength;
  final int? maxLines;
  final int? minLines;
  final List<TextInputFormatter>? inputFormatters;
  final ValueChanged<String>? onFieldSubmitted;
  final bool enabled;

  /// Server-side error to show under the field (e.g. from a 422 response).
  final String? errorText;
  final Key? fieldKey;

  /// Marks the label with a `*` (see [RequiredLabel]).
  final bool isRequired;

  @override
  State<AppTextField> createState() => _AppTextFieldState();
}

class _AppTextFieldState extends State<AppTextField> {
  late bool _obscured = widget.obscure;

  @override
  void didUpdateWidget(covariant AppTextField oldWidget) {
    super.didUpdateWidget(oldWidget);
    // A reused state must not carry a password's hidden state to another field.
    if (oldWidget.obscure != widget.obscure) _obscured = widget.obscure;
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: RequiredLabel(widget.label, isRequired: widget.isRequired),
            ),
            if (widget.trailingLabel != null) ...[
              const SizedBox(width: AppSpacing.sm),
              Flexible(
                child: Text(
                  widget.trailingLabel!,
                  textAlign: TextAlign.end,
                  style: context.text.labelMedium?.copyWith(
                    color: context.colors.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        TextFormField(
          key: widget.fieldKey,
          controller: widget.controller,
          validator: widget.validator,
          keyboardType: widget.keyboardType,
          textInputAction: widget.textInputAction,
          autofillHints: widget.autofillHints,
          // Only a password field is ever masked.
          obscureText: widget.obscure && _obscured,
          enableSuggestions: !widget.obscure,
          autocorrect: !widget.obscure,
          maxLength: widget.maxLength,
          maxLines: widget.obscure ? 1 : widget.maxLines,
          minLines: widget.minLines,
          inputFormatters: widget.inputFormatters,
          onFieldSubmitted: widget.onFieldSubmitted,
          enabled: widget.enabled,
          autovalidateMode: AutovalidateMode.onUserInteractionIfError,
          style: context.text.bodyLarge,
          decoration: InputDecoration(
            hintText: widget.hint,
            helperText: widget.helper,
            errorText: widget.errorText,
            counterText: '',
            suffixIcon: widget.showObscureToggle
                ? IconButton(
                    tooltip: _obscured
                        ? widget.showPasswordLabel
                        : widget.hidePasswordLabel,
                    icon: Icon(
                      _obscured
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                    ),
                    onPressed: () => setState(() => _obscured = !_obscured),
                  )
                : null,
          ),
        ),
      ],
    );
  }
}

/// A form field label; a required field gets a trailing `*` in the error
/// colour. Screen readers hear the label followed by a localized "required".
class RequiredLabel extends StatelessWidget {
  const RequiredLabel(this.label, {this.isRequired = true, super.key});

  final String label;
  final bool isRequired;

  @override
  Widget build(BuildContext context) {
    final style = context.text.titleSmall;
    if (!isRequired) return Text(label, style: style);
    return Semantics(
      label: AppLocalizations.of(context).requiredFieldSemantics(label),
      excludeSemantics: true,
      child: Text.rich(
        TextSpan(
          text: label,
          children: [
            TextSpan(
              text: ' *',
              style: TextStyle(color: context.colors.error),
            ),
          ],
        ),
        style: style,
      ),
    );
  }
}
