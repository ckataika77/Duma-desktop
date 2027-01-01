import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../theme/swivt_theme.dart';
import 'common.dart';

/// Form body with 20px gaps (`.product-form`). Inside a dialog it adds no
/// padding of its own; with [panel] it becomes a bordered white card with
/// 28px padding (`.form-panel`).
class ProductForm extends StatelessWidget {
  const ProductForm({
    super.key,
    required this.formKey,
    required this.children,
    this.panel = false,
  });

  final GlobalKey<FormState> formKey;
  final List<Widget> children;
  final bool panel;

  @override
  Widget build(BuildContext context) {
    final body = Form(
      key: formKey,
      child: Padding(
        padding: EdgeInsets.all(panel ? 28 : 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < children.length; i++) ...[
              if (i > 0) const SizedBox(height: 20),
              children[i],
            ],
          ],
        ),
      ),
    );
    if (!panel) return body;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 680),
      child: Panel(child: body),
    );
  }
}

/// Muted intro paragraph inside a form.
class FormIntro extends StatelessWidget {
  const FormIntro(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Text(text,
      style: sans(15, color: SwivtColors.text3, height: 1.6));
}

/// Form heading (`.product-form h2`).
class FormHeading extends StatelessWidget {
  const FormHeading(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) =>
      Text(text, style: sans(24, weight: FontWeight.w500));
}

/// Two fields side by side (`.form-two`).
class FormTwo extends StatelessWidget {
  const FormTwo(this.left, this.right, {super.key});
  final Widget left;
  final Widget right;

  @override
  Widget build(BuildContext context) => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: left),
          const SizedBox(width: 16),
          Expanded(child: right),
        ],
      );
}

class _Labelled extends StatelessWidget {
  const _Labelled({required this.label, required this.child});
  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(label,
              style: sans(16, weight: FontWeight.w500, color: SwivtColors.text2)),
          const SizedBox(height: 8),
          child,
        ],
      );
}

InputDecoration _decoration({String? hint, Widget? suffix}) {
  OutlineInputBorder border(Color color, [double width = 1]) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(SwivtRadius.control),
        borderSide: BorderSide(color: color, width: width),
      );
  return InputDecoration(
    isDense: true,
    hintText: hint,
    hintStyle: sans(17, color: SwivtColors.text3),
    filled: true,
    fillColor: SwivtColors.card,
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
    constraints: const BoxConstraints(minHeight: 52),
    border: border(SwivtColors.lineStrong),
    enabledBorder: border(SwivtColors.lineStrong),
    focusedBorder: border(SwivtColors.ink, 2),
    errorBorder: border(SwivtColors.negative.withValues(alpha: 0.6)),
    focusedErrorBorder: border(SwivtColors.negative),
    errorStyle: sans(15, color: SwivtColors.negative),
    suffixIcon: suffix,
  );
}

String? _required(String? v) =>
    (v == null || v.trim().isEmpty) ? 'Please fill in this field' : null;

/// Labelled text input. Required unless [optional].
class SwivtInput extends StatefulWidget {
  const SwivtInput({
    super.key,
    required this.label,
    this.controller,
    this.initialValue,
    this.hint,
    this.optional = false,
    this.maxLines = 1,
    this.keyboardType,
    this.validator,
    this.onChanged,
    this.numeric = false,
    this.obscure = false,
    this.autofocus = false,
    this.suffix,
    this.onSubmitted,
    this.formatters,
  });

  final String label;
  final TextEditingController? controller;
  final String? initialValue;
  final String? hint;
  final bool optional;
  final int maxLines;
  final TextInputType? keyboardType;
  final String? Function(String?)? validator;
  final ValueChanged<String>? onChanged;
  final bool numeric;

  /// Hides what is typed, for passwords, until its eye is pressed.
  final bool obscure;
  final bool autofocus;
  final Widget? suffix;
  final ValueChanged<String>? onSubmitted;
  final List<TextInputFormatter>? formatters;

  @override
  State<SwivtInput> createState() => _SwivtInputState();
}

