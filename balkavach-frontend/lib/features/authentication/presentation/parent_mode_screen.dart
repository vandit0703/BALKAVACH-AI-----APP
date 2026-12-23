import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/errors/api_exception.dart';
import '../../../core/responsive/breakpoints.dart';
import '../../../core/routing/app_routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/validation/validators.dart';
import '../../../shared/widgets/app_card.dart';
import '../../../shared/widgets/app_text_field.dart';
import '../../../shared/widgets/buttons.dart';
import '../../../shared/widgets/parent_pin_errors.dart';
import '../../../shared/widgets/shuffled_pin_pad.dart';
import '../data/auth_repository.dart';
import 'session_controller.dart';

/// Parent sign-in used to leave child mode.
///
/// It asks for a parent's PIN or password, without an email address; the
/// server checks that the request comes from this child's session
/// and that the parent belongs to the child's family. Nothing here decides
/// access: on success the session controller swaps in the parent session and
/// the router follows; on any failure the child session stays as it was.
class ParentModeScreen extends ConsumerStatefulWidget {
  const ParentModeScreen({super.key});

  @override
  ConsumerState<ParentModeScreen> createState() => _ParentModeScreenState();
}

enum _ParentModeMethod { pin, password }

class _ParentModeScreenState extends ConsumerState<ParentModeScreen> {
  final _formKey = GlobalKey<FormState>();
  final _password = TextEditingController();
  _ParentModeMethod _method = _ParentModeMethod.pin;
  final _pinPad = GlobalKey<ShuffledPinPadState>();
  String _pin = '';
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  void _backToChild() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppRoutes.childHome);
    }
  }

  Future<void> _forgotPin() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(authRepositoryProvider).forgotParentPin();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppLocalizations.of(context).parentPinRecoverySent),
        ),
      );
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() => _error = describePinError(AppLocalizations.of(context), error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _submit() async {
    final l10n = AppLocalizations.of(context);
    setState(() => _error = null);
    if (!(_formKey.currentState?.validate() ?? false)) return;
    if (_method == _ParentModeMethod.pin && _pin.length != 6) {
      setState(() => _error = l10n.parentPinEnterSixDigits);
      return;
    }
    final incorrect = _method == _ParentModeMethod.pin
        ? l10n.parentPinIncorrect
        : l10n.authInvalidCredentials;
    setState(() => _busy = true);
    try {
      await ref
          .read(sessionControllerProvider.notifier)
          .enterParentMode(
            pin: _method == _ParentModeMethod.pin ? _pin : null,
            password: _method == _ParentModeMethod.password
                ? _password.text
                : null,
          );
      // The router leaves this screen when the parent session is adopted.
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _error = switch (error) {
          ForbiddenException(code: 'parent_authentication_failed') =>
            switch (error.attemptsRemaining) {
              final int left when left > 0 =>
                '$incorrect ${l10n.parentGateAttemptsLeft(left)}',
              _ => incorrect,
            },
          _ => describePinError(l10n, error),
        };
      });
      _pinPad.currentState?.reset();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final validators = Validators(l10n);

    return PopScope(
      canPop: !_busy,
      child: Scaffold(
        appBar: AppBar(
          leading: BackButton(
            key: const Key('parentGate.back'),
            onPressed: _busy ? null : _backToChild,
          ),
          title: Text(l10n.parentGateScreenTitle),
        ),
        body: ScrollablePage(
          maxWidth: ContentWidth.form,
          children: [
            Icon(
              Icons.lock_outline_rounded,
              size: 48,
              color: context.colors.primary,
              semanticLabel: l10n.parentGate,
            ),
            Text(l10n.parentGateScreenTitle, style: context.text.displaySmall),
            Text(
              l10n.parentGateScreenBody,
              style: context.text.bodyLarge?.copyWith(
                color: context.colors.onSurfaceVariant,
              ),
            ),
            AppCard(
              radius: AppRadius.hero,
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: AutofillGroup(
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: AppSpacing.md,
                    children: [
                      SegmentedButton<_ParentModeMethod>(
                        segments: [
                          ButtonSegment(
                            value: _ParentModeMethod.pin,
                            label: Text(l10n.parentPinLabel),
                          ),
                          ButtonSegment(
                            value: _ParentModeMethod.password,
                            label: Text(l10n.authPassword),
                          ),
                        ],
                        selected: {_method},
                        showSelectedIcon: false,
                        onSelectionChanged: _busy
                            ? null
                            : (selection) => setState(() {
                                _method = selection.first;
                                _pin = '';
                                _error = null;
                              }),
                      ),
                      if (_method == _ParentModeMethod.pin)
                        KeyedSubtree(
                          key: const Key('parentGate.pinPad'),
                          child: ShuffledPinPad(
                            key: _pinPad,
                            enabled: !_busy,
                            onCompleted: (pin) => setState(() => _pin = pin),
                            onReset: () => setState(() => _pin = ''),
                          ),
                        ),
                      if (_method == _ParentModeMethod.pin)
                        TextButton(
                          key: const Key('parentGate.forgotPin'),
                          onPressed: _busy ? null : _forgotPin,
                          child: Text(l10n.parentPinForgot),
                        ),
                      if (_method == _ParentModeMethod.password)
                        AppTextField(
                          fieldKey: const Key('parentGate.password'),
                          label: l10n.authPassword,
                          controller: _password,
                          validator: validators.loginPassword,
                          obscure: true,
                          showObscureToggle: true,
                          showPasswordLabel: l10n.authShowPassword,
                          hidePasswordLabel: l10n.authHidePassword,
                          textInputAction: TextInputAction.done,
                          autofillHints: const [AutofillHints.password],
                          maxLength: 128,
                          enabled: !_busy,
                          onFieldSubmitted: (_) => _busy ? null : _submit(),
                        ),
                      if (_error != null)
                        Semantics(
                          liveRegion: true,
                          child: Text(
                            _error!,
                            key: const Key('parentGate.error'),
                            style: context.text.bodyMedium?.copyWith(
                              color: context.colors.error,
                            ),
                          ),
                        ),
                      PrimaryButton(
                        key: const Key('parentGate.submit'),
                        label: l10n.parentGateContinue,
                        trailingIcon: Icons.arrow_forward_rounded,
                        loading: _busy,
                        onPressed: _submit,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            SecondaryButton(
              key: const Key('parentGate.stay'),
              label: l10n.parentGateBackToChild,
              icon: Icons.child_care_rounded,
              onPressed: _busy ? null : _backToChild,
            ),
          ],
        ),
      ),
    );
  }
}
