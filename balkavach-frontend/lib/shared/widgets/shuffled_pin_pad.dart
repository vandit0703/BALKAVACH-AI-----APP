import 'dart:math';

import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../l10n/app_localizations.dart';

typedef PinCompletedCallback = void Function(String pin);

class ShuffledPinPad extends StatefulWidget {
  const ShuffledPinPad({
    super.key,
    required this.onCompleted,
    this.onReset,
    this.enabled = true,
  });

  final PinCompletedCallback onCompleted;

  /// The PIN reported by [onCompleted] no longer stands: the pad was cleared
  /// or one of its six digits was removed.
  final VoidCallback? onReset;
  final bool enabled;

  @override
  State<ShuffledPinPad> createState() => ShuffledPinPadState();
}

class ShuffledPinPadState extends State<ShuffledPinPad> {
  String _pin = '';
  late List<int> _digits;

  @override
  void initState() {
    super.initState();
    _shuffle();
  }

  void _shuffle() {
    final random = Random.secure();
    _digits = List<int>.generate(10, (index) => index)..shuffle(random);
  }

  void reset() {
    if (!mounted) return;
    setState(() {
      _pin = '';
      _shuffle();
    });
    widget.onReset?.call();
  }

  void _press(int digit) {
    if (!widget.enabled || _pin.length >= 6) return;
    setState(() {
      _pin += digit.toString();
    });
    if (_pin.length == 6) widget.onCompleted(_pin);
  }

  void _backspace() {
    if (!widget.enabled || _pin.isEmpty) return;
    final wasComplete = _pin.length == 6;
    setState(() => _pin = _pin.substring(0, _pin.length - 1));
    if (wasComplete) widget.onReset?.call();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final l10n = AppLocalizations.of(context);
    return Semantics(
      label: l10n.parentPinKeypad,
      child: Column(
        children: [
          Semantics(
            label: l10n.parentPinDigitsEntered(_pin.length),
            liveRegion: true,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(6, (index) {
                final filled = index < _pin.length;
                return Container(
                  key: Key('pin.indicator.$index'),
                  width: 28,
                  height: 28,
                  margin: const EdgeInsets.symmetric(horizontal: 4),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: filled ? colors.primary : colors.surfaceContainerHighest,
                    border: Border.all(color: colors.outlineVariant),
                  ),
                );
              }),
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          LayoutBuilder(
            builder: (context, constraints) {
              final buttonSize = constraints.maxWidth < 360 ? 68.0 : 76.0;
              return Wrap(
                alignment: WrapAlignment.center,
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                children: [
                  for (final digit in _digits)
                    SizedBox(
                      width: buttonSize,
                      height: buttonSize,
                      child: OutlinedButton(
                        key: Key('pin.digit.$digit'),
                        onPressed: widget.enabled ? () => _press(digit) : null,
                        style: OutlinedButton.styleFrom(
                          shape: const CircleBorder(),
                          textStyle: context.text.titleLarge,
                        ),
                        child: Text(digit.toString()),
                      ),
                    ),
                  _ActionButton(
                    key: const Key('pin.backspace'),
                    size: buttonSize,
                    icon: Icons.backspace_outlined,
                    tooltip: l10n.parentPinBackspace,
                    onPressed: widget.enabled ? _backspace : null,
                  ),
                  _ActionButton(
                    key: const Key('pin.clear'),
                    size: buttonSize,
                    icon: Icons.close_rounded,
                    tooltip: l10n.parentPinClear,
                    onPressed: widget.enabled ? reset : null,
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({
    super.key,
    required this.size,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final double size;
  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: Tooltip(
        message: tooltip,
        excludeFromSemantics: true,
        child: OutlinedButton(
          onPressed: onPressed,
          style: OutlinedButton.styleFrom(shape: const CircleBorder()),
          child: Icon(icon, semanticLabel: tooltip),
        ),
      ),
    );
  }
}
