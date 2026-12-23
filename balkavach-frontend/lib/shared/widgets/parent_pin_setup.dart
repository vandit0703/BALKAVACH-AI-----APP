import 'package:flutter/material.dart';

import '../../core/errors/api_exception.dart';
import '../../core/theme/app_spacing.dart';
import '../../l10n/app_localizations.dart';
import 'parent_pin_errors.dart';
import 'shuffled_pin_pad.dart';

typedef ParentPinSubmit = Future<void> Function(String pin);

class ParentPinSetupDialog extends StatefulWidget {
  const ParentPinSetupDialog({
    super.key,
    required this.onSubmit,
    this.onComplete,
  });

  final ParentPinSubmit onSubmit;
  final VoidCallback? onComplete;

  @override
  State<ParentPinSetupDialog> createState() => _ParentPinSetupDialogState();
}

class _ParentPinSetupDialogState extends State<ParentPinSetupDialog> {
  final GlobalKey<_PinStepState> _stepKey = GlobalKey<_PinStepState>();
  String? _createdPin;
  bool _busy = false;
  String? _error;

  /// Back to choosing a PIN, with an empty keypad and [error] shown.
  void _startOver(String error) {
    setState(() {
      _error = error;
      _createdPin = null;
    });
    _stepKey.currentState?.resetPad();
  }

  Future<void> _submitConfirmed(String confirmation) async {
    final l10n = AppLocalizations.of(context);
    if (_createdPin != confirmation) {
      _startOver(l10n.parentPinMismatch);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.onSubmit(confirmation);
      if (!mounted) return;
      Navigator.of(context).pop();
      widget.onComplete?.call();
    } on ApiException catch (error) {
      if (!mounted) return;
      if (error.code == 'current_credential_required') {
        // A PIN is already set (an earlier save whose answer was lost, or
        // another phone). Asking again could never succeed.
        Navigator.of(context).pop();
        widget.onComplete?.call();
        return;
      }
      _startOver(describePinError(l10n, error));
    } catch (_) {
      if (!mounted) return;
      _startOver(l10n.parentPinSaveFailed);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return PopScope(
      canPop: false,
      child: Dialog(
        insetPadding: const EdgeInsets.all(AppSpacing.lg),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    _createdPin == null
                        ? l10n.parentPinCreateTitle
                        : l10n.parentPinConfirmTitle,
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    _createdPin == null
                        ? l10n.parentPinCreateBody
                        : l10n.parentPinConfirmBody,
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: AppSpacing.md),
                      child: Semantics(
                        liveRegion: true,
                        child: Text(
                          _error!,
                          key: const Key('parentPinSetup.error'),
                          style: TextStyle(color: Theme.of(context).colorScheme.error),
                        ),
                      ),
                    ),
                  _PinStep(
                    key: _stepKey,
                    busy: _busy,
                    confirming: _createdPin != null,
                    onCreate: (pin) {
                      setState(() {
                        _createdPin = pin;
                        _error = null;
                      });
                      // The confirm step needs an empty keypad to type into.
                      _stepKey.currentState?.resetPad();
                    },
                    onConfirm: _submitConfirmed,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PinStep extends StatefulWidget {
  const _PinStep({
    super.key,
    required this.busy,
    required this.confirming,
    required this.onCreate,
    required this.onConfirm,
  });

  final bool busy;
  final bool confirming;
  final PinCompletedCallback onCreate;
  final PinCompletedCallback onConfirm;

  @override
  State<_PinStep> createState() => _PinStepState();
}

class _PinStepState extends State<_PinStep> {
  final GlobalKey<ShuffledPinPadState> _padKey =
      GlobalKey<ShuffledPinPadState>();

  void resetPad() {
    _padKey.currentState?.reset();
  }

  @override
  Widget build(BuildContext context) {
    return ShuffledPinPad(
      key: _padKey,
      enabled: !widget.busy,
      onCompleted: widget.confirming ? widget.onConfirm : widget.onCreate,
    );
  }
}
