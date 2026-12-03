import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FirstTimeGuideDialog extends StatefulWidget {
  final String userName;
  final VoidCallback? onOpenStoreSetup;
  final VoidCallback? onOpenPos;

  const FirstTimeGuideDialog({
    super.key,
    required this.userName,
    this.onOpenStoreSetup,
    this.onOpenPos,
  });

  static String _prefKey(String userKey) => 'has_seen_user_guide_$userKey';

  static Future<bool> shouldShow(String userKey) async {
    final prefs = await SharedPreferences.getInstance();
    return !(prefs.getBool(_prefKey(userKey)) ?? false);
  }

  static Future<void> markSeen(String userKey) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefKey(userKey), true);
  }

  static Future<void> show(
    BuildContext context, {
    required String userName,
    required String userKey,
    VoidCallback? onOpenStoreSetup,
    VoidCallback? onOpenPos,
  }) async {
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => FirstTimeGuideDialog(
        userName: userName,
        onOpenStoreSetup: onOpenStoreSetup,
        onOpenPos: onOpenPos,
      ),
    );
    await markSeen(userKey);
  }

  @override
  State<FirstTimeGuideDialog> createState() => _FirstTimeGuideDialogState();
}

class _FirstTimeGuideDialogState extends State<FirstTimeGuideDialog> {
  final PageController _pageController = PageController();
  int _currentPage = 0;

  List<_GuideStep> get _steps => [
        _GuideStep(
          icon: Icons.waving_hand_rounded,
          color: const Color(0xFF2563EB),
          badge: 'WELCOME',
          title: 'Welcome, ${widget.userName}!',
          description:
              'Your NovaPOS terminal is ready. Let’s take a quick 30-second tour so you can start selling smoothly.',
          tips: const [
            'Works 100% offline — all sales, stock & reports stay saved on your device.',
            'Switch between Dashboard, Management, Settings & Profile from the bottom bar.',
          ],
        ),
        _GuideStep(
          icon: Icons.storefront_rounded,
          color: const Color(0xFF10B981),
          badge: 'STEP 1 • SETUP',
          title: 'Set Up Store & Printer',
          description:
              'Personalize your receipts before your first sale by updating your store profile and connecting a printer.',
          tips: const [
            'Open Profile → Store Management to set your store logo, name, address & receipt footer.',
            'Open Settings → Printing Options to pair a Bluetooth or USB receipt/label printer.',
          ],
          actionLabel: widget.onOpenStoreSetup != null ? 'Open Store Setup' : null,
          onAction: widget.onOpenStoreSetup,
        ),
        _GuideStep(
          icon: Icons.inventory_2_rounded,
          color: const Color(0xFF8B5CF6),
          badge: 'STEP 2 • CATALOG',
          title: 'Add Your Products',
          description:
              'Build your inventory quickly from the Management tab — no need to switch screens to create categories.',
          tips: const [
            'Tap + beside Category, Brand, or Unit inside Add Product to create new ones instantly.',
            'Set "Weighted item = Yes" for kg / g / L products to enter decimal weights during billing.',
          ],
        ),
        _GuideStep(
          icon: Icons.point_of_sale_rounded,
          color: const Color(0xFFF59E0B),
          badge: 'STEP 3 • CHECKOUT',
          title: 'Sell Fast in POS Terminal',
          description:
              'Tap the center POS button anytime to open the checkout screen and ring up customers in seconds.',
          tips: const [
            'Scan barcodes with the camera or search by product name / code.',
            'Accept Cash, Card, Wallet, or Credit (customer balances & ledger update automatically).',
            'Hold an order anytime and resume it later without losing the cart.',
          ],
        ),
        _GuideStep(
          icon: Icons.insights_rounded,
          color: const Color(0xFF0EA5E9),
          badge: 'STEP 4 • REPORTS',
          title: 'Track Sales & Export Reports',
          description:
              'Every sale updates your Dashboard metrics, product stock, and financial reports automatically.',
          tips: const [
            'View live Net Sales, Collected, Credit Due, Items Sold & 7-day trends on Dashboard.',
            'Filter Management → Reports by Daily, Weekly, Monthly or Custom dates and export PDF / Excel.',
          ],
          actionLabel: widget.onOpenPos != null ? 'Open POS Terminal' : null,
          onAction: widget.onOpenPos,
        ),
      ];

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _next() {
    if (_currentPage < _steps.length - 1) {
      _pageController.nextPage(
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      );
    } else {
      Navigator.pop(context);
    }
  }

