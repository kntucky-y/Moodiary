import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/moodiary_colors.dart';

/// Six boxes for an emailed code. One invisible text field lies over them, so
/// pasting, autofill and deleting work as in any other field.
class CodeField extends StatefulWidget {
  const CodeField({
    super.key,
    required this.controller,
    this.onChanged,
    this.onSubmitted,
    this.errorText,
    this.autofocus = false,
  });

  static const int length = 6;

  final TextEditingController controller;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final String? errorText;
  final bool autofocus;

  @override
  State<CodeField> createState() => _CodeFieldState();
}

class _CodeFieldState extends State<CodeField> {
  final _focusNode = FocusNode();

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(CodeField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.errorText != null || widget.errorText == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _focusNode.requestFocus();
      _placeCursor();
    });
  }

  /// At the end, or over a rejected code so that typing replaces it.
  void _placeCursor() {
    final end = widget.controller.text.length;
    widget.controller.selection = TextSelection(
      baseOffset: widget.errorText == null ? end : 0,
      extentOffset: end,
    );
  }

  Widget _box(BuildContext context, int index) {
    final code = widget.controller.text;
    final active =
        _focusNode.hasFocus &&
        index == code.length.clamp(0, CodeField.length - 1);
    return Expanded(
      child: Container(
        alignment: Alignment.center,
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: context.mdInputFill,
          borderRadius: BorderRadius.circular(context.mdRadiusSm),
          border: Border.all(
            color: widget.errorText != null
                ? Theme.of(context).colorScheme.error
                : active
                ? context.mdPrimaryText
                : context.mdMutedText,
            width: active ? 2 : 1,
          ),
        ),
        child: index < code.length
            ? FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  code[index],
                  style: TextStyle(
                    fontSize: 24,
                    height: 1.2,
                    fontWeight: FontWeight.w600,
                    color: context.mdPrimaryText,
                  ),
                ),
              )
            : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final error = widget.errorText;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 56,
          child: Stack(
            fit: StackFit.expand,
            children: [
              ExcludeSemantics(
                child: ListenableBuilder(
                  listenable: Listenable.merge([widget.controller, _focusNode]),
                  builder: (context, _) => Row(
                    spacing: 8,
                    children: [
                      for (var i = 0; i < CodeField.length; i++)
                        _box(context, i),
                    ],
                  ),
                ),
              ),
              Semantics(
                label: 'Code, ${CodeField.length} digits',
                child: TextSelectionTheme(
                  data: const TextSelectionThemeData(
                    selectionColor: Colors.transparent,
                    selectionHandleColor: Colors.transparent,
                  ),
                  child: TextField(
                    controller: widget.controller,
                    focusNode: _focusNode,
                    autofocus: widget.autofocus,
                    keyboardType: TextInputType.number,
                    textInputAction: TextInputAction.done,
                    autofillHints: const [AutofillHints.oneTimeCode],
                    maxLength: CodeField.length,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    showCursor: false,
                    style: const TextStyle(
                      fontSize: 24,
                      color: Colors.transparent,
                    ),
                    decoration: const InputDecoration(
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      filled: false,
                      counterText: '',
                    ),
                    onTap: _placeCursor,
                    onChanged: widget.onChanged,
                    onSubmitted: widget.onSubmitted,
                  ),
                ),
              ),
            ],
          ),
        ),
        if (error != null) ...[
          const SizedBox(height: 8),
          Semantics(
            liveRegion: true,
            child: Text(
              error,
              style: TextStyle(
                fontSize: 14,
                color: Theme.of(context).colorScheme.error,
              ),
            ),
          ),
        ],
      ],
    );
  }
}
