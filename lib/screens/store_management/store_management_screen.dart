import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mpos/database/database_helper.dart';
import 'package:mpos/utils/app_back_scope.dart';
import 'package:mpos/utils/app_localizations.dart';
import 'package:mpos/utils/custom_snackbar.dart';

class StoreManagementScreen extends StatefulWidget {
  const StoreManagementScreen({super.key});

  @override
  State<StoreManagementScreen> createState() => _StoreManagementScreenState();
}

class _StoreManagementScreenState extends State<StoreManagementScreen> {
  final ImagePicker _imagePicker = ImagePicker();
  final _formKey = GlobalKey<FormState>();

  final _storeNameController = TextEditingController();
  final _legalNameController = TextEditingController();
  final _addressLine1Controller = TextEditingController();
  final _addressLine2Controller = TextEditingController();
  final _cityController = TextEditingController();
  final _phoneController = TextEditingController();
  final _emailController = TextEditingController();
  final _taxNumberController = TextEditingController();
  final _currencyCodeController = TextEditingController(text: 'LKR');
  final _receiptFooterController = TextEditingController();

  bool _status = true;
  bool _isLoading = true;
  bool _isSaving = false;
  bool _isUploadingLogo = false;
  Map<String, dynamic>? _profile;

  @override
  void initState() {
    super.initState();
    _loadProfile();
    for (final ctrl in [
      _storeNameController,
      _legalNameController,
      _addressLine1Controller,
      _cityController,
      _phoneController,
      _currencyCodeController,
      _receiptFooterController,
    ]) {
      ctrl.addListener(_onFieldChanged);
    }
  }

