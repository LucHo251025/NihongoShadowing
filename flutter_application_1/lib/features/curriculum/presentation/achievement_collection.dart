import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../services/achievement_api.dart';

class AchievementCollection extends StatefulWidget {
  const AchievementCollection(
      {super.key,
      required this.uid,
      this.learnerName,
      this.loader = loadAchievements});
  final String? uid, learnerName;
  final Future<List<Map<String, dynamic>>> Function(String uid) loader;
  @override
  State<AchievementCollection> createState() => _AchievementCollectionState();
}

class _AchievementCollectionState extends State<AchievementCollection> {
  late Future<List<Map<String, dynamic>>> _awards;
  @override
  void initState() {
    super.initState();
    _awards = _load();
  }

  Future<List<Map<String, dynamic>>> _load() =>
      widget.uid == null || widget.uid!.isEmpty
          ? Future.value([])
          : widget.loader(widget.uid!);
  @override
  void didUpdateWidget(AchievementCollection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.uid != widget.uid || oldWidget.loader != widget.loader) {
      _awards = _load();
    }
  }

  @override
  Widget build(BuildContext context) =>
      FutureBuilder<List<Map<String, dynamic>>>(
        future: _awards,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return TextButton.icon(
                onPressed: () => setState(() {
                      _awards = _load();
                    }),
                icon: const Icon(Icons.refresh),
                label: const Text('Tải lại huy chương'));
          }
          final awards = snapshot.data ?? [];
          return Column(children: [
            for (final award
                in awards.where((a) => a['code'] == 'n5-course-completed-v1'))
              Padding(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  child: N5AchievementCard(
                      award: award, learnerName: widget.learnerName)),
          ]);
        },
      );
}

class N5AchievementCard extends StatelessWidget {
  const N5AchievementCard({super.key, required this.award, this.learnerName});
  final Map<String, dynamic> award;
  final String? learnerName;
  String get _date {
    final date =
        DateTime.tryParse(award['earned_at']?.toString() ?? '')?.toLocal();
    return date == null
        ? ''
        : '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';
  }

  void _showCertificate(BuildContext context) {
    showDialog<void>(
        context: context,
        builder: (ctx) => Dialog(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 540),
                child: SingleChildScrollView(
                    child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Align(
                        alignment: Alignment.topRight,
                        child: IconButton(
                            tooltip: 'Đóng',
                            onPressed: () => Navigator.pop(ctx),
                            icon: const Icon(Icons.close))),
                    const Text('TOKYONIHONGO',
                        style: TextStyle(
                            letterSpacing: 3,
                            color: Color(0xff92611d),
                            fontWeight: FontWeight.w700)),
                    const SizedBox(height: 16),
                    const N5Medal(size: 150),
                    const SizedBox(height: 20),
                    Text('CHỨNG NHẬN HOÀN THÀNH',
                        textAlign: TextAlign.center,
                        style: Theme.of(context)
                            .textTheme
                            .titleLarge
                            ?.copyWith(fontWeight: FontWeight.w800)),
                    const SizedBox(height: 16),
                    if (learnerName?.trim().isNotEmpty == true)
                      Text(learnerName!.trim(),
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.headlineSmall),
                    const SizedBox(height: 8),
                    const Text(
                        'Đã hoàn thành lộ trình học N5 trên TokyoNihongo.',
                        textAlign: TextAlign.center),
                    const SizedBox(height: 12),
                    Text('25/25 bài học hoàn tất',
                        style: TextStyle(
                            color: Theme.of(context).colorScheme.primary,
                            fontWeight: FontWeight.w700)),
                    if (_date.isNotEmpty) Text('Ngày ghi nhận $_date'),
                    const SizedBox(height: 16),
                    Text('Mã thành tích ${award['id']}',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodySmall),
                    const SizedBox(height: 20),
                    FilledButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('Tuyệt vời!')),
                  ]),
                )),
              ),
            ));
  }

  @override
  Widget build(BuildContext context) => Semantics(
        label: 'Đã nhận huy chương hoàn thành N5',
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
                colors: [Color(0xfffff4dc), Color(0xffffe8ee)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: const Color(0xffe7bd68)),
          ),
          child: LayoutBuilder(builder: (context, constraints) {
            final compact = constraints.maxWidth < 400;
            final body = Column(
              crossAxisAlignment: compact
                  ? CrossAxisAlignment.center
                  : CrossAxisAlignment.start,
              children: [
                Text('Huy chương hoàn thành N5',
                    textAlign: compact ? TextAlign.center : TextAlign.start,
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: const Color(0xff634218))),
                const SizedBox(height: 8),
                Text('Bạn đã hoàn tất lộ trình N5. Một cột mốc đáng nhớ!',
                    textAlign: compact ? TextAlign.center : TextAlign.start),
                if (_date.isNotEmpty)
                  Text('Đã nhận ngày $_date',
                      style: Theme.of(context).textTheme.bodySmall),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                    onPressed: () => _showCertificate(context),
                    icon: const Icon(Icons.workspace_premium_rounded),
                    label: const Text('Xem chứng nhận')),
              ],
            );
            if (compact) {
              return Column(children: [
                const N5Medal(),
                const SizedBox(height: 14),
                body
              ]);
            }
            return Row(children: [
              const N5Medal(),
              const SizedBox(width: 24),
              Expanded(child: body)
            ]);
          }),
        ),
      );
}

