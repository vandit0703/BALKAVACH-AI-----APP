import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/errors/api_exception.dart';
import '../../../core/routing/app_routes.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/parent_pin_errors.dart';
import '../../../shared/widgets/shuffled_pin_pad.dart';
import '../data/auth_repository.dart';

class ParentPinResetScreen extends ConsumerStatefulWidget {
  const ParentPinResetScreen({super.key, required this.token});

  final String? token;

  @override
  ConsumerState<ParentPinResetScreen> createState() =>
      _ParentPinResetScreenState();
}

class _ParentPinResetScreenState
    extends ConsumerState<ParentPinResetScreen> {
  bool _validating = true;
  bool _tokenValid = false;
  bool _busy = false;
  bool _success = false;
  String? _createdPin;
  String? _error;

  @override
  void initState() {
    super.initState();
    _validate();
  }

  Future<void> _validate() async {
    final token = widget.token?.trim() ?? '';
    if (token.isEmpty) {
      // No message here: localizations are not readable during initState, so
      // build falls back to the "invalid link" text.
      setState(() => _validating = false);
      return;
    }
    try {
      await ref.read(authRepositoryProvider).validateParentPinResetToken(token);
      if (mounted) {
        setState(() {
          _validating = false;
          _tokenValid = true;
        });
      }
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _validating = false;
        _error = _describe(error);
      });
    }
  }

  String _describe(ApiException error) =>
      describePinError(AppLocalizations.of(context), error);

  Future<void> _confirm(String confirmation) async {
    if (_createdPin != confirmation) {
      setState(() {
        _createdPin = null;
        _error = AppLocalizations.of(context).parentPinMismatch;
      });
      return;
    }
    final token = widget.token?.trim() ?? '';
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(authRepositoryProvider).resetParentPin(
        token: token,
        pin: confirmation,
      );
      if (!mounted) return;
      setState(() {
        _busy = false;
        _success = true;
      });
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _createdPin = null; // start over: the confirm keypad is still full
        _error = _describe(error);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.parentPinResetTitle)),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: _success
                ? Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.check_circle_outline_rounded, size: 56),
                      const SizedBox(height: 16),
                      Text(l10n.parentPinResetDone),
                      const SizedBox(height: 24),
                      FilledButton(
                        onPressed: () => context.go(AppRoutes.parentAuth),
                        child: Text(l10n.parentPinResetToSignIn),
                      ),
                    ],
                  )
                : _validating
                    ? const CircularProgressIndicator()
                    : !_tokenValid
                        ? Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                _error ?? l10n.parentPinResetInvalid,
                                key: const Key('parentPinReset.error'),
                              ),
                              const SizedBox(height: 16),
                              TextButton(
                                onPressed: () => context.go(AppRoutes.childHome),
                                child: Text(l10n.videoBack),
                              ),
                            ],
                          )
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                _createdPin == null
                                    ? l10n.parentPinResetCreate
                                    : l10n.parentPinResetConfirm,
                                style: Theme.of(context).textTheme.headlineSmall,
                              ),
                              const SizedBox(height: 16),
                              if (_error != null)
                                Text(
                                  _error!,
                                  key: const Key('parentPinReset.error'),
                                  style: TextStyle(
                                    color: Theme.of(context).colorScheme.error,
                                  ),
                                ),
                              const SizedBox(height: 16),
                              ShuffledPinPad(
                                key: Key(_createdPin == null
                                    ? 'parentPinReset.create'
                                    : 'parentPinReset.confirm'),
                                enabled: !_busy,
                                onCompleted: (pin) {
                                  if (_createdPin == null) {
                                    setState(() {
                                      _createdPin = pin;
                                      _error = null;
                                    });
                                  } else {
                                    _confirm(pin);
                                  }
                                },
                              ),
                            ],
                          ),
          ),
        ),
      ),
    );
  }
}
