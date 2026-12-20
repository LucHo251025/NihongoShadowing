import 'package:flutter/material.dart';
import 'package:flutter_application_1/core/widgets/kagego_logo.dart';
import 'package:flutter_application_1/features/auth/presentation/screens/login_screen.dart';

class OnboardingWelcomeScreen extends StatelessWidget {
  const OnboardingWelcomeScreen({super.key});

  static const _red = Color(0xFFC8102E);
  static const _ink = Color(0xFF172033);
  static const _muted = Color(0xFF64748B);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF7F8FC),
      body: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth >= 1000) {
            return _buildDesktop(context, constraints);
          }
          return _buildCompact(context, constraints.maxWidth);
        },
      ),
    );
  }

  Widget _buildDesktop(BuildContext context, BoxConstraints constraints) {
    return SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1480),
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Row(
              children: [
                Expanded(
                  flex: 9,
                  child: SizedBox(
                    height: constraints.maxHeight - 64,
                    child: _buildHero(),
                  ),
                ),
                const SizedBox(width: 64),
                Expanded(
                  flex: 10,
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 620),
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.symmetric(vertical: 24),
                        child: _buildContent(context, desktop: true),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCompact(BuildContext context, double width) {
    final isTablet = width >= 600;
    return SafeArea(
      bottom: false,
      child: SingleChildScrollView(
        child: Column(
          children: [
            SizedBox(height: isTablet ? 300 : 220, child: _buildHero()),
            Padding(
              padding: EdgeInsets.fromLTRB(
                isTablet ? 40 : 22,
                isTablet ? 36 : 28,
                isTablet ? 40 : 22,
                28,
              ),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 680),
                  child: _buildContent(context, desktop: false),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHero() {
    return ClipRRect(
      borderRadius: BorderRadius.circular(28),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Image.asset('assets/images/fuji_bg.png', fit: BoxFit.cover),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0x220B1830), Color(0xAA0B1830)],
              ),
            ),
          ),
          const Padding(
            padding: EdgeInsets.all(32),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    KageGoLogo(size: 32),
                    SizedBox(width: 10),
                    Text(
                      'IRASSHAI',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 2.2,
                      ),
                    ),
                  ],
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'KAGEGO',
                      style: TextStyle(
                        color: Colors.white70,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 2,
                      ),
                    ),
                    SizedBox(height: 12),
                    Text(
                      'Học tiếng Nhật\ntheo cách của bạn.',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 34,
                        height: 1.16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildContent(BuildContext context, {required bool desktop}) {
    return Column(
      crossAxisAlignment:
          desktop ? CrossAxisAlignment.start : CrossAxisAlignment.center,
      children: [
        Text(
          'Chinh phục tiếng Nhật',
          textAlign: desktop ? TextAlign.left : TextAlign.center,
          style: TextStyle(
            color: _ink,
            fontSize: desktop ? 40 : 30,
            height: 1.15,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.8,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'thật dễ dàng',
          textAlign: desktop ? TextAlign.left : TextAlign.center,
          style: TextStyle(
            color: _red,
            fontSize: desktop ? 40 : 30,
            height: 1.15,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.8,
          ),
        ),
        const SizedBox(height: 16),
        Text(
          'Bắt đầu hành trình ngôn ngữ của bạn với phương pháp học hiện đại và lộ trình rõ ràng.',
          textAlign: desktop ? TextAlign.left : TextAlign.center,
          style: const TextStyle(color: _muted, fontSize: 16, height: 1.6),
        ),
        const SizedBox(height: 28),
        _featureCard(
          icon: Icons.auto_awesome_rounded,
          title: 'Phương pháp SRS',
          subtitle: 'Ghi nhớ từ vựng hiệu quả qua lặp lại ngắt quãng.',
        ),
        const SizedBox(height: 12),
        _featureCard(
          icon: Icons.route_rounded,
          title: 'Lộ trình JLPT',
          subtitle: 'Học theo cấp độ từ N5 đến N1, từng bước rõ ràng.',
        ),
        const SizedBox(height: 28),
        SizedBox(
          width: double.infinity,
          height: 56,
          child: ElevatedButton.icon(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const LoginScreen()),
            ),
            icon: const Icon(Icons.arrow_forward_rounded),
            label: const Text('Bắt đầu ngay'),
            style: ElevatedButton.styleFrom(
              backgroundColor: _red,
              foregroundColor: Colors.white,
              elevation: 0,
              textStyle:
                  const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Center(
          child: TextButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const LoginScreen()),
            ),
            child: const Text.rich(
              TextSpan(
                style: TextStyle(color: _muted, fontSize: 14),
                children: [
                  TextSpan(text: 'Bạn đã có tài khoản? '),
                  TextSpan(
                    text: 'Đăng nhập',
                    style: TextStyle(
                      color: _red,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _featureCard({
    required IconData icon,
    required String title,
    required String subtitle,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFEEF0F5)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x080F172A),
            blurRadius: 18,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: _red.withValues(alpha: 0.09),
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Icon(Icons.check_rounded, color: _red, size: 23),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: const TextStyle(
                        color: _ink,
                        fontSize: 16,
                        fontWeight: FontWeight.w700)),
                const SizedBox(height: 4),
                Text(subtitle,
                    style: const TextStyle(
                        color: _muted, fontSize: 13, height: 1.4)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
