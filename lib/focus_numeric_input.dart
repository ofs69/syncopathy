import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

class FocusNumericInput extends StatefulWidget {
  final double value;
  final ValueChanged<double> onChanged;
  final double? min;
  final double? max;
  final String? label;
  final bool unfocusOnTapOutside;

  const FocusNumericInput({
    super.key,
    required this.value,
    required this.onChanged,
    this.min,
    this.max,
    this.label,
    this.unfocusOnTapOutside = false,
  });

  @override
  State<FocusNumericInput> createState() => _FocusNumericInputState();
}

class _FocusNumericInputState extends State<FocusNumericInput> {
  static final _signedInteger = RegExp(r'^-?[0-9]*$');
  static final _signedInput = TextInputFormatter.withFunction(
    (oldValue, newValue) =>
        _signedInteger.hasMatch(newValue.text) ? newValue : oldValue,
  );

  late final TextEditingController _controller;
  late final FocusNode _focusNode;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.value.round().toString());
    _focusNode = FocusNode();
    _focusNode.addListener(_onFocusChange);
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.removeListener(_onFocusChange);
    _focusNode.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(FocusNumericInput oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.value != oldWidget.value) {
      _controller.text = widget.value.round().toString();
    }
  }

  void _onFocusChange() {
    if (!_focusNode.hasFocus) {
      final raw = _controller.text;
      var value = double.tryParse(raw.isEmpty ? '0' : raw) ?? widget.value;
      final min = widget.min;
      final max = widget.max;
      if (min != null && value < min) value = min;
      if (max != null && value > max) value = max;
      final display = value.round().toString();
      if (display != raw) _controller.text = display;
      widget.onChanged(value);
    } else {
      _controller.selection = TextSelection(
        baseOffset: 0,
        extentOffset: _controller.text.length,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final signed = (widget.min ?? 0) < 0;
    return TextField(
      controller: _controller,
      focusNode: _focusNode,
      onTapOutside: widget.unfocusOnTapOutside
          ? (_) => _focusNode.unfocus()
          : null,
      decoration: InputDecoration(
        labelText: widget.label,
        border: const OutlineInputBorder(),
        contentPadding: const EdgeInsets.symmetric(horizontal: 12),
      ),
      keyboardType: TextInputType.numberWithOptions(signed: signed),
      inputFormatters: <TextInputFormatter>[
        signed ? _signedInput : FilteringTextInputFormatter.digitsOnly,
      ],
    );
  }
}
