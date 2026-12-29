import 'package:flutter/material.dart';
import 'package:safe_keyboard_flutter/safe_keyboard_flutter.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _loginController = TextEditingController();

  late final _passwordController = SafeKeyboardEditingController(
    text: 'random',
    textEditingController: TextEditingController(),
    focusNode: FocusNode(),
    onSubmitted: () => setState(() => _isSubmitted = true),
  );

  final _pinController = SafeKeyboardEditingController(
    textEditingController: TextEditingController(),
    focusNode: FocusNode(),
  );

  bool _isSubmitted = false;
  int _pinLength = 0;

  @override
  void dispose() {
    _loginController.dispose();
    _passwordController.dispose();
    _pinController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Login')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            spacing: 16,
            children: [
              TextField(
                key: const Key('login'),
                controller: _loginController,
                keyboardType: TextInputType.emailAddress,
                autofillHints: const [AutofillHints.username],
                decoration: const InputDecoration(
                  labelText: 'Login (default keyboard)',
                  prefixIcon: Icon(Icons.account_circle_outlined),
                  border: OutlineInputBorder(),
                ),
              ),
              SafeKeyboardFlutter(
                controller: _passwordController,
                child: TextField(
                  key: const Key('password'),
                  controller: _passwordController.textEditingController,
                  focusNode: _passwordController.focusNode,
                  obscureText: _passwordController.isObscured,
                  autofillHints: const [AutofillHints.password],
                  decoration: InputDecoration(
                    labelText: 'Password',
                    prefixIcon: const Icon(Icons.lock_outline),
                    suffixIcon: IconButton(
                      icon: Icon(
                        _passwordController.isObscured
                            ? Icons.visibility_off
                            : Icons.visibility,
                      ),
                      onPressed: () => setState(
                        () => _passwordController.isObscured =
                            !_passwordController.isObscured,
                      ),
                    ),
                    border: const OutlineInputBorder(),
                  ),
                ),
              ),
              SafeKeyboardFlutter(
                controller: _pinController,
                child: TextField(
                  key: const Key('pin'),
                  controller: _pinController.textEditingController,
                  focusNode: _pinController.focusNode,
                  obscureText: true,
                  maxLength: 8,
                  onChanged: (dots) => setState(() => _pinLength = dots.length),
                  decoration: InputDecoration(
                    labelText: 'PIN, up to 8 characters',
                    helperText: 'Typed: $_pinLength',
                    prefixIcon: const Icon(Icons.lock_outline),
                    border: const OutlineInputBorder(),
                  ),
                ),
              ),
              if (_isSubmitted) const Text('Submitted'),
            ],
          ),
        ),
      ),
    );
  }
}
