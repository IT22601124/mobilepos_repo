import 'dart:async';

import 'package:animated_bottom_navigation_bar/animated_bottom_navigation_bar.dart';
import 'package:auto_size_text/auto_size_text.dart';
import 'package:circular_reveal_animation/circular_reveal_animation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:mpos/provider/auth_provider/auth_provider.dart';
import 'package:mpos/provider/theme_provider/theme_provider.dart';
import 'package:mpos/provider/app_settings_provider.dart';
import 'package:mpos/screens/overview/dashboard_screen.dart';
import 'package:mpos/utils/app_back_scope.dart';
import 'package:mpos/provider/language_provider.dart';
import 'package:mpos/utils/app_localizations.dart';
import 'package:mpos/utils/custom_snackbar.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../pos_management_screen/pos_management_screen.dart';
import 'widgets/first_time_guide_dialog.dart';

class MyHomePage extends StatefulWidget {
  const MyHomePage({super.key});

  @override
  State<MyHomePage> createState() => _MyHomePageState();
}

class _MyHomePageState extends State<MyHomePage> with TickerProviderStateMixin {
  final autoSizeGroup = AutoSizeGroup();
  var _bottomNavIndex = 0; //default index of a first screen

  late AnimationController _fabAnimationController;
  late AnimationController _borderRadiusAnimationController;
  late Animation<double> fabAnimation;
  late Animation<double> borderRadiusAnimation;
  late CurvedAnimation fabCurve;
  late CurvedAnimation borderRadiusCurve;
  late AnimationController _hideBottomBarAnimationController;

  final iconList = <IconData>[
    Icons.dashboard_rounded,
    Icons.inventory_2_rounded,
    Icons.settings_rounded,
    Icons.person_rounded,
  ];