  void _previous() {
    if (_currentPage > 0) {
      _pageController.previousPage(
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final steps = _steps;
    final activeStep = steps[_currentPage];
    final isLast = _currentPage == steps.length - 1;

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      backgroundColor: theme.cardColor,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Top bar: step indicator + Skip
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: activeStep.color.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: Text(
                      activeStep.badge,
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 0.7,
                        color: activeStep.color,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      foregroundColor: colors.onSurface.withValues(alpha: 0.6),
                    ),
                    child: const Text(
                      'Skip',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),

              // Swipeable step content
              SizedBox(
                height: 310,
                child: PageView.builder(
                  controller: _pageController,
                  itemCount: steps.length,
                  onPageChanged: (idx) => setState(() => _currentPage = idx),
                  itemBuilder: (context, index) {
                    final step = steps[index];
                    return SingleChildScrollView(
                      child: Column(
                        children: [
                          const SizedBox(height: 6),
                          Container(
                            width: 72,
                            height: 72,
                            decoration: BoxDecoration(
                              color: step.color.withValues(alpha: 0.14),
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: step.color.withValues(alpha: 0.3),
                                width: 1.5,
                              ),
                            ),
                            child: Icon(
                              step.icon,
                              size: 34,
                              color: step.color,
                            ),
                          ),
                          const SizedBox(height: 16),
                          Text(
                            step.title,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w900,
                              color: colors.onSurface,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            step.description,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 13,
                              height: 1.4,
                              color: colors.onSurface.withValues(alpha: 0.68),
                            ),
                          ),
                          const SizedBox(height: 14),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: colors.surface,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: theme.dividerColor.withValues(alpha: 0.7),
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: step.tips.map((tip) {
                                return Padding(
                                  padding: const EdgeInsets.only(bottom: 7),
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Padding(
                                        padding: const EdgeInsets.only(top: 2),
                                        child: Icon(
                                          Icons.check_circle_rounded,
                                          size: 15,
                                          color: step.color,
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          tip,
                                          style: TextStyle(
                                            fontSize: 12.2,
                                            height: 1.35,
                                            fontWeight: FontWeight.w600,
                                            color: colors.onSurface
                                                .withValues(alpha: 0.85),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              }).toList(),
                            ),
                          ),
                          if (step.actionLabel != null &&
                              step.onAction != null) ...[
                            const SizedBox(height: 10),
                            TextButton.icon(
                              onPressed: () {
                                Navigator.pop(context);
                                step.onAction!();
                              },
                              icon: Icon(
                                Icons.arrow_forward_rounded,
                                size: 16,
                                color: step.color,
                              ),
                              label: Text(
                                step.actionLabel!,
                                style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  color: step.color,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    );
                  },
                ),
              ),

              const SizedBox(height: 12),

              // Progress dots
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(steps.length, (index) {
                  final active = index == _currentPage;
                  return AnimatedContainer(
                    duration: const Duration(milliseconds: 220),
                    margin: const EdgeInsets.symmetric(horizontal: 3.5),
                    height: 7,
                    width: active ? 22 : 7,
                    decoration: BoxDecoration(
                      color: active
                          ? activeStep.color
                          : colors.onSurface.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(99),
                    ),
                  );
                }),
              ),

              const SizedBox(height: 16),

              // Bottom navigation buttons
              Row(
                children: [
                  if (_currentPage > 0) ...[
                    Expanded(
                      child: OutlinedButton(
                        onPressed: _previous,
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(11),
                          ),
                        ),
                        child: const Text(
                          'Back',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                  ],
                  Expanded(
                    flex: 2,
                    child: ElevatedButton(
                      onPressed: _next,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: activeStep.color,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(11),
                        ),
                      ),
                      child: Text(
                        isLast ? 'Get Started' : 'Next',
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 14.5,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _GuideStep {
  final IconData icon;
  final Color color;
  final String badge;
  final String title;
  final String description;
  final List<String> tips;
  final String? actionLabel;
  final VoidCallback? onAction;

  const _GuideStep({
    required this.icon,
    required this.color,
    required this.badge,
    required this.title,
    required this.description,
    required this.tips,
    this.actionLabel,
    this.onAction,
  });
}