class _SwivtInputState extends State<SwivtInput> {
  bool _shown = false;

  @override
  Widget build(BuildContext context) {
    return _Labelled(
      label: widget.label,
      child: TextFormField(
        controller: widget.controller,
        initialValue: widget.controller == null ? widget.initialValue : null,
        minLines: widget.maxLines > 1 ? 4 : 1,
        maxLines: widget.maxLines,
        keyboardType:
            widget.numeric ? TextInputType.number : widget.keyboardType,
        inputFormatters: widget.numeric
            ? [FilteringTextInputFormatter.digitsOnly]
            : widget.formatters,
        style: sans(17),
        decoration: _decoration(
          hint: widget.hint,
          suffix: widget.obscure
              ? IconButton(
                  tooltip: _shown ? 'Hide password' : 'Show password',
                  onPressed: () => setState(() => _shown = !_shown),
                  icon: Icon(_shown ? LucideIcons.eyeOff : LucideIcons.eye,
                      size: 20, color: SwivtColors.text3),
                )
              : widget.suffix,
        ),
        obscureText: widget.obscure && !_shown,
        autofocus: widget.autofocus,
        onFieldSubmitted: widget.onSubmitted,
        onChanged: widget.onChanged,
        validator: (v) {
          if (!widget.optional) {
            final r = _required(v);
            if (r != null) return r;
          }
          return widget.validator?.call(v);
        },
      ),
    );
  }
}

/// A text field with no label, for use in a row.
class PlainInput extends StatelessWidget {
  const PlainInput(
      {super.key,
      required this.controller,
      this.hint,
      this.validator,
      this.enabled = true});
  final TextEditingController controller;
  final String? hint;
  final String? Function(String?)? validator;
  final bool enabled;

  @override
  Widget build(BuildContext context) => TextFormField(
        controller: controller,
        enabled: enabled,
        style: sans(17),
        decoration: _decoration(hint: hint),
        validator: validator,
      );
}

/// Labelled dropdown (`select`).
class SwivtSelect extends StatelessWidget {
  const SwivtSelect({
    super.key,
    required this.label,
    required this.value,
    required this.options,
    required this.onChanged,
  });

  final String label;
  final String value;
  final List<String> options;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final items = {value, ...options}.toList();
    return _Labelled(
      label: label,
      child: DropdownButtonFormField<String>(
        initialValue: value,
        isExpanded: true,
        style: sans(17),
        dropdownColor: Colors.white,
        borderRadius: BorderRadius.circular(SwivtRadius.control),
        icon: const Icon(LucideIcons.chevronDown,
            size: 20, color: SwivtColors.text3),
        decoration: _decoration(),
        items: [
          for (final o in items)
            DropdownMenuItem(value: o, child: Text(o, style: sans(17))),
        ],
        onChanged: (v) {
          if (v != null) onChanged(v);
        },
      ),
    );
  }
}

/// Labelled date picker field showing yyyy-mm-dd.
class SwivtDateInput extends StatefulWidget {
  const SwivtDateInput(
      {super.key, required this.label, this.initial, this.onChanged});
  final String label;
  final DateTime? initial;
  final ValueChanged<DateTime>? onChanged;

  @override
  State<SwivtDateInput> createState() => _SwivtDateInputState();
}

class _SwivtDateInputState extends State<SwivtDateInput> {
  late final _controller = TextEditingController(
      text: widget.initial == null ? '' : _format(widget.initial!));
  late DateTime? _value = widget.initial;

  static String _format(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _value ?? now,
      firstDate: DateTime(2020),
      lastDate: DateTime(now.year + 5),
    );
    if (picked == null) return;
    setState(() {
      _value = picked;
      _controller.text = _format(picked);
    });
    widget.onChanged?.call(picked);
  }

  @override
  Widget build(BuildContext context) => _Labelled(
        label: widget.label,
        child: TextFormField(
          controller: _controller,
          readOnly: true,
          onTap: _pick,
          mouseCursor: SystemMouseCursors.click,
          style: sans(17),
          decoration: _decoration(
              hint: 'yyyy-mm-dd',
              suffix: const Icon(LucideIcons.calendarDays,
                  size: 20, color: SwivtColors.text3)),
          validator: _required,
        ),
      );
}

