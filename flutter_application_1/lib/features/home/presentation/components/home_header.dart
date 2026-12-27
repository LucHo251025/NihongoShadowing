import 'package:flutter/material.dart';
import 'package:flutter_application_1/core/widgets/kagego_logo.dart';
import 'package:flutter_application_1/core/theme/app_colors.dart';
import 'package:flutter_application_1/core/config/api_config.dart';
import 'package:flutter_application_1/features/home/models/user_model.dart';

class HomeHeader extends StatelessWidget {
  final UserModel user;

  const HomeHeader({super.key, required this.user});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
      color: Colors.transparent,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [

          Row(
            children: [
              const KageGoLogo(size: 34),
              const SizedBox(width: 10),
              Text(
                'KageGo',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w900,
                  color: AppColors.isDark(context)
                      ? AppColors.sakuraPink
                      : AppColors.learningAction,
                  letterSpacing: -0.5,
                ),
              ),
            ],
          ),

          UserAvatar(user: user),
        ],
      ),
    );
  }
}

/// The learner's photo, or the first letter of their name.
class UserAvatar extends StatelessWidget {
  final UserModel user;
  final double size;

  const UserAvatar({super.key, required this.user, this.size = 44});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Colors.white,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.08),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(2.0),
        child: ClipOval(
          child: user.avatarUrl.isNotEmpty
              ? Image.network(
                  ApiConfig.mediaUrl(user.avatarUrl),
                  fit: BoxFit.cover,
                  errorBuilder: (context, error, stackTrace) {
                    return _buildFallbackAvatar(user.name);
                  },
                )
              : _buildFallbackAvatar(user.name),
        ),
      ),
    );
  }

  Widget _buildFallbackAvatar(String name) {
    final cleanName = name.trim();
    final String initial = cleanName.isNotEmpty ? cleanName[0].toUpperCase() : 'U';
    return Container(
      color: const Color(0xFFFF4D6D),
      alignment: Alignment.center,
      child: Text(
        initial,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 18,
          fontWeight: FontWeight.w900,
        ),
      ),
    );
  }
}