  void _onFieldChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _storeNameController.dispose();
    _legalNameController.dispose();
    _addressLine1Controller.dispose();
    _addressLine2Controller.dispose();
    _cityController.dispose();
    _phoneController.dispose();
    _emailController.dispose();
    _taxNumberController.dispose();
    _currencyCodeController.dispose();
    _receiptFooterController.dispose();
    super.dispose();
  }

  Future<void> _loadProfile() async {
    setState(() => _isLoading = true);

    try {
      final profile = await DatabaseHelper().getStoreProfile();
      setState(() => _profile = profile.isEmpty ? null : profile);
      _fillForm(_profile);
    } catch (error) {
      _showSnack(error.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _fillForm(Map<String, dynamic>? profile) {
    _storeNameController.text = profile?['store_name']?.toString() ?? '';
    _legalNameController.text = profile?['legal_name']?.toString() ?? '';
    _addressLine1Controller.text = profile?['address_line1']?.toString() ?? '';
    _addressLine2Controller.text = profile?['address_line2']?.toString() ?? '';
    _cityController.text = profile?['city']?.toString() ?? '';
    _phoneController.text = profile?['phone']?.toString() ?? '';
    _emailController.text = profile?['email']?.toString() ?? '';
    _taxNumberController.text = profile?['tax_number']?.toString() ?? '';
    _currencyCodeController.text =
        (profile?['currency_code']?.toString().trim().isNotEmpty ?? false)
            ? profile!['currency_code'].toString()
            : 'LKR';
    _receiptFooterController.text =
        profile?['receipt_footer']?.toString() ?? '';
    _status = _asBool(profile?['status'], fallback: true);
  }

  Future<void> _saveProfile() async {
    if (!_formKey.currentState!.validate()) return;

    final payload = {
      ...(_profile ?? {}),
      'store_name': _storeNameController.text.trim(),
      'legal_name': _legalNameController.text.trim(),
      'address_line1': _addressLine1Controller.text.trim(),
      'address_line2': _addressLine2Controller.text.trim(),
      'city': _cityController.text.trim(),
      'phone': _phoneController.text.trim(),
      'email': _emailController.text.trim(),
      'tax_number': _taxNumberController.text.trim(),
      'currency_code': _currencyCodeController.text.trim().isEmpty
          ? 'LKR'
          : _currencyCodeController.text.trim().toUpperCase(),
      'receipt_footer': _receiptFooterController.text.trim(),
      'status': _status,
    };

    try {
      setState(() => _isSaving = true);
      await DatabaseHelper().saveStoreProfile(payload);
      setState(() => _profile = payload);
      _showSnack('Store profile saved successfully');
    } catch (error) {
      _showSnack('Failed to save store profile.', isError: true);
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _uploadLogo() async {
    final picked = await _imagePicker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 85,
    );
    if (picked == null) return;

    try {
      setState(() => _isUploadingLogo = true);
      final profile = await DatabaseHelper().getStoreProfile();
      profile['logo_path'] = picked.path;
      await DatabaseHelper().saveStoreProfile(profile);
      setState(() => _profile = profile);
      _showSnack('Store logo updated');
    } catch (error) {
      _showSnack('Failed to update logo', isError: true);
    } finally {
      if (mounted) setState(() => _isUploadingLogo = false);
    }
  }

  Future<void> _removeLogo() async {
    try {
      setState(() => _isUploadingLogo = true);
      final profile = await DatabaseHelper().getStoreProfile();
      profile.remove('logo_path');
      profile.remove('logo_url');
      profile.remove('logo');
      await DatabaseHelper().saveStoreProfile(profile);
      setState(() => _profile = profile);
      _showSnack('Store logo removed');
    } catch (_) {
      _showSnack('Failed to remove logo', isError: true);
    } finally {
      if (mounted) setState(() => _isUploadingLogo = false);
    }
  }

  String _logoUrl(Map<String, dynamic>? profile) {
    if (profile == null) return '';

    final logoPath = profile['logo_path']?.toString() ?? '';
    if (logoPath.isNotEmpty) return logoPath;

    final logoUrl = profile['logo_url']?.toString() ?? '';
    final logo = profile['logo']?.toString() ?? '';

    if (logoUrl.isNotEmpty) return logoUrl;
    if (logo.isNotEmpty) return logo;

    return '';
  }

  bool _asBool(dynamic value, {required bool fallback}) {
    if (value is bool) return value;
    if (value == null) return fallback;
    final text = value.toString().toLowerCase();
    if (['true', '1', 'active', 'yes'].contains(text)) return true;
    if (['false', '0', 'inactive', 'no'].contains(text)) return false;
    return fallback;
  }

  void _showSnack(String message, {bool isError = false}) {
    if (!mounted) return;
    if (isError) {
      CustomSnackBar.error(context, message);
    } else {
      CustomSnackBar.success(context, message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final logoUrl = _logoUrl(_profile);

    final displayName = _storeNameController.text.trim().isNotEmpty
        ? _storeNameController.text.trim()
        : 'Nova POS Store';
    final displaySubtitle = [
      if (_legalNameController.text.trim().isNotEmpty)
        _legalNameController.text.trim(),
      if (_cityController.text.trim().isNotEmpty) _cityController.text.trim(),
    ].join(' • ');
    final displayCurrency = _currencyCodeController.text.trim().isNotEmpty
        ? _currencyCodeController.text.trim().toUpperCase()
        : 'LKR';

    return AppBackScope(
      fallbackRoute: '/mainNavigation',
      child: Scaffold(
        backgroundColor: theme.scaffoldBackgroundColor,
        appBar: AppBar(
          elevation: 0,
          scrolledUnderElevation: 0.5,
          title: Text(
            context.tr('store_management'),
            style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 19),
          ),
        ),
        body: SafeArea(
          child: _isLoading
              ? const Center(child: CircularProgressIndicator())
              : Column(
                  children: [
                    Expanded(
                      child: Form(
                        key: _formKey,
                        child: ListView(
                          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                          children: [
                            // Hero Store Identity Banner
                            _StoreIdentityBanner(
                              storeName: displayName,
                              subtitle: displaySubtitle.isNotEmpty
                                  ? displaySubtitle
                                  : context.tr('store_subtitle'),
                              currencyCode: displayCurrency,
                              isActive: _status,
                              logoPath: logoUrl,
                              isUploading: _isUploadingLogo,
                              onUploadLogo: _uploadLogo,
                              onRemoveLogo:
                                  logoUrl.isNotEmpty ? _removeLogo : null,
                            ),
                            const SizedBox(height: 16),

                            // Business Identity Section
                            _SectionCard(
                              icon: Icons.storefront_outlined,
                              accentColor: colors.primary,
                              title: context.tr('store_details'),
                              subtitle: 'Business name, tax identity and default currency',
                              children: [
                                _StoreField(
                                  label: context.tr('store_name'),
                                  hint: 'e.g. Nova Supermart',
                                  icon: Icons.store_mall_directory_outlined,
                                  controller: _storeNameController,
                                  required: true,
                                ),
                                _StoreField(
                                  label: context.tr('legal_name'),
                                  hint: 'Registered business / company name',
                                  icon: Icons.business_outlined,
                                  controller: _legalNameController,
                                ),
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(
                                      flex: 3,
                                      child: _StoreField(
                                        label: context.tr('tax_number'),
                                        hint: 'e.g. VAT-12345',
                                        icon: Icons.receipt_long_outlined,
                                        controller: _taxNumberController,
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      flex: 2,
                                      child: _StoreField(
                                        label: context.tr('currency'),
                                        hint: 'LKR',
                                        icon: Icons.payments_outlined,
                                        controller: _currencyCodeController,
                                        required: true,
                                        textCapitalization:
                                            TextCapitalization.characters,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                            const SizedBox(height: 14),

                            // Location & Contact Section
                            _SectionCard(
                              icon: Icons.location_on_outlined,
                              accentColor: const Color(0xFF2F80ED),
                              title: 'Location & Contact',
                              subtitle: 'Address and customer support details printed on bills',
                              children: [
                                _StoreField(
                                  label: context.tr('address'),
                                  hint: 'Street address',
                                  icon: Icons.place_outlined,
                                  controller: _addressLine1Controller,
                                  required: true,
                                ),
                                _StoreField(
                                  label: 'Address Line 2 (Optional)',
                                  hint: 'Suite, floor, landmark',
                                  icon: Icons.apartment_outlined,
                                  controller: _addressLine2Controller,
                                ),
                                _StoreField(
                                  label: context.tr('city'),
                                  hint: 'e.g. Colombo',
                                  icon: Icons.location_city_outlined,
                                  controller: _cityController,
                                ),
                                _StoreField(
                                  label: context.tr('phone'),
                                  hint: 'e.g. 0777123456',
                                  icon: Icons.phone_outlined,
                                  controller: _phoneController,
                                  keyboardType: TextInputType.phone,
                                ),
                                _StoreField(
                                  label: context.tr('email'),
                                  hint: 'e.g. info@store.com',
                                  icon: Icons.email_outlined,
                                  controller: _emailController,
                                  keyboardType: TextInputType.emailAddress,
                                ),
                              ],
                            ),
                            const SizedBox(height: 14),

                            // Receipt & Status Section
                            _SectionCard(
                              icon: Icons.receipt_outlined,
                              accentColor: const Color(0xFF10B981),
                              title: context.tr('contact_receipt'),
                              subtitle: 'Customize footer message and store availability',
                              children: [
                                _StoreField(
                                  label: context.tr('receipt_footer'),
                                  hint: 'Thank you for shopping with us!',
                                  icon: Icons.notes_outlined,
                                  controller: _receiptFooterController,
                                  maxLines: 3,
                                ),
                                _ReceiptMiniPreview(
                                  storeName: displayName,
                                  address: [
                                    _addressLine1Controller.text.trim(),
                                    _cityController.text.trim(),
                                  ].where((e) => e.isNotEmpty).join(', '),
                                  phone: _phoneController.text.trim(),
                                  footer: _receiptFooterController.text.trim(),
                                ),
                                const SizedBox(height: 12),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 8,
                                  ),
                                  decoration: BoxDecoration(
                                    color: colors.surface,
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: theme.dividerColor.withValues(alpha: 0.7),
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      Container(
                                        width: 36,
                                        height: 36,
                                        decoration: BoxDecoration(
                                          color: (_status
                                                  ? const Color(0xFF10B981)
                                                  : const Color(0xFF6B7280))
                                              .withValues(alpha: 0.14),
                                          borderRadius:
                                              BorderRadius.circular(10),
                                        ),
                                        child: Icon(
                                          _status
                                              ? Icons.verified_outlined
                                              : Icons.pause_circle_outline,
                                          size: 20,
                                          color: _status
                                              ? const Color(0xFF10B981)
                                              : const Color(0xFF6B7280),
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              context.tr('active'),
                                              style: TextStyle(
                                                fontWeight: FontWeight.w800,
                                                color: colors.onSurface,
                                              ),
                                            ),
                                            Text(
                                              _status
                                                  ? 'Store profile is active on receipts'
                                                  : 'Store profile is currently inactive',
                                              style: TextStyle(
                                                fontSize: 12,
                                                color: colors.onSurface
                                                    .withValues(alpha: 0.6),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      Switch(
                                        value: _status,
                                        activeThumbColor:
                                            const Color(0xFF10B981),
                                        onChanged: (value) =>
                                            setState(() => _status = value),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),

                    // Sticky Bottom Save Bar
                    Container(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                      decoration: BoxDecoration(
                        color: theme.cardColor,
                        border: Border(
                          top: BorderSide(
                            color: theme.dividerColor.withValues(alpha: 0.6),
                          ),
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.06),
                            blurRadius: 12,
                            offset: const Offset(0, -3),
                          ),
                        ],
                      ),
                      child: SizedBox(
                        width: double.infinity,
                        height: 50,
                        child: ElevatedButton.icon(
                          onPressed: _isSaving ? null : _saveProfile,
                          icon: _isSaving
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(Icons.check_circle_outline, size: 20),
                          label: Text(
                            _profile == null
                                ? context.tr('create_store')
                                : context.tr('save_store'),
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 15,
                            ),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: colors.primary,
                            foregroundColor: colors.onPrimary,
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

class _StoreIdentityBanner extends StatelessWidget {
  final String storeName;
  final String subtitle;
  final String currencyCode;
  final bool isActive;
  final String logoPath;
  final bool isUploading;
  final VoidCallback onUploadLogo;
  final VoidCallback? onRemoveLogo;

  const _StoreIdentityBanner({
    required this.storeName,
    required this.subtitle,
    required this.currencyCode,
    required this.isActive,
    required this.logoPath,
    required this.isUploading,
    required this.onUploadLogo,
    this.onRemoveLogo,
  });

  Widget _buildLogoImage(BuildContext context) {
    if (logoPath.isEmpty) {
      return Icon(
        Icons.storefront_rounded,
        color: Theme.of(context).colorScheme.primary,
        size: 36,
      );
    }
    if (logoPath.startsWith('http://') || logoPath.startsWith('https://')) {
      return Image.network(
        logoPath,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => Icon(
          Icons.storefront_rounded,
          color: Theme.of(context).colorScheme.primary,
          size: 34,
        ),
      );
    }
    final file = File(logoPath);
    if (file.existsSync()) {
      return Image.file(
        file,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => Icon(
          Icons.storefront_rounded,
          color: Theme.of(context).colorScheme.primary,
          size: 34,
        ),
      );
    }
    return Icon(
      Icons.storefront_rounded,
      color: Theme.of(context).colorScheme.primary,
      size: 36,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFF0F172A),
            Color(0xFF1E3A8A),
            Color(0xFF2563EB),
          ],
        ),
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF2563EB).withValues(alpha: 0.22),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            children: [
              GestureDetector(
                onTap: isUploading ? null : onUploadLogo,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Container(
                      width: 74,
                      height: 74,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.4),
                          width: 2,
                        ),
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(16),
                        child: isUploading
                            ? const Center(
                                child: SizedBox(
                                  width: 24,
                                  height: 24,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.5,
                                  ),
                                ),
                              )
                            : _buildLogoImage(context),
                      ),
                    ),
                    Positioned(
                      right: -4,
                      bottom: -4,
                      child: Container(
                        width: 26,
                        height: 26,
                        decoration: BoxDecoration(
                          color: const Color(0xFF10B981),
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 2),
                        ),
                        child: const Icon(
                          Icons.camera_alt_rounded,
                          size: 13,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      storeName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 20,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.78),
                        fontSize: 12.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        _BannerPill(
                          label: isActive ? 'Active' : 'Inactive',
                          dotColor: isActive
                              ? const Color(0xFF34D399)
                              : const Color(0xFFF87171),
                        ),
                        _BannerPill(
                          label: currencyCode,
                          icon: Icons.payments_outlined,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.only(top: 12),
            decoration: BoxDecoration(
              border: Border(
                top: BorderSide(color: Colors.white.withValues(alpha: 0.16)),
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: isUploading ? null : onUploadLogo,
                    icon: const Icon(Icons.upload_rounded, size: 17),
                    label: Text(
                      logoPath.isEmpty
                          ? context.tr('upload')
                          : 'Change Logo',
                    ),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white,
                      side: BorderSide(
                        color: Colors.white.withValues(alpha: 0.35),
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                ),
                if (onRemoveLogo != null) ...[
                  const SizedBox(width: 10),
                  OutlinedButton.icon(
                    onPressed: isUploading ? null : onRemoveLogo,
                    icon: const Icon(Icons.delete_outline, size: 17),
                    label: const Text('Remove'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFFFCA5A5),
                      side: BorderSide(
                        color: const Color(0xFFFCA5A5).withValues(alpha: 0.45),
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _BannerPill extends StatelessWidget {
  final String label;
  final Color? dotColor;
  final IconData? icon;

  const _BannerPill({required this.label, this.dotColor, this.icon});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (dotColor != null) ...[
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(
                color: dotColor,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 6),
          ],
          if (icon != null) ...[
            Icon(icon, size: 12, color: Colors.white),
            const SizedBox(width: 5),
          ],
          Text(
            label,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  final IconData icon;
  final Color accentColor;
  final String title;
  final String subtitle;
  final List<Widget> children;

  const _SectionCard({
    required this.icon,
    required this.accentColor,
    required this.title,
    required this.subtitle,
    required this.children,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _storeCardDecoration(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: accentColor.withValues(alpha: 0.12),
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
                        fontSize: 15.5,
                        fontWeight: FontWeight.w900,
                        color: colors.onSurface,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 12,
                        color: colors.onSurface.withValues(alpha: 0.58),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          ...children,
        ],
      ),
    );
  }
}

class _ReceiptMiniPreview extends StatelessWidget {
  final String storeName;
  final String address;
  final String phone;
  final String footer;

  const _ReceiptMiniPreview({
    required this.storeName,
    required this.address,
    required this.phone,
    required this.footer,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: isDark ? colors.surfaceContainerHighest.withValues(alpha: 0.5) : const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: theme.dividerColor.withValues(alpha: 0.8),
        ),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.receipt_long_outlined,
                size: 13,
                color: colors.onSurface.withValues(alpha: 0.5),
              ),
              const SizedBox(width: 5),
              Text(
                'LIVE RECEIPT PREVIEW',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1,
                  color: colors.onSurface.withValues(alpha: 0.5),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            storeName.toUpperCase(),
            textAlign: TextAlign.center,
            style: TextStyle(
              fontWeight: FontWeight.w900,
              fontSize: 14,
              letterSpacing: 0.5,
              color: colors.onSurface,
            ),
          ),
          if (address.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(
              address,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 11.5,
                color: colors.onSurface.withValues(alpha: 0.65),
              ),
            ),
          ],
          if (phone.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(
              'Tel: $phone',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 11.5,
                color: colors.onSurface.withValues(alpha: 0.65),
              ),
            ),
          ],
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Divider(
              height: 1,
              color: theme.dividerColor.withValues(alpha: 0.8),
            ),
          ),
          Text(
            footer.isNotEmpty ? footer : 'Thank you for shopping with us!',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 11.5,
              fontStyle: FontStyle.italic,
              color: colors.onSurface.withValues(alpha: 0.7),
            ),
          ),
        ],
      ),
    );
  }
}

class _StoreField extends StatelessWidget {
  final String label;
  final String? hint;
  final IconData icon;
  final TextEditingController controller;
  final TextInputType keyboardType;
  final bool required;
  final int maxLines;
  final TextCapitalization textCapitalization;

  const _StoreField({
    required this.label,
    required this.icon,
    required this.controller,
    this.hint,
    this.keyboardType = TextInputType.text,
    this.required = false,
    this.maxLines = 1,
    this.textCapitalization = TextCapitalization.none,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextFormField(
        controller: controller,
        keyboardType: keyboardType,
        maxLines: maxLines,
        textCapitalization: textCapitalization,
        validator: required
            ? (value) {
                if (value == null || value.trim().isEmpty) {
                  return context.tr('required_field');
                }
                return null;
              }
            : null,
        decoration: InputDecoration(
          labelText: required ? '$label *' : label,
          hintText: hint,
          hintStyle: TextStyle(
            color: colors.onSurface.withValues(alpha: 0.38),
            fontSize: 13,
          ),
          prefixIcon: maxLines == 1
              ? Icon(icon, size: 19, color: colors.primary.withValues(alpha: 0.85))
              : Padding(
                  padding: const EdgeInsets.only(bottom: 36),
                  child: Icon(
                    icon,
                    size: 19,
                    color: colors.primary.withValues(alpha: 0.85),
                  ),
                ),
          filled: true,
          fillColor: colors.surface,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 14,
          ),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(11),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(11),
            borderSide: BorderSide(
              color: theme.dividerColor.withValues(alpha: 0.85),
            ),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(11),
            borderSide: BorderSide(color: colors.primary, width: 1.5),
          ),
        ),
      ),
    );
  }
}

BoxDecoration _storeCardDecoration(BuildContext context) {
  final theme = Theme.of(context);
  final isDark = theme.brightness == Brightness.dark;
  return BoxDecoration(
    color: theme.cardColor,
    borderRadius: BorderRadius.circular(16),
    border: Border.all(color: theme.dividerColor.withValues(alpha: 0.7)),
    boxShadow: isDark
        ? const []
        : [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.03),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
  );
}