/// Labelled time picker field showing HH:mm.
class SwivtTimeInput extends StatefulWidget {
  const SwivtTimeInput({super.key, required this.label, required this.initial});
  final String label;
  final TimeOfDay initial;

  @override
  State<SwivtTimeInput> createState() => _SwivtTimeInputState();
}

class _SwivtTimeInputState extends State<SwivtTimeInput> {
  late TimeOfDay _value = widget.initial;
  late final _controller = TextEditingController(text: _format(_value));

  static String _format(TimeOfDay t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _value,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
    );
    if (picked == null) return;
    setState(() {
      _value = picked;
      _controller.text = _format(picked);
    });
  }

  @override
  Widget build(BuildContext context) => _Labelled(
        label: widget.label,
        child: TextFormField(
          controller: _controller,
          readOnly: true,
          onTap: _pick,
          mouseCursor: SystemMouseCursors.click,
          style: sans(17),
          decoration: _decoration(
              suffix: const Icon(LucideIcons.clock3,
                  size: 20, color: SwivtColors.text3)),
        ),
      );
}

/// Full-width ink submit button (`.form-submit`).
class FormSubmit extends StatelessWidget {
  const FormSubmit({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon = LucideIcons.check,
    this.busy = false,
  });

  final String label;
  final VoidCallback onPressed;
  final IconData icon;

  /// Shows a spinner and ignores clicks.
  final bool busy;

  @override
  Widget build(BuildContext context) {
    const fg = Color(0xFFFBFAF8);
    return Tap(
      onTap: busy ? null : onPressed,
      pressScale: true,
      radius: SwivtRadius.control,
      color: SwivtColors.action,
      hoverColor: SwivtColors.actionHover,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: SizedBox(
        height: 52,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(label, style: sans(17, weight: FontWeight.w500, color: fg)),
            const SizedBox(width: 8),
            if (busy)
              const SizedBox.square(
                  dimension: 14,
                  child: CircularProgressIndicator(strokeWidth: 2, color: fg))
            else
              Icon(icon, size: 20, color: fg),
          ],
        ),
      ),
    );
  }
}

/// Green confirmation note (`.inline-success`).
class InlineSuccess extends StatelessWidget {
  const InlineSuccess(this.text, {super.key, this.showIcon = true});
  final String text;
  final bool showIcon;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: const Color(0xFFEEF8F2),
          borderRadius: BorderRadius.circular(SwivtRadius.control),
        ),
        child: Row(
          children: [
            if (showIcon) ...[
              const Icon(LucideIcons.check,
                  size: 20, color: SwivtColors.positive),
              const SizedBox(width: 8),
            ],
            Expanded(
              child: Text(text,
                  style: sans(16, color: SwivtColors.positive, height: 1.6)),
            ),
          ],
        ),
      );
}

/// Amber note for something to know about, with an optional way on.
class InlineNotice extends StatelessWidget {
  const InlineNotice(this.text, {super.key, this.action, this.onAction});
  final String text;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Semantics(
        liveRegion: true,
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: SwivtColors.waitingBg,
            borderRadius: BorderRadius.circular(SwivtRadius.control),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(text,
                  style: sans(16, color: SwivtColors.noticeText, height: 1.5)),
              if (onAction != null) ...[
                const SizedBox(height: 8),
                TextAction(
                    label: action!,
                    icon: LucideIcons.rotateCw,
                    color: SwivtColors.noticeText,
                    size: 16,
                    onTap: onAction!),
              ],
            ],
          ),
        ),
      );
}

/// Red note for something that failed.
class InlineError extends StatelessWidget {
  const InlineError(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
        liveRegion: true,
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFFFDF0EF),
            borderRadius: BorderRadius.circular(SwivtRadius.control),
          ),
          child: Text(text,
              style: sans(16, color: SwivtColors.negative, height: 1.5)),
        ),
      );
}