  @override
  void initState() {
    super.initState();

    _fabAnimationController = AnimationController(
      duration: const Duration(milliseconds: 500),
      vsync: this,
    );
    _borderRadiusAnimationController = AnimationController(
      duration: const Duration(milliseconds: 500),
      vsync: this,
    );
    fabCurve = CurvedAnimation(
      parent: _fabAnimationController,
      curve: const Interval(0.5, 1.0, curve: Curves.fastOutSlowIn),
    );
    borderRadiusCurve = CurvedAnimation(
      parent: _borderRadiusAnimationController,
      curve: const Interval(0.5, 1.0, curve: Curves.fastOutSlowIn),
    );

    fabAnimation = Tween<double>(begin: 0, end: 1).animate(fabCurve);
    borderRadiusAnimation = Tween<double>(
      begin: 0,
      end: 1,
    ).animate(borderRadiusCurve);

    _hideBottomBarAnimationController = AnimationController(
      duration: const Duration(milliseconds: 200),
      vsync: this,
    );

    Future.delayed(
      const Duration(seconds: 1),
      () => _fabAnimationController.forward(),
    );
    Future.delayed(
      const Duration(seconds: 1),
      () => _borderRadiusAnimationController.forward(),
    );

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _maybeShowFirstTimeGuide();
    });
  }

  Future<void> _maybeShowFirstTimeGuide() async {
    if (!mounted) return;
    final auth = context.read<AuthProvider>();
    final userKey = auth.currentUserPhone?.trim().isNotEmpty == true
        ? auth.currentUserPhone!.trim()
        : (auth.userId?.toString() ?? 'default');
    final userName = auth.currentUserName?.trim().isNotEmpty == true
        ? auth.currentUserName!.trim()
        : 'Cashier';

    final shouldShow = await FirstTimeGuideDialog.shouldShow(userKey);
    if (!shouldShow || !mounted) return;

    await Future<void>.delayed(const Duration(milliseconds: 350));
    if (!mounted) return;

    await FirstTimeGuideDialog.show(
      context,
      userName: userName,
      userKey: userKey,
      onOpenStoreSetup: () {
        if (mounted) context.push('/store-management');
      },
      onOpenPos: () {
        if (mounted) context.go('/pos_terminal');
      },
    );
  }

  @override
  void dispose() {
    _fabAnimationController.dispose();
    _borderRadiusAnimationController.dispose();
    _hideBottomBarAnimationController.dispose();
    super.dispose();
  }

  bool onScrollNotification(ScrollNotification notification) {
    if (notification is UserScrollNotification &&
        notification.metrics.axis == Axis.vertical) {
      switch (notification.direction) {
        case ScrollDirection.forward:
          _hideBottomBarAnimationController.reverse();
          _fabAnimationController.forward(from: 0);
          break;
        case ScrollDirection.reverse:
          _hideBottomBarAnimationController.forward();
          _fabAnimationController.reverse(from: 1);
          break;
        case ScrollDirection.idle:
          break;
      }
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    // Custom logic: Dark bar for Light Mode, Light bar for Dark Mode
    final navBarBgColor = isDark ? Colors.white : const Color(0xFF0F172A);
    final navActiveColor = isDark ? colors.primary : colors.secondary;
    final navInactiveColor = isDark ? Colors.black.withValues(alpha: 0.4) : Colors.white.withValues(alpha: 0.5);

    return AppBackScope(
      allowSystemPop: true,
      onBack: () {
        if (_bottomNavIndex != 0) {
          setState(() => _bottomNavIndex = 0);
          return false;
        }
        return true;
      },
      child: Scaffold(
        extendBody: true,
        body: NotificationListener<ScrollNotification>(
          onNotification: onScrollNotification,
          child: _buildBodyScreen(_bottomNavIndex),
        ),
        floatingActionButton: FloatingActionButton(
          backgroundColor: colors.primary,
          shape: const CircleBorder(),
          child: Icon(Icons.point_of_sale, color: colors.onPrimary),
          onPressed: () {
            context.go('/pos_terminal');
          },
        ),
        floatingActionButtonLocation: FloatingActionButtonLocation.centerDocked,
      bottomNavigationBar: AnimatedBottomNavigationBar.builder(
        height: 54,
        itemCount: iconList.length,
        tabBuilder: (int index, bool isActive) {
          final color = isActive ? navActiveColor : navInactiveColor;
          return Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                iconList[index],
                size: 22,
                color: color,
              ),
              const SizedBox(height: 3),
              Text(
                index == 0
                    ? context.tr('dashboard')
                    : index == 1
                        ? context.tr('management')
                        : index == 2
                            ? context.tr('settings')
                            : context.tr('profile'),
                maxLines: 1,
                style: TextStyle(
                  color: color,
                  fontSize: 10,
                  fontWeight: isActive ? FontWeight.w800 : FontWeight.w600,
                  letterSpacing: 0.2,
                ),
              ),
            ],
          );
        },
        backgroundColor: navBarBgColor,
        activeIndex: _bottomNavIndex,
        splashColor: navActiveColor.withValues(alpha: 0.3),
        notchAndCornersAnimation: borderRadiusAnimation,
        splashSpeedInMilliseconds: 300,
        notchSmoothness: NotchSmoothness.softEdge,
        gapLocation: GapLocation.center,
        leftCornerRadius: 24,
        rightCornerRadius: 24,
        onTap: (index) {
          setState(() => _bottomNavIndex = index);
        },
        hideAnimationController: _hideBottomBarAnimationController,
      ),
      ),
    );
  }

  Widget _buildBodyScreen(int index) {
    switch (index) {
      case 0:
        return const DashBaordScrren();
      case 1:
        return const PosManagementScreen();
      case 2:
        return const SettingsScreen();
      case 3:
        return const ProfileScreen();

      default:
        return NavigationScreen(iconList[index]);
    }
  }
}

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final themeProvider = context.watch<ThemeProvider>();
    final languageProvider = context.watch<LanguageProvider>();
    final settingsProvider = context.watch<AppSettingsProvider>();
    final locale = languageProvider.locale;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text(
          context.tr('settings'),
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _AppearanceSettingsCard(themeProvider: themeProvider),
            _SettingsTile(
              icon: settingsProvider.isSoundEnabled
                  ? Icons.volume_up_rounded
                  : Icons.volume_off_rounded,
              title: context.tr('sound'),
              subtitle: context.tr('sound_subtitle'),
              trailing: Switch(
                value: settingsProvider.isSoundEnabled,
                onChanged: (val) => settingsProvider.setSoundEnabled(val),
                activeColor: Theme.of(context).colorScheme.primary,
              ),
            ),
            _SettingsTile(
              icon: Icons.language_outlined,
              title: context.tr('language'),
              subtitle: locale.languageCode == 'en'
                  ? context.tr('english')
                  : context.tr('sinhala'),
              trailing: DropdownButton<String>(
                value: locale.languageCode,
                underline: const SizedBox(),
                items: [
                  DropdownMenuItem(
                      value: 'en', child: Text(context.tr('english'))),
                  DropdownMenuItem(
                      value: 'si', child: Text(context.tr('sinhala'))),
                ],
                onChanged: (val) {
                  if (val != null) {
                    languageProvider.setLanguage(Locale(val));
                  }
                },
              ),
            ),
            // _SettingsTile(
            //   icon: Icons.receipt_long,
            //   title: context.tr('receipt_footer'),
            //   subtitle: 'Thank you for shopping with NOVA POS',
            //   trailing: const Icon(Icons.chevron_right),
            // ),
            _SettingsTile(
              icon: Icons.print_outlined,
              title: context.tr('printing_options'),
              subtitle: context.tr('printing_subtitle'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push('/printing-options'),
            ),
            // _SettingsTile(
            //   icon: Icons.payments_outlined,
            //   title: context.tr('payment_methods'),
            //   subtitle: 'Cash, card, credit and wallet enabled',
            //   trailing: const Icon(Icons.chevron_right),
            // ),
            // _SettingsTile(
            //   icon: Icons.security_outlined,
            //   title: context.tr('security'),
            //   subtitle: context.tr('security_subtitle'),
            //   trailing: const Icon(Icons.chevron_right),
            // ),
            _SettingsTile(
              icon: Icons.storefront,
              title: context.tr('store_management'),
              subtitle: context.tr('store_subtitle'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push('/store-management'),
            ),
          ],
        ),
      ),
    );
  }
}

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  Future<void> _confirmLogout(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            const Icon(Icons.logout_rounded, color: Color(0xFFEF4444)),
            const SizedBox(width: 10),
            Text(
              context.tr('logout'),
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
          ],
        ),
        content: const Text('Are you sure you want to log out?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(context.tr('close')),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFEF4444),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            child: Text(context.tr('logout')),
          ),
        ],
      ),
    );

    if (confirmed == true && context.mounted) {
      await context.read<AuthProvider>().logout();
      if (context.mounted) context.go('/login');
    }
  }

  @override
  Widget build(BuildContext context) {
    final authProvider = context.watch<AuthProvider>();
    final rawName = authProvider.currentUserName?.trim();
    final userName =
        (rawName != null && rawName.isNotEmpty) ? rawName : context.tr('cashier');
    final roleLabel = authProvider.isSuperAdmin
        ? context.tr('merchant_admin')
        : context.tr('cashier');

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text(
          context.tr('profile'),
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: TextButton.icon(
              onPressed: () => _confirmLogout(context),
              icon: const Icon(Icons.logout_rounded, size: 18),
              label: Text(
                context.tr('logout'),
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
              style: TextButton.styleFrom(
                foregroundColor: const Color(0xFFEF4444),
                backgroundColor: const Color(0xFFEF4444).withValues(alpha: 0.1),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
          children: [
            Container(
              padding: const EdgeInsets.all(18),
              decoration: _settingsDecoration(context),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 30,
                    backgroundColor: const Color(0xFF2F80ED),
                    child: Text(
                      userName.substring(0, 1).toUpperCase(),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 24,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          userName,
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w900,
                            color: Theme.of(context).colorScheme.onSurface,
                          ),
                        ),
                        Text(
                          roleLabel,
                          style: TextStyle(color: Theme.of(context).hintColor),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            _SettingsTile(
              icon: Icons.storefront,
              title: context.tr('store_management'),
              subtitle: context.tr('store_subtitle'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push('/store-management'),
            ),
            _SettingsTile(
              icon: Icons.phone_android,
              title: context.tr('terminal'),
              subtitle: context.tr('terminal_subtitle'),
              trailing: const Icon(Icons.verified, color: Color(0xFF23C16B)),
            ),
            _SettingsTile(
              icon: Icons.menu_book_rounded,
              title: 'Quick Start Guide',
              subtitle: 'Replay the NovaPOS walkthrough anytime',
              trailing: const Icon(Icons.chevron_right),
              onTap: () {
                final userKey = authProvider.currentUserPhone?.trim().isNotEmpty == true
                    ? authProvider.currentUserPhone!.trim()
                    : (authProvider.userId?.toString() ?? 'default');
                FirstTimeGuideDialog.show(
                  context,
                  userName: userName,
                  userKey: userKey,
                  onOpenStoreSetup: () {
                    if (context.mounted) context.push('/store-management');
                  },
                  onOpenPos: () {
                    if (context.mounted) context.go('/pos_terminal');
                  },
                );
              },
            ),
            const SizedBox(height: 14),
            const _ContactUsSection(),
            const SizedBox(height: 14),
            const _FaqSection(),
          ],
        ),
      ),
    );
  }
}

class _ContactUsSection extends StatelessWidget {
  const _ContactUsSection();

  static const String _supportEmail = 'therath2426@gmail.com';
  static const String _whatsappDisplay = '0787450360';
  static const String _whatsappInternational = '94787450360';

  Future<void> _launchEmail(BuildContext context) async {
    final uri = Uri(
      scheme: 'mailto',
      path: _supportEmail,
      queryParameters: {'subject': 'NovaPOS Support'},
    );
    try {
      final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!launched && context.mounted) {
        await Clipboard.setData(const ClipboardData(text: _supportEmail));
        if (context.mounted) {
          CustomSnackBar.success(context, 'Email copied: $_supportEmail');
        }
      }
    } catch (_) {
      await Clipboard.setData(const ClipboardData(text: _supportEmail));
      if (context.mounted) {
        CustomSnackBar.success(context, 'Email copied: $_supportEmail');
      }
    }
  }

  Future<void> _launchWhatsApp(BuildContext context) async {
    final uri = Uri.parse('https://wa.me/$_whatsappInternational');
    try {
      final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!launched && context.mounted) {
        await Clipboard.setData(const ClipboardData(text: _whatsappDisplay));
        if (context.mounted) {
          CustomSnackBar.success(context, 'WhatsApp number copied: $_whatsappDisplay');
        }
      }
    } catch (_) {
      await Clipboard.setData(const ClipboardData(text: _whatsappDisplay));
      if (context.mounted) {
        CustomSnackBar.success(context, 'WhatsApp number copied: $_whatsappDisplay');
      }
    }
  }

  Future<void> _copyText(BuildContext context, String label, String value) async {
    await Clipboard.setData(ClipboardData(text: value));
    if (context.mounted) {
      CustomSnackBar.success(context, '$label copied');
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: _settingsDecoration(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.support_agent_rounded, size: 18, color: colors.primary),
              const SizedBox(width: 8),
              Text(
                'Contact Us',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w900,
                  color: colors.onSurface,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Need help with NovaPOS? Reach out to our support team.',
            style: TextStyle(
              fontSize: 12,
              color: theme.hintColor,
            ),
          ),
          const SizedBox(height: 12),
          _ContactRow(
            icon: Icons.email_outlined,
            accentColor: const Color(0xFF2F80ED),
            title: 'Email Support',
            value: _supportEmail,
            onTap: () => _launchEmail(context),
            onCopy: () => _copyText(context, 'Email', _supportEmail),
          ),
          const SizedBox(height: 8),
          _ContactRow(
            icon: Icons.chat_rounded,
            accentColor: const Color(0xFF25D366),
            title: 'WhatsApp',
            value: _whatsappDisplay,
            onTap: () => _launchWhatsApp(context),
            onCopy: () => _copyText(context, 'WhatsApp number', _whatsappDisplay),
          ),
        ],
      ),
    );
  }
}

