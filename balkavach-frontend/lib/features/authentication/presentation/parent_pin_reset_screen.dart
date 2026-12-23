import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/errors/api_exception.dart';
import '../../../core/routing/app_routes.dart';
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
      setState(() {
        _validating = false;
        _error = 'This PIN reset link is invalid or expired.';
      });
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
        _error = error.message;
      });
    }
  }

  Future<void> _confirm(String confirmation) async {
    if (_createdPin != confirmation) {
      setState(() {
        _createdPin = null;
        _error = 'PINs do not match. Try again.';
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
        _error = error.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Reset Parent PIN')),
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
                      const Text('Parent PIN reset successfully.'),
                      const SizedBox(height: 24),
                      FilledButton(
                        onPressed: () => context.go(AppRoutes.parentAuth),
                        child: const Text('Continue to sign in'),
                      ),
                    ],
                  )
                : _validating
                    ? const CircularProgressIndicator()
                    : !_tokenValid
                        ? Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(_error!, key: const Key('parentPinReset.error')),
                              const SizedBox(height: 16),
                              TextButton(
                                onPressed: () => context.go(AppRoutes.childHome),
                                child: const Text('Back'),
                              ),
                            ],
                          )
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                _createdPin == null
                                    ? 'Create new Parent PIN'
                                    : 'Confirm new Parent PIN',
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
