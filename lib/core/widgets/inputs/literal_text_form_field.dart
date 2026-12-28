import 'package:material_ui/material_ui.dart';

/// A [TextFormField] for text a machine reads: code, config, ids and paths.
///
/// Turns off smart quotes, smart dashes, autocorrect and suggestions, which
/// would otherwise rewrite what the user typed (`"` or `--` on iOS).
class LiteralTextFormField extends TextFormField {
  LiteralTextFormField({
    super.key,
    super.controller,
    super.focusNode,
    super.decoration,
    super.keyboardType,
    super.textInputAction,
    super.style,
    super.readOnly,
    super.obscureText,
    super.minLines,
    super.maxLines,
    super.maxLength,
    super.enabled,
    super.onChanged,
    super.validator,
  }) : super(
         autocorrect: false,
         enableSuggestions: false,
         smartQuotesType: SmartQuotesType.disabled,
         smartDashesType: SmartDashesType.disabled,
       );
}