class _ContactRow extends StatelessWidget {
  final IconData icon;
  final Color accentColor;
  final String title;
  final String value;
  final VoidCallback onTap;
  final VoidCallback onCopy;

  const _ContactRow({
    required this.icon,
    required this.accentColor,
    required this.title,
    required this.value,
    required this.onTap,
    required this.onCopy,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Material(
      color: colors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: theme.dividerColor.withValues(alpha: 0.7)),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: accentColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, color: accentColor, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: theme.hintColor,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      value,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: colors.onSurface,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Copy',
                onPressed: onCopy,
                icon: Icon(
                  Icons.copy_rounded,
                  size: 18,
                  color: colors.onSurface.withValues(alpha: 0.55),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FaqSection extends StatelessWidget {
  const _FaqSection();

  static const List<({String q, String a})> _faqs = [
    (
      q: 'Does NovaPOS work without an internet connection?',
      a: 'Yes. NovaPOS runs 100% offline using your local device database for billing, products, stock, customers, and reports. Internet is only required once when registering a new cashier account.',
    ),
    (
      q: 'How do I sell weighted items with decimal quantities?',
      a: 'When adding or editing a product in Management → Products, set "Weighted item" to Yes. Selecting that item in the POS Terminal opens a weight keypad where you can enter decimal quantities like 0.25 or 1.500.',
    ),
    (
      q: 'How do Credit sales and customer balances work?',
      a: 'On the payment screen, choose Credit, pick an active customer (or create one with a credit limit), and enter any amount paid now. The remaining balance is automatically added to the customer and logged in the Credit Ledger.',
    ),
    (
      q: 'How do I connect a Bluetooth or USB thermal printer?',
      a: 'Go to Settings → Printing Options, pick Receipt or Label Printer, select Bluetooth or USB, tap Refresh to discover nearby devices, and tap your printer to connect.',
    ),
    (
      q: 'How can I export Sales or Inventory reports?',
      a: 'Open Management → Reports, select the report and date range (Daily, Weekly, Monthly, Yearly, or Custom), then tap the Excel or PDF icon on the report header.',
    ),
    (
      q: 'How do I customize my store logo and receipt footer?',
      a: 'Open Store Management from Profile or Settings to upload your store logo and update your business name, address, phone, currency, and receipt footer message.',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Material(
      color: theme.cardColor,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: BorderSide(color: theme.dividerColor),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.help_outline_rounded, size: 18, color: colors.primary),
                const SizedBox(width: 8),
                Text(
                  'FAQ',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w900,
                    color: colors.onSurface,
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  'Frequently Asked Questions',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: theme.hintColor,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Theme(
              data: theme.copyWith(dividerColor: Colors.transparent),
              child: Column(
                children: _faqs.asMap().entries.map((entry) {
                  final idx = entry.key;
                  final faq = entry.value;
                  return Column(
                    children: [
                      ExpansionTile(
                        tilePadding: const EdgeInsets.symmetric(horizontal: 2),
                        childrenPadding: const EdgeInsets.fromLTRB(2, 0, 2, 12),
                        expandedCrossAxisAlignment: CrossAxisAlignment.start,
                        title: Text(
                          faq.q,
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800,
                            color: colors.onSurface,
                          ),
                        ),
                        children: [
                          Text(
                            faq.a,
                            style: TextStyle(
                              fontSize: 12.5,
                              height: 1.45,
                              color: colors.onSurface.withValues(alpha: 0.72),
                            ),
                          ),
                        ],
                      ),
                      if (idx < _faqs.length - 1)
                        Divider(
                          height: 1,
                          color: theme.dividerColor.withValues(alpha: 0.5),
                        ),
                    ],
                  );
                }).toList(),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AppearanceSettingsCard extends StatelessWidget {
  final ThemeProvider themeProvider;

  const _AppearanceSettingsCard({required this.themeProvider});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: _settingsDecoration(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                backgroundColor: Theme.of(
                  context,
                ).colorScheme.primary.withValues(alpha: 0.12),
                child: Icon(
                  Icons.dark_mode_outlined,
                  color: Theme.of(context).colorScheme.primary,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.tr('appearance'),
                      style: const TextStyle(fontWeight: FontWeight.w900),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      context.tr('appearance_subtitle'),
                      style: TextStyle(
                        color: Theme.of(context).hintColor,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: SegmentedButton<ThemeMode>(
              showSelectedIcon: false,
              segments: [
                ButtonSegment(
                  value: ThemeMode.system,
                  icon: const Icon(Icons.brightness_auto_outlined, size: 18),
                  label: Text(context.tr('system')),
                ),
                ButtonSegment(
                  value: ThemeMode.light,
                  icon: const Icon(Icons.light_mode_outlined, size: 18),
                  label: Text(context.tr('light')),
                ),
                ButtonSegment(
                  value: ThemeMode.dark,
                  icon: const Icon(Icons.dark_mode_outlined, size: 18),
                  label: Text(context.tr('dark')),
                ),
              ],
              selected: {themeProvider.themeMode},
              onSelectionChanged: (selection) {
                themeProvider.setThemeMode(selection.first);
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _SettingsTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final Widget trailing;
  final VoidCallback? onTap;

  const _SettingsTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.trailing,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: Theme.of(context).cardColor,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: BorderSide(color: Theme.of(context).dividerColor),
        ),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(8),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                CircleAvatar(
                  backgroundColor: Theme.of(
                    context,
                  ).colorScheme.primary.withValues(alpha: 0.12),
                  child: Icon(icon, color: Theme.of(context).colorScheme.primary),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(fontWeight: FontWeight.w900),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        subtitle,
                        style: TextStyle(
                          color: Theme.of(context).hintColor,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                trailing,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

BoxDecoration _settingsDecoration(BuildContext context) {
  return BoxDecoration(
    color: Theme.of(context).cardColor,
    borderRadius: BorderRadius.circular(8),
    border: Border.all(color: Theme.of(context).dividerColor),
  );
}

class NavigationScreen extends StatefulWidget {
  final IconData iconData;

  const NavigationScreen(this.iconData, {super.key});

  @override
  State<NavigationScreen> createState() => _NavigationScreenState();
}

class _NavigationScreenState extends State<NavigationScreen>
    with TickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> animation;

  @override
  void didUpdateWidget(NavigationScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.iconData != widget.iconData) {
      _startAnimation();
    }
  }

  @override
  void initState() {
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1000),
    );
    animation = CurvedAnimation(parent: _controller, curve: Curves.easeIn);
    _controller.forward();
    super.initState();
  }

  void _startAnimation() {
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1000),
    );
    animation = CurvedAnimation(parent: _controller, curve: Curves.easeIn);
    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Theme.of(context).colorScheme.surface,
      child: ListView(
        children: [
          const SizedBox(height: 64),
          Center(
            child: CircularRevealAnimation(
              animation: animation,
              centerOffset: Offset(80, 80),
              maxRadius: MediaQuery.of(context).size.longestSide * 1.1,
              child: Icon(widget.iconData, color: Colors.amber, size: 160),
            ),
          ),
        ],
      ),
    );
  }
}
