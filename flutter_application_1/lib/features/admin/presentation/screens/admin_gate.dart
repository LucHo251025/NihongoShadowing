import 'package:flutter/material.dart';
import 'package:flutter_application_1/features/admin/presentation/screens/admin_shell_screen.dart';
import 'package:flutter_application_1/features/admin/presentation/widgets/admin_ui.dart';
import 'package:flutter_application_1/features/admin/services/admin_api_service.dart';
import 'package:flutter_application_1/features/auth/presentation/screens/login_screen.dart';
import 'package:flutter_application_1/features/auth/services/auth_service.dart';

/// Opens the admin pages only for an account that the server accepts.
class AdminGate extends StatefulWidget {
  const AdminGate({super.key, this.account, this.checkAccess, this.child});

  /// The signed-in user's id, or null while signed out.
  final Stream<String?>? account;
  final Future<void> Function()? checkAccess;
  final Widget? child;

  @override
  State<AdminGate> createState() => _AdminGateState();
}

class _AdminGateState extends State<AdminGate> {
  late final _account = widget.account ??
      AuthService().authStateChanges.map((user) => user?.uid).distinct();
  String? _checkedAccount;
  Future<void>? _access;

  Future<void> _check() =>
      widget.checkAccess?.call() ?? AdminApiService().fetchOverview();

  void _signIn() => Navigator.of(context)
      .push(MaterialPageRoute<void>(builder: (_) => const LoginScreen()));

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<String?>(
      stream: _account,
      builder: (context, account) {
        if (account.connectionState == ConnectionState.waiting) {
          return const _GateMessage(loading: true);
        }
        final uid = account.data;
        if (uid == null) {
          _checkedAccount = null;
          return _GateMessage(
            title: 'Đăng nhập để vào trang quản trị',
            detail: 'Chỉ tài khoản được cấp quyền mới vào được trang này.',
            action: 'Đăng nhập',
            onPressed: _signIn,
          );
        }
        if (_checkedAccount != uid) {
          _checkedAccount = uid;
          _access = _check();
        }
        return FutureBuilder<void>(
          key: ValueKey(uid),
          future: _access,
          builder: (context, access) {
            if (access.connectionState != ConnectionState.done) {
              return const _GateMessage(loading: true);
            }
            final error = access.error;
            if (error == null) return widget.child ?? const AdminShellScreen();
            if (error is AdminApiException &&
                (error.statusCode == 401 || error.statusCode == 403)) {
              return _GateMessage(
                title: 'Bạn không có quyền quản trị',
                detail: 'Hãy đăng nhập bằng tài khoản được cấp quyền.',
                action: 'Dùng tài khoản khác',
                onPressed: _signIn,
              );
            }
            return _GateMessage(
              title: 'Chưa kết nối được máy chủ',
              detail: 'Hãy kiểm tra máy chủ rồi thử lại.',
              action: 'Thử lại',
              onPressed: () => setState(() {
                _access = _check();
              }),
            );
          },
        );
      },
    );
  }
}

class _GateMessage extends StatelessWidget {
  const _GateMessage({
    this.loading = false,
    this.title = '',
    this.detail = '',
    this.action = '',
    this.onPressed,
  });

  final bool loading;
  final String title;
  final String detail;
  final String action;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AdminPalette.scaffold,
      body: Center(
        child: loading
            ? const CircularProgressIndicator(
                color: AdminPalette.sidebarSelectedForeground)
            : SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: AdminSurface(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.lock_outline_rounded,
                            color: AdminPalette.sidebarSelectedForeground,
                            size: 40),
                        const SizedBox(height: 16),
                        Text(
                          title,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: AdminPalette.textPrimary,
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          detail,
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: AdminPalette.textMuted),
                        ),
                        const SizedBox(height: 20),
                        FilledButton(onPressed: onPressed, child: Text(action)),
                      ],
                    ),
                  ),
                ),
              ),
      ),
    );
  }
}
