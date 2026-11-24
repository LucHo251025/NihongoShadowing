import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_application_1/features/auth/presentation/screens/register_screen.dart';
import 'package:flutter_application_1/features/auth/services/auth_service.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _auth = AuthService();
  bool _loading = false;
  bool _hidePassword = true;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    if (_loading || !_formKey.currentState!.validate()) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await _auth.signInWithEmail(email: _email.text, password: _password.text);
      if (mounted) Navigator.of(context).popUntil((route) => route.isFirst);
    } on FirebaseAuthException catch (e) {
      if (mounted) setState(() => _error = AuthService.getVietnameseError(e));
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Đăng nhập chưa thành công. Vui lòng thử lại.');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loginGoogle() async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await _auth.signInWithGoogle();
      if (mounted && _auth.currentUser != null) {
        Navigator.of(context).popUntil((route) => route.isFirst);
      }
    } on FirebaseAuthException catch (e) {
      if (mounted) setState(() => _error = AuthService.getVietnameseError(e));
    } catch (_) {
      if (mounted) {
        setState(() =>
            _error = 'Đăng nhập Google chưa thành công. Vui lòng thử lại.');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _forgotPassword() async {
    final email = _email.text.trim();
    if (!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(email)) {
      setState(() => _error = 'Nhập email hợp lệ vào ô Email trước.');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await _auth.sendPasswordResetEmail(email);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text(
              'Nếu email thuộc tài khoản hợp lệ, hướng dẫn đặt lại mật khẩu sẽ được gửi.'),
        ));
      }
    } on FirebaseAuthException catch (e) {
      if (mounted && e.code != 'user-not-found') {
        setState(() => _error = AuthService.getVietnameseError(e));
      } else if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text(
              'Nếu email thuộc tài khoản hợp lệ, hướng dẫn đặt lại mật khẩu sẽ được gửi.'),
        ));
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF7F8FC),
      body: LayoutBuilder(builder: (context, size) {
        final desktop = size.maxWidth >= 900;
        final form = Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: _buildForm(),
          ),
        );

        if (desktop) {
          return SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1400),
                child: Padding(
                  padding: const EdgeInsets.all(32),
                  child: Row(
                    children: [
                      Expanded(child: _hero()),
                      const SizedBox(width: 64),
                      Expanded(child: form),
                    ],
                  ),
                ),
              ),
            ),
          );
        }

        return SafeArea(
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              size.maxWidth >= 600 ? 40 : 20,
              20,
              size.maxWidth >= 600 ? 40 : 20,
              28,
            ),
            child: Column(
              children: [
                SizedBox(
                    height: size.maxWidth >= 600 ? 230 : 160, child: _hero()),
                const SizedBox(height: 24),
                form,
              ],
            ),
          ),
        );
      }),
    );
  }

  Widget _hero() => ClipRRect(
        borderRadius: BorderRadius.circular(28),
        child: Stack(
          fit: StackFit.expand,
          children: [
            Image.asset('assets/images/fuji_bg.png', fit: BoxFit.cover),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.bottomLeft,
                  end: Alignment.topRight,
                  colors: [Color(0xB0001020), Color(0x12001020)],
                ),
              ),
            ),
            const Padding(
              padding: EdgeInsets.all(28),
              child: Align(
                alignment: Alignment.topLeft,
                child: Text('IRASSHAI',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 2,
                    )),
              ),
            ),
          ],
        ),
      );

  Widget _buildForm() {
    const ink = Color(0xFF172033);
    const red = Color(0xFFC8102E);
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('Chào mừng trở lại',
              style: TextStyle(
                color: ink,
                fontSize: 30,
                fontWeight: FontWeight.w800,
              )),
          const SizedBox(height: 8),
          const Text('Đăng nhập để tiếp tục lộ trình học tiếng Nhật.',
              style: TextStyle(
                color: Color(0xFF64748B),
                fontSize: 15,
                height: 1.5,
              )),
          const SizedBox(height: 26),
          _label('Email'),
          const SizedBox(height: 7),
          TextFormField(
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.next,
            autofillHints: const [AutofillHints.username, AutofillHints.email],
            decoration: _decoration('name@example.com', Icons.email_outlined),
            validator: (value) => value == null ||
                    !RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$')
                        .hasMatch(value.trim())
                ? 'Nhập email đúng định dạng.'
                : null,
          ),
          const SizedBox(height: 16),
          _label('Mật khẩu'),
          const SizedBox(height: 7),
          TextFormField(
            controller: _password,
            obscureText: _hidePassword,
            textInputAction: TextInputAction.done,
            autofillHints: const [AutofillHints.password],
            onFieldSubmitted: (_) => _login(),
            decoration: _decoration(
              'Nhập mật khẩu',
              Icons.lock_outline,
              suffix: IconButton(
                tooltip: _hidePassword ? 'Hiện mật khẩu' : 'Ẩn mật khẩu',
                onPressed: () => setState(() => _hidePassword = !_hidePassword),
                icon: Icon(_hidePassword
                    ? Icons.visibility_outlined
                    : Icons.visibility_off_outlined),
              ),
            ),
            validator: (value) =>
                value == null || value.isEmpty ? 'Nhập mật khẩu.' : null,
          ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
                onPressed: _loading ? null : _forgotPassword,
                child: const Text('Quên mật khẩu?')),
          ),
          if (_error != null) _message(_error!),
          const SizedBox(height: 8),
          SizedBox(
            height: 54,
            child: FilledButton(
              onPressed: _loading ? null : _login,
              style: FilledButton.styleFrom(
                backgroundColor: red,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14)),
              ),
              child: _loading
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white))
                  : const Text('Đăng nhập',
                      style:
                          TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
            ),
          ),
          const SizedBox(height: 16),
          const Row(children: [
            Expanded(child: Divider()),
            Padding(
                padding: EdgeInsets.symmetric(horizontal: 12),
                child:
                    Text('hoặc', style: TextStyle(color: Color(0xFF64748B)))),
            Expanded(child: Divider()),
          ]),
          const SizedBox(height: 16),
          SizedBox(
            height: 52,
            child: OutlinedButton.icon(
              onPressed: _loading ? null : _loginGoogle,
              icon: const Icon(Icons.g_mobiledata, size: 28),
              label: const Text('Tiếp tục với Google'),
              style: OutlinedButton.styleFrom(
                foregroundColor: ink,
                backgroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14)),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Center(
            child: Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                const Text('Chưa có tài khoản? ',
                    style: TextStyle(color: Color(0xFF64748B))),
                TextButton(
                  onPressed: _loading
                      ? null
                      : () => Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) => const RegisterScreen()),
                          ),
                  child: const Text('Tạo tài khoản',
                      style:
                          TextStyle(color: red, fontWeight: FontWeight.w700)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _label(String value) => Text(value,
      style: const TextStyle(
        color: Color(0xFF172033),
        fontSize: 14,
        fontWeight: FontWeight.w700,
      ));

  InputDecoration _decoration(String hint, IconData icon, {Widget? suffix}) =>
      InputDecoration(
        hintText: hint,
        prefixIcon: Icon(icon),
        suffixIcon: suffix,
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: Color(0xFFE2E8F0))),
        enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: Color(0xFFE2E8F0))),
        focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: Color(0xFFC8102E), width: 1.5)),
      );

  Widget _message(String text) => Container(
        margin: const EdgeInsets.only(top: 8),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
            color: const Color(0xFFFFF1F2),
            borderRadius: BorderRadius.circular(12)),
        child: Text(text,
            style: const TextStyle(color: Color(0xFFB42318), height: 1.4)),
      );
}
