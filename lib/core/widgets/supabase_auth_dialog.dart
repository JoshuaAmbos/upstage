import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../providers/auth_provider.dart';
import '../services/sync_service.dart';
import '../theme/hud_colors.dart';

class SupabaseAuthKeys {
  static const Key emailFieldKey = Key('supabase_auth_email_field');
  static const Key passwordFieldKey = Key('supabase_auth_password_field');
  static const Key forgotPasswordButtonKey =
      Key('supabase_auth_forgot_password_button');
  static const Key backToSignInButtonKey =
      Key('supabase_auth_back_to_sign_in_button');
  static const Key submitButtonKey = Key('supabase_auth_submit_button');
  static const Key newPasswordFieldKey = Key('supabase_update_password_field');
  static const Key confirmNewPasswordFieldKey =
      Key('supabase_update_confirm_password_field');
  static const Key updatePasswordSubmitKey =
      Key('supabase_update_password_submit');
}

/// Shows a modal bottom sheet for either linking an email/password to the
/// current anonymous Supabase user (`isLinking: true`) or signing into an
/// existing Supabase account (`isLinking: false`).
Future<void> showSupabaseAuthDialog(
  BuildContext context,
  WidgetRef ref, {
  required bool isLinking,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _SupabaseAuthSheet(
      parentContext: context,
      ref: ref,
      isLinking: isLinking,
    ),
  );
}

/// Shows a modal bottom sheet allowing a user who opened a Supabase password
/// recovery link to set a new password in-app.
Future<void> showUpdatePasswordDialog(
  BuildContext context,
  WidgetRef ref,
) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _UpdatePasswordSheet(
      parentContext: context,
      ref: ref,
    ),
  );
}

class _SupabaseAuthSheet extends StatefulWidget {
  final BuildContext parentContext;
  final WidgetRef ref;
  final bool isLinking;

  const _SupabaseAuthSheet({
    required this.parentContext,
    required this.ref,
    required this.isLinking,
  });

  @override
  State<_SupabaseAuthSheet> createState() => _SupabaseAuthSheetState();
}