class N5Medal extends StatelessWidget {
  const N5Medal({super.key, this.size = 110});
  final double size;
  @override
  Widget build(BuildContext context) => Semantics(
      label: 'Huy chương vàng N5',
      child: SizedBox.square(
          dimension: size,
          child: CustomPaint(
            painter: const _MedalPainter(),
            child: Center(
                child: Padding(
                    padding: EdgeInsets.only(bottom: size * .12),
                    child: Text('N5',
                        style: TextStyle(
                            fontSize: size * .29,
                            fontWeight: FontWeight.w900,
                            color: const Color(0xff70420d),
                            letterSpacing: -1)))),
          )));
}

class _MedalPainter extends CustomPainter {
  const _MedalPainter();
  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 120);
    for (final side in [-1.0, 1.0]) {
      canvas.save();
      canvas.translate(60, 0);
      canvas.scale(side, 1);
      canvas.drawPath(
          Path()
            ..moveTo(2, 70)
            ..lineTo(25, 65)
            ..lineTo(37, 116)
            ..lineTo(20, 108)
            ..lineTo(8, 118)
            ..close(),
          Paint()..color = const Color(0xffc33e67));
      canvas.drawLine(
          const Offset(14, 79),
          const Offset(23, 105),
          Paint()
            ..color = const Color(0xffffb5c6)
            ..strokeWidth = 3);
      canvas.restore();
    }
    const center = Offset(60, 49);
    final scallops = Path();
    for (var i = 0; i < 64; i++) {
      final angle = i * math.pi / 32 - math.pi / 2;
      final radius = i.isEven ? 46.0 : 42.0;
      final p = center + Offset(math.cos(angle), math.sin(angle)) * radius;
      if (i == 0) {
        scallops.moveTo(p.dx, p.dy);
      } else {
        scallops.lineTo(p.dx, p.dy);
      }
    }
    scallops.close();
    canvas.drawPath(
        scallops,
        Paint()
          ..shader = const LinearGradient(
                  colors: [Color(0xffffdf79), Color(0xffbf7b1e)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight)
              .createShader(const Rect.fromLTWH(14, 3, 92, 92)));
    canvas.drawCircle(center, 35, Paint()..color = const Color(0xffffe5a0));
    canvas.drawCircle(
        center,
        32,
        Paint()
          ..color = const Color(0xffc89532)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.3);
    for (final side in [-1.0, 1.0]) {
      canvas.save();
      canvas.translate(60, 49);
      canvas.scale(side, 1);
      for (var i = 0; i < 5; i++) {
        canvas.save();
        canvas.rotate((i * 18 - 44) * math.pi / 180);
        canvas.drawOval(const Rect.fromLTWH(22, -3, 5, 10),
            Paint()..color = const Color(0xffac741e));
        canvas.restore();
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_MedalPainter oldDelegate) => false;
}
