import 'package:material_ui/material_ui.dart';
import '../theme/app_theme.dart';

class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final surface = isDark ? AppColors.darkSurface : AppColors.lightSurface;
    final border = isDark ? AppColors.darkBorder : AppColors.lightBorder;
    final textPrimary =
        isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary;
    final textSecondary =
        isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 28),
      children: [
        Text(
          'About',
          style: TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w900,
            color: textPrimary,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Simple, private protection for your installed apps.',
          style: TextStyle(fontSize: 13.5, color: textSecondary),
        ),
        const SizedBox(height: 18),
        _AboutCard(
          surface: surface,
          border: border,
          icon: Icons.verified_user_rounded,
          title: 'About PermiShield',
          textPrimary: textPrimary,
          textSecondary: textSecondary,
          child: Text(
            'PermiShield checks the apps installed on your phone and highlights '
            'any that ask for risky or unusual permissions. Every scan runs '
            'directly on your device — your list of apps and personal data '
            'never leave your phone.',
            style: TextStyle(
              fontSize: 13.5,
              height: 1.5,
              color: textSecondary,
            ),
          ),
        ),
        const SizedBox(height: 14),
        _AboutCard(
          surface: surface,
          border: border,
          icon: Icons.dataset_outlined,
          title: 'Dataset Credits',
          textPrimary: textPrimary,
          textSecondary: textSecondary,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'PermiShield was trained using publicly available Android app '
                'permission research datasets:',
                style: TextStyle(
                  fontSize: 13,
                  height: 1.45,
                  color: textSecondary,
                ),
              ),
              const SizedBox(height: 12),
              _creditItem(
                title: 'ADROIT Android Malware Dataset',
                subtitle: 'adroit.csv — permission profiles of benign & malicious apps',
                textPrimary: textPrimary,
                textSecondary: textSecondary,
              ),
              const SizedBox(height: 10),
              _creditItem(
                title: 'Android App Permissions Dataset',
                subtitle: 'android_permissions.csv — labeled app permission patterns',
                textPrimary: textPrimary,
                textSecondary: textSecondary,
              ),
              const SizedBox(height: 10),
              _creditItem(
                title: 'Drebin / Android Permission Corpus',
                subtitle: 'data.csv — AOSP permission features for malware detection',
                textPrimary: textPrimary,
                textSecondary: textSecondary,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _creditItem({
    required String title,
    required String subtitle,
    required Color textPrimary,
    required Color textSecondary,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          margin: const EdgeInsets.only(top: 5),
          width: 7,
          height: 7,
          decoration: const BoxDecoration(
            color: AppColors.violetPrimary,
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: textPrimary,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: TextStyle(
                  fontSize: 12.2,
                  height: 1.35,
                  color: textSecondary,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _AboutCard extends StatelessWidget {
  final Color surface;
  final Color border;
  final IconData icon;
  final String title;
  final Color textPrimary;
  final Color textSecondary;
  final Widget child;

  const _AboutCard({
    required this.surface,
    required this.border,
    required this.icon,
    required this.title,
    required this.textPrimary,
    required this.textSecondary,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: AppColors.violetPrimary.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: AppColors.violetPrimary, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: textPrimary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          child,
        ],
      ),
    );
  }
}
