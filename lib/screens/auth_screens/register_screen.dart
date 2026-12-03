import 'package:mpos/utils/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:mpos/utils/custom_snackbar.dart';
import 'package:mpos/main_widget/main_button.dart';
import 'package:mpos/provider/auth_provider/auth_provider.dart';
import 'package:mpos/utils/app_back_scope.dart';
import 'package:provider/provider.dart';

import '../../model/user_model.dart';

class NovaCreateAccountScreen extends StatefulWidget {
  const NovaCreateAccountScreen({super.key});

  @override
  State<NovaCreateAccountScreen> createState() =>
      _NovaCreateAccountScreenState();
}

class _NovaCreateAccountScreenState extends State<NovaCreateAccountScreen> {
  final _formKey = GlobalKey<FormState>();
  final TextEditingController _ownerController = TextEditingController();
  final TextEditingController _mobileController = TextEditingController();
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  final TextEditingController _confirmPasswordController = TextEditingController();

  bool _obscurePassword = true;
  bool _obscureConfirmPassword = true;

  @override
  void dispose() {
    _ownerController.dispose();
    _mobileController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  Future<void> _register() async {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    if (_formKey.currentState!.validate()) {
      try {
        final user = UserModel(
          name: _ownerController.text.trim(),
          phone: _mobileController.text.trim(),
          email: _emailController.text.trim(),
          password: _passwordController.text.trim(),
          roleId: AuthProvider.cashierRoleId,
          roleName: 'Cashier',
        );
        await authProvider.createAccount(user);
        if (!mounted) return;
        CustomSnackBar.success(context, context.tr('account_ready'));
        context.go('/login');
      } catch (e) {
        if (!mounted) return;
        String message = e.toString();
        if (message.startsWith('Exception: ')) {
          message = message.replaceFirst('Exception: ', '');
        }
        CustomSnackBar.error(context, message);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme;

    InputDecoration buildInput(String hint, IconData icon,
        {Widget? suffix}) {
      return InputDecoration(
        hintText: hint,
        hintStyle: TextStyle(color: color.onSurface.withValues(alpha: 0.4)),
        prefixIcon: Icon(icon, color: color.primary),
        suffixIcon: suffix,
        filled: true,
        fillColor: color.surface,
        contentPadding:
        const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(6),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(6),
          borderSide: BorderSide(color: color.outline.withValues(alpha: 0.3)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(6),
          borderSide: BorderSide(color: color.primary, width: 1.5),
        ),
      );
    }

    return AppBackScope(
      fallbackRoute: '/login',
      child: Scaffold(
      appBar: AppBar(
        title:  Column(
          children: [
            SizedBox(height: 8),
            Center(
              child: Text(
                context.tr('create_account'),
                style: TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.bold,
                  color: color.onSurface,
                ),
              ),
            ),

            const SizedBox(height: 6),

          ],
        ),
        centerTitle: true,
        automaticallyImplyLeading: false,
      ),
      backgroundColor: color.surface,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: color.primary.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: color.primary.withValues(alpha: 0.3),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.badge_outlined,
                          size: 14,
                          color: color.primary,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          context.tr('cashier_account'),
                          style: TextStyle(
                            fontSize: 12,
                            color: color.primary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: 18),

                Text(context.tr('full_name').toUpperCase(),
                    style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: color.onSurface.withValues(alpha: 0.6))),

                const SizedBox(height: 8),

                TextFormField(
                  controller: _ownerController,
                  decoration:
                  buildInput("e.g. Alex Mercer", Icons.person),
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return context.tr('enter_full_name');
                    }
                    return null;
                  },
                ),

                const SizedBox(height: 18),

                Text(context.tr('mobile_number').toUpperCase(),
                    style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: color.onSurface.withValues(alpha: 0.6))),

                const SizedBox(height: 8),

                TextFormField(
                  controller: _mobileController,
                  keyboardType: TextInputType.phone,
                  decoration:
                  buildInput("e.g. 0712345678", Icons.phone_android),
                  validator: (value) {
                    if (value == null || value.trim().length < 9) {
                      return context.tr('enter_valid_mobile');
                    }
                    return null;
                  },
                ),

                const SizedBox(height: 18),

                // ================= EMAIL =================
                Text(context.tr('email_address').toUpperCase(),
                    style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: color.onSurface.withValues(alpha: 0.6))),

                const SizedBox(height: 8),

                TextFormField(
                  controller: _emailController,
                  keyboardType: TextInputType.emailAddress,
                  decoration:
                  buildInput("e.g. cashier@store.com", Icons.email_outlined),
                  validator: (value) {
                    if (value == null || !value.contains('@')) {
                      return context.tr('enter_valid_email');
                    }
                    return null;
                  },
                ),

                const SizedBox(height: 18),

                // ================= PASSWORD =================
                Text(context.tr('terminal_password').toUpperCase(),
                    style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: color.onSurface.withValues(alpha: 0.6))),

                const SizedBox(height: 8),

                TextFormField(
                  controller: _passwordController,
                  obscureText: _obscurePassword,
                  decoration: buildInput(
                    "••••••••",
                    Icons.lock_outline,
                    suffix: IconButton(
                      icon: Icon(
                        _obscurePassword
                            ? Icons.visibility_off
                            : Icons.visibility,
                        color: color.primary,
                      ),
                      onPressed: () {
                        setState(() {
                          _obscurePassword = !_obscurePassword;
                        });
                      },
                    ),
                  ),
                  validator: (value) {
                    if (value == null || value.length < 6) {
                      return context.tr('use_6_chars');
                    }
                    return null;
                  },
                ),

                const SizedBox(height: 18),

                // ================= CONFIRM PASSWORD =================
                Text(context.tr('confirm_password').toUpperCase(),
                    style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: color.onSurface.withValues(alpha: 0.6))),

                const SizedBox(height: 8),

                TextFormField(
                  controller: _confirmPasswordController,
                  obscureText: _obscureConfirmPassword,
                  decoration: buildInput(
                    context.tr('confirm_password'),
                    Icons.lock_outline,
                    suffix: IconButton(
                      icon: Icon(
                        _obscureConfirmPassword
                            ? Icons.visibility_off
                            : Icons.visibility,
                        color: color.primary,
                      ),
                      onPressed: () {
                        setState(() {
                          _obscureConfirmPassword =
                          !_obscureConfirmPassword;
                        });
                      },
                    ),
                  ),
                  validator: (value) {
                    if (value != _passwordController.text) {
                      return context.tr('passwords_dont_match');
                    }
                    return null;
                  },
                ),

                const SizedBox(height: 28),

              ],
            ),
          ),
        ),
      ),
      bottomNavigationBar: Padding(padding:const EdgeInsetsDirectional.all(12) ,child: 
      Column(
        mainAxisSize:MainAxisSize.min,
        children: [
          Consumer<AuthProvider>(
              builder: (context, authProvider, child) => MainButton(
                  text: context.tr('create_account'),
                  onPressed: authProvider.isLoading ? null : _register,
                  isLoading: authProvider.isLoading)),

          const SizedBox(height: 20),

          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                context.tr('already_registered'),
                style: TextStyle(
                    color: color.onSurface.withValues(alpha: 0.6)),
              ),
              GestureDetector(
                onTap: () {
                  context.go('/login');
                },
                child: Text(
                  context.tr('login'),
                  style: TextStyle(
                    color: color.primary,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              )
            ],
          )
        ],
      )
      ),
      ),
    );
  }
}
