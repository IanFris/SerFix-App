import 'dart:async';

import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';

class HeroCard extends StatelessWidget {
  const HeroCard({
    super.key,
    required this.title,
    required this.subtitle,
    required this.buttonLabel,
    required this.onPressed,
  });

  final String title;
  final String subtitle;
  final String buttonLabel;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Container(
        clipBehavior: Clip.antiAlias,
        padding: const EdgeInsets.all(AppSpacing.x4),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFFEAF4FF), Color(0xFFE5F9F5)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          border: Border.all(color: AppColors.neutral200),
          borderRadius: BorderRadius.circular(AppSpacing.radiusXl),
        ),
        child: Stack(
          children: [
            const Positioned.fill(
                child: CustomPaint(painter: _BreezePainter())),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.x2,
                        vertical: AppSpacing.x1,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius:
                            BorderRadius.circular(AppSpacing.radiusPill),
                        border: Border.all(
                          color: AppColors.neutral200,
                        ),
                      ),
                      child: Text(
                        'SERFIX CARE',
                        style:
                            Theme.of(context).textTheme.labelMedium?.copyWith(
                                  color: AppColors.primary,
                                  letterSpacing: 0.7,
                                ),
                      ),
                    ),
                    const Spacer(),
                    const Icon(
                      Icons.verified_user_outlined,
                      color: AppColors.brandTeal,
                      size: AppSpacing.iconMedium,
                    ),
                    const SizedBox(width: AppSpacing.x1),
                    Text(
                      'TERVERIFIKASI',
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                            color: AppColors.secondary,
                          ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.x3),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            style: Theme.of(context)
                                .textTheme
                                .titleLarge
                                ?.copyWith(
                                  color: AppColors.neutral900,
                                  height: 1.08,
                                ),
                          ),
                          const SizedBox(height: AppSpacing.x2),
                          Text(
                            subtitle,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style:
                                Theme.of(context).textTheme.bodySmall?.copyWith(
                                      color: AppColors.neutral600,
                                    ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: AppSpacing.x2),
                    Semantics(
                      image: true,
                      label: 'Maskot teknisi SerFix di samping unit AC',
                      child: const _AirConditionerIllustration(),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.x3),
                ConstrainedBox(
                  constraints:
                      const BoxConstraints(minHeight: AppSpacing.tapTarget),
                  child: Material(
                    color: Colors.transparent,
                    borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                    child: InkWell(
                      onTap: () {
                        unawaited(HapticFeedback.selectionClick());
                        onPressed();
                      },
                      borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                      child: Ink(
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [AppColors.primary, AppColors.brandTeal],
                          ),
                          borderRadius:
                              BorderRadius.circular(AppSpacing.radiusMd),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.x4,
                            vertical: AppSpacing.x3,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                buttonLabel,
                                style: Theme.of(context)
                                    .textTheme
                                    .labelLarge
                                    ?.copyWith(color: Colors.white),
                              ),
                              const SizedBox(width: AppSpacing.x2),
                              const Icon(
                                Icons.arrow_forward_rounded,
                                size: AppSpacing.iconSmall,
                                color: Colors.white,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      );
}

class _AirConditionerIllustration extends StatelessWidget {
  const _AirConditionerIllustration();

  @override
  Widget build(BuildContext context) => SizedBox(
        width: AppSpacing.homeHeroArtWidth,
        height: AppSpacing.homeHeroArtHeight,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            const Positioned.fill(
              child: CustomPaint(painter: _AirConditionerPainter()),
            ),
            Positioned(
              right: 0,
              top: 0,
              child: Container(
                width: AppSpacing.quickActionIconBox,
                height: AppSpacing.quickActionIconBox,
                decoration: BoxDecoration(
                  color: AppColors.accent,
                  shape: BoxShape.circle,
                  border: Border.all(color: AppColors.secondary, width: 2),
                ),
                child: const Icon(
                  Icons.ac_unit_rounded,
                  color: AppColors.secondary,
                  size: AppSpacing.iconMedium,
                ),
              ),
            ),
            Positioned(
              left: 0,
              bottom: 1,
              child: Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: AppColors.accent,
                  shape: BoxShape.circle,
                  border: Border.all(color: AppColors.secondary, width: 2),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.secondary.withValues(alpha: 0.18),
                      blurRadius: 8,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: const Icon(
                  Icons.engineering_rounded,
                  color: AppColors.secondary,
                  size: 30,
                ),
              ),
            ),
          ],
        ),
      );
}

class _AirConditionerPainter extends CustomPainter {
  const _AirConditionerPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final unit = RRect.fromRectAndRadius(
      Rect.fromLTWH(
        size.width * 0.08,
        size.height * 0.22,
        size.width * 0.78,
        size.height * 0.42,
      ),
      Radius.circular(size.height * 0.1),
    );
    canvas.drawRRect(
      unit.shift(Offset(0, size.height * 0.04)),
      Paint()
        ..color = AppColors.neutral900.withValues(alpha: 0.20)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
    );
    canvas.drawRRect(
      unit,
      Paint()..color = const Color(0xFFF6FAFB),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(
          size.width * 0.16,
          size.height * 0.3,
          size.width * 0.62,
          size.height * 0.06,
        ),
        Radius.circular(size.height * 0.03),
      ),
      Paint()..color = AppColors.neutral200,
    );
    final ventPaint = Paint()
      ..color = AppColors.primary
      ..strokeWidth = size.height * 0.025
      ..strokeCap = StrokeCap.round;
    for (var index = 0; index < 3; index++) {
      final y = size.height * (0.72 + index * 0.11);
      final breeze = ui.Path()
        ..moveTo(size.width * 0.24, y)
        ..cubicTo(
          size.width * 0.40,
          y + size.height * 0.04,
          size.width * 0.62,
          y - size.height * 0.05,
          size.width * 0.88,
          y,
        );
      canvas.drawPath(
        breeze,
        Paint()
          ..color = AppColors.accent.withValues(alpha: 0.9 - index * 0.18)
          ..style = PaintingStyle.stroke
          ..strokeWidth = size.height * 0.035
          ..strokeCap = StrokeCap.round,
      );
    }
    canvas.drawCircle(
      Offset(size.width * 0.76, size.height * 0.29),
      size.height * 0.018,
      ventPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _AirConditionerPainter oldDelegate) => false;
}

class _BreezePainter extends CustomPainter {
  const _BreezePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = AppColors.accent.withValues(alpha: 0.12)
      ..style = PaintingStyle.stroke
      ..strokeWidth = AppSpacing.x1;
    for (var index = 0; index < 3; index++) {
      final path = ui.Path()
        ..moveTo(size.width * 0.38, size.height * (0.30 + index * 0.1))
        ..cubicTo(
          size.width * 0.58,
          size.height * (0.12 + index * 0.1),
          size.width * 0.78,
          size.height * (0.48 + index * 0.1),
          size.width,
          size.height * (0.22 + index * 0.1),
        );
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _BreezePainter oldDelegate) => false;
}