class _SupabaseAuthSheetState extends State<_SupabaseAuthSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _emailController;
  late final TextEditingController _passwordController;
  late final TextEditingController _confirmPasswordController;
  bool _obscurePassword = true;
  bool _obscureConfirmPassword = true;
  bool _isForgotPasswordMode = false;
  bool _resetEmailSent = false;
  String? _resetEmailTarget;
  bool _isSubmitting = false;
  String? _serverError;

  @override
  void initState() {
    super.initState();
    _emailController = TextEditingController();
    _passwordController = TextEditingController();
    _confirmPasswordController = TextEditingController();
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  void _setForgotPasswordMode(bool enabled) {
    if (_isSubmitting) return;
    HapticFeedback.selectionClick();
    setState(() {
      _isForgotPasswordMode = enabled;
      _resetEmailSent = false;
      _resetEmailTarget = null;
      _serverError = null;
    });
  }

  Future<void> _submit() async {
    if (_isSubmitting) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;

    HapticFeedback.selectionClick();
    FocusScope.of(context).unfocus();

    final email = _emailController.text.trim();
    final password = _passwordController.text;

    setState(() {
      _isSubmitting = true;
      _serverError = null;
    });

    try {
      final auth = widget.ref.read(authControllerProvider);
      if (_isForgotPasswordMode) {
        await auth.sendPasswordResetEmail(email: email);
        if (!mounted) return;
        setState(() {
          _isSubmitting = false;
          _resetEmailSent = true;
          _resetEmailTarget = email;
        });
        return;
      }

      if (widget.isLinking) {
        await auth.linkEmailAndPassword(email: email, password: password);
        await widget.ref.read(syncServiceProvider).syncAll();
      } else {
        await auth.signInWithEmailAndPassword(email: email, password: password);
        await widget.ref.read(syncServiceProvider).syncAll();
      }
      if (mounted) {
        Navigator.of(context).pop();
      }
      if (widget.parentContext.mounted) {
        ScaffoldMessenger.of(widget.parentContext).showSnackBar(
          SnackBar(
            content: Text(
              widget.isLinking
                  ? 'Account linked. Check your email to confirm.'
                  : 'Signed in as $email.',
            ),
          ),
        );
      }
    } on AuthException catch (e) {
      if (!mounted) return;
      setState(() {
        _serverError = e.message;
        _isSubmitting = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _serverError = 'Unable to reach Supabase right now. Please try again.';
        _isSubmitting = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    final IconData headerIcon;
    final String headerTitle;
    final String headerSubtitle;
    if (_isForgotPasswordMode) {
      headerIcon = Icons.lock_reset_rounded;
      headerTitle = 'Reset Password';
      headerSubtitle =
          'Enter your account email and we\'ll send you a password reset link.';
    } else if (widget.isLinking) {
      headerIcon = Icons.verified_user_outlined;
      headerTitle = 'Link Email & Password';
      headerSubtitle =
          'Back up your speech profiles and rehearsal logs across devices.';
    } else {
      headerIcon = Icons.login_rounded;
      headerTitle = 'Sign In to Upstage';
      headerSubtitle =
          'Restore your saved speech profiles and rehearsal history.';
    }

    return _AuthSheetContainer(
      formKey: _formKey,
      icon: headerIcon,
      title: headerTitle,
      subtitle: headerSubtitle,
      isSubmitting: _isSubmitting,
      children: [
        if (!widget.isLinking && !_isForgotPasswordMode) ...[
          const SizedBox(height: 16),
          _AuthBanner(
            icon: Icons.info_outline_rounded,
            accent: colors.brandPrimary,
            background: colors.surfaceLevel1,
            border: colors.inputBorder,
            textColor: colors.textSecondary,
            text:
                'Signing in to an existing account replaces local guest data on this device.',
          ),
        ],
        const SizedBox(height: 20),
        _AuthFieldLabel('EMAIL ADDRESS'),
        const SizedBox(height: 6),
        TextFormField(
          key: SupabaseAuthKeys.emailFieldKey,
          controller: _emailController,
          enabled: !_isSubmitting,
          keyboardType: TextInputType.emailAddress,
          textInputAction: _isForgotPasswordMode
              ? TextInputAction.done
              : TextInputAction.next,
          autofillHints: const [AutofillHints.email],
          decoration: InputDecoration(
            hintText: 'you@example.com',
            prefixIcon: Icon(
              Icons.email_outlined,
              size: 20,
              color: colors.textMuted,
            ),
          ),
          validator: (value) {
            final trimmed = value?.trim() ?? '';
            if (trimmed.isEmpty ||
                !trimmed.contains('@') ||
                !trimmed.contains('.')) {
              return 'Enter a valid email address.';
            }
            return null;
          },
          onFieldSubmitted: (_) {
            if (_isForgotPasswordMode) _submit();
          },
        ),
        if (!_isForgotPasswordMode) ...[
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _AuthFieldLabel('PASSWORD'),
              if (!widget.isLinking)
                TextButton(
                  key: SupabaseAuthKeys.forgotPasswordButtonKey,
                  onPressed:
                      _isSubmitting ? null : () => _setForgotPasswordMode(true),
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 2,
                    ),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: Text(
                    'Forgot password?',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: colors.brandPrimary,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          _AuthPasswordField(
            fieldKey: SupabaseAuthKeys.passwordFieldKey,
            controller: _passwordController,
            enabled: !_isSubmitting,
            obscure: _obscurePassword,
            hintText: 'At least 6 characters',
            textInputAction:
                widget.isLinking ? TextInputAction.next : TextInputAction.done,
            autofillHint: widget.isLinking
                ? AutofillHints.newPassword
                : AutofillHints.password,
            onToggleObscure: () =>
                setState(() => _obscurePassword = !_obscurePassword),
            validator: (value) {
              if ((value ?? '').length < 6) {
                return 'Password must be at least 6 characters.';
              }
              return null;
            },
            onSubmitted: (_) {
              if (!widget.isLinking) _submit();
            },
          ),
        ],
        if (!_isForgotPasswordMode && widget.isLinking) ...[
          const SizedBox(height: 16),
          _AuthFieldLabel('CONFIRM PASSWORD'),
          const SizedBox(height: 6),
          _AuthPasswordField(
            controller: _confirmPasswordController,
            enabled: !_isSubmitting,
            obscure: _obscureConfirmPassword,
            hintText: 'Re-enter your password',
            textInputAction: TextInputAction.done,
            autofillHint: AutofillHints.newPassword,
            onToggleObscure: () => setState(
              () => _obscureConfirmPassword = !_obscureConfirmPassword,
            ),
            validator: (value) {
              if (value != _passwordController.text) {
                return 'Passwords do not match.';
              }
              return null;
            },
            onSubmitted: (_) => _submit(),
          ),
        ],
        if (_isForgotPasswordMode && _resetEmailSent) ...[
          const SizedBox(height: 16),
          _AuthBanner(
            icon: Icons.mark_email_read_outlined,
            accent: colors.paceTarget,
            background: colors.paceTarget.withValues(alpha: 0.12),
            border: colors.paceTarget.withValues(alpha: 0.4),
            textColor: colors.textPrimary,
            text:
                'Reset link sent to ${_resetEmailTarget ?? _emailController.text.trim()}. Open the link on this device to set a new password.',
          ),
        ],
        if (_serverError != null) ...[
          const SizedBox(height: 16),
          _AuthBanner(
            icon: Icons.error_outline_rounded,
            accent: colors.paceRush,
            background: colors.paceRush.withValues(alpha: 0.12),
            border: colors.paceRush.withValues(alpha: 0.4),
            textColor: colors.paceRush,
            text: _serverError!,
          ),
        ],
        const SizedBox(height: 22),
        _AuthSubmitButton(
          buttonKey: SupabaseAuthKeys.submitButtonKey,
          isSubmitting: _isSubmitting,
          onPressed: _submit,
          label: _isForgotPasswordMode
              ? (_resetEmailSent ? 'Resend Reset Link' : 'Send Reset Link')
              : (widget.isLinking ? 'Link Account' : 'Sign In'),
        ),
        if (_isForgotPasswordMode) ...[
          const SizedBox(height: 10),
          Center(
            child: TextButton(
              key: SupabaseAuthKeys.backToSignInButtonKey,
              onPressed:
                  _isSubmitting ? null : () => _setForgotPasswordMode(false),
              child: const Text('Back to Sign In'),
            ),
          ),
        ],
        if (!_isForgotPasswordMode && widget.isLinking) ...[
          const SizedBox(height: 10),
          Center(
            child: Text(
              'A confirmation link will be sent to verify your email.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12,
                color: colors.textMuted,
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _UpdatePasswordSheet extends StatefulWidget {
  final BuildContext parentContext;
  final WidgetRef ref;

  const _UpdatePasswordSheet({
    required this.parentContext,
    required this.ref,
  });

  @override
  State<_UpdatePasswordSheet> createState() => _UpdatePasswordSheetState();
}

class _UpdatePasswordSheetState extends State<_UpdatePasswordSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _passwordController;
  late final TextEditingController _confirmPasswordController;
  bool _obscurePassword = true;
  bool _obscureConfirmPassword = true;
  bool _isSubmitting = false;
  String? _serverError;

  @override
  void initState() {
    super.initState();
    _passwordController = TextEditingController();
    _confirmPasswordController = TextEditingController();
  }

  @override
  void dispose() {
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_isSubmitting) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;

    HapticFeedback.selectionClick();
    FocusScope.of(context).unfocus();

    setState(() {
      _isSubmitting = true;
      _serverError = null;
    });

    try {
      await widget.ref
          .read(authControllerProvider)
          .updatePassword(newPassword: _passwordController.text);
      await widget.ref.read(syncServiceProvider).syncAll();
      if (mounted) {
        Navigator.of(context).pop();
      }
      if (widget.parentContext.mounted) {
        ScaffoldMessenger.of(widget.parentContext).showSnackBar(
          const SnackBar(content: Text('Password updated.')),
        );
      }
    } on AuthException catch (e) {
      if (!mounted) return;
      setState(() {
        _serverError = e.message;
        _isSubmitting = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _serverError = 'Unable to update password right now. Please try again.';
        _isSubmitting = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return _AuthSheetContainer(
      formKey: _formKey,
      icon: Icons.lock_reset_rounded,
      title: 'Set New Password',
      subtitle: 'Choose a new password for your Upstage account.',
      isSubmitting: _isSubmitting,
      children: [
        const SizedBox(height: 20),
        _AuthFieldLabel('NEW PASSWORD'),
        const SizedBox(height: 6),
        _AuthPasswordField(
          fieldKey: SupabaseAuthKeys.newPasswordFieldKey,
          controller: _passwordController,
          enabled: !_isSubmitting,
          obscure: _obscurePassword,
          hintText: 'At least 6 characters',
          textInputAction: TextInputAction.next,
          autofillHint: AutofillHints.newPassword,
          onToggleObscure: () =>
              setState(() => _obscurePassword = !_obscurePassword),
          validator: (value) {
            if ((value ?? '').length < 6) {
              return 'Password must be at least 6 characters.';
            }
            return null;
          },
        ),
        const SizedBox(height: 16),
        _AuthFieldLabel('CONFIRM NEW PASSWORD'),
        const SizedBox(height: 6),
        _AuthPasswordField(
          fieldKey: SupabaseAuthKeys.confirmNewPasswordFieldKey,
          controller: _confirmPasswordController,
          enabled: !_isSubmitting,
          obscure: _obscureConfirmPassword,
          hintText: 'Re-enter your new password',
          textInputAction: TextInputAction.done,
          autofillHint: AutofillHints.newPassword,
          onToggleObscure: () => setState(
            () => _obscureConfirmPassword = !_obscureConfirmPassword,
          ),
          validator: (value) {
            if (value != _passwordController.text) {
              return 'Passwords do not match.';
            }
            return null;
          },
          onSubmitted: (_) => _submit(),
        ),
        if (_serverError != null) ...[
          const SizedBox(height: 16),
          _AuthBanner(
            icon: Icons.error_outline_rounded,
            accent: colors.paceRush,
            background: colors.paceRush.withValues(alpha: 0.12),
            border: colors.paceRush.withValues(alpha: 0.4),
            textColor: colors.paceRush,
            text: _serverError!,
          ),
        ],
        const SizedBox(height: 22),
        _AuthSubmitButton(
          buttonKey: SupabaseAuthKeys.updatePasswordSubmitKey,
          isSubmitting: _isSubmitting,
          onPressed: _submit,
          label: 'Update Password',
        ),
      ],
    );
  }
}

class _AuthSheetContainer extends StatelessWidget {
  final GlobalKey<FormState> formKey;
  final IconData icon;
  final String title;
  final String subtitle;
  final bool isSubmitting;
  final List<Widget> children;

  const _AuthSheetContainer({
    required this.formKey,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.isSubmitting,
    required this.children,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return Container(
      decoration: BoxDecoration(
        color: colors.surfaceLevel0,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        border: Border(
          top: BorderSide(color: colors.inputBorder.withValues(alpha: 0.6)),
        ),
      ),
      padding: EdgeInsets.fromLTRB(24, 12, 24, 24 + bottomInset),
      child: SingleChildScrollView(
        child: Form(
          key: formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: colors.inputBorder,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: colors.brandPrimary.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(icon, color: colors.brandPrimary, size: 22),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.3,
                            color: colors.textHeading,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          subtitle,
                          style: TextStyle(
                            fontSize: 13,
                            height: 1.35,
                            color: colors.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: isSubmitting
                        ? null
                        : () => Navigator.of(context).pop(),
                    icon: Icon(Icons.close_rounded, color: colors.textMuted),
                    tooltip: 'Close',
                  ),
                ],
              ),
              ...children,
            ],
          ),
        ),
      ),
    );
  }
}

class _AuthFieldLabel extends StatelessWidget {
  final String text;

  const _AuthFieldLabel(this.text);

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.8,
        color: context.colors.textMuted,
      ),
    );
  }
}

class _AuthPasswordField extends StatelessWidget {
  final Key? fieldKey;
  final TextEditingController controller;
  final bool enabled;
  final bool obscure;
  final String hintText;
  final TextInputAction textInputAction;
  final String autofillHint;
  final VoidCallback onToggleObscure;
  final FormFieldValidator<String> validator;
  final ValueChanged<String>? onSubmitted;

  const _AuthPasswordField({
    this.fieldKey,
    required this.controller,
    required this.enabled,
    required this.obscure,
    required this.hintText,
    required this.textInputAction,
    required this.autofillHint,
    required this.onToggleObscure,
    required this.validator,
    this.onSubmitted,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return TextFormField(
      key: fieldKey,
      controller: controller,
      enabled: enabled,
      obscureText: obscure,
      textInputAction: textInputAction,
      autofillHints: [autofillHint],
      decoration: InputDecoration(
        hintText: hintText,
        prefixIcon: Icon(
          Icons.lock_outline_rounded,
          size: 20,
          color: colors.textMuted,
        ),
        suffixIcon: IconButton(
          onPressed: onToggleObscure,
          icon: Icon(
            obscure
                ? Icons.visibility_outlined
                : Icons.visibility_off_outlined,
            size: 20,
            color: colors.textMuted,
          ),
          tooltip: obscure ? 'Show password' : 'Hide password',
        ),
      ),
      validator: validator,
      onFieldSubmitted: onSubmitted,
    );
  }
}

class _AuthBanner extends StatelessWidget {
  final IconData icon;
  final Color accent;
  final Color background;
  final Color border;
  final Color textColor;
  final String text;

  const _AuthBanner({
    required this.icon,
    required this.accent,
    required this.background,
    required this.border,
    required this.textColor,
    required this.text,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: accent),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 12.5,
                height: 1.35,
                color: textColor,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AuthSubmitButton extends StatelessWidget {
  final Key buttonKey;
  final bool isSubmitting;
  final VoidCallback onPressed;
  final String label;

  const _AuthSubmitButton({
    required this.buttonKey,
    required this.isSubmitting,
    required this.onPressed,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 50,
      child: ElevatedButton(
        key: buttonKey,
        onPressed: isSubmitting ? null : onPressed,
        child: isSubmitting
            ? const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2.2,
                  color: Colors.white,
                ),
              )
            : Text(label),
      ),
    );
  }
}
