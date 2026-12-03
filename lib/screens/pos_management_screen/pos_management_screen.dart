import 'package:mpos/database/database_helper.dart';
import 'package:mpos/provider/language_provider.dart';
import 'package:mpos/utils/app_localizations.dart';
import 'package:mpos/provider/auth_provider/auth_provider.dart';
import 'package:provider/provider.dart';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart' hide Border, TextSpan;
import 'package:flutter/material.dart' as material show Border, TextSpan;
import 'package:flutter/services.dart';
import 'package:mpos/resources/api_routes.dart';
import 'package:mpos/utils/app_back_scope.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:excel/excel.dart' hide Border, TextSpan;
import 'package:path_provider/path_provider.dart';

import '../../dio_client/dio_client.dart';
import 'widgets/management_header.dart';
import 'widgets/management_option_card.dart';
import 'widgets/management_tabs.dart';
import 'package:mpos/utils/custom_snackbar.dart';
import 'package:mpos/screens/pos_screen/widgets/barcode_scanner_view.dart';

const _statusOptions = [
  _FieldOption('true', 'Active'),
  _FieldOption('false', 'Inactive'),
];

class PosManagementScreen extends StatefulWidget {
  final String? initialTab;
  const PosManagementScreen({super.key, this.initialTab});

  @override
  State<PosManagementScreen> createState() => _PosManagementScreenState();
}

class _PosManagementScreenState extends State<PosManagementScreen> {
  late final List<_ResourceConfig> _resources;
  String _activeTab = 'Products';
  bool _isLoading = false;
  String? _error;
  List<Map<String, dynamic>> _records = [];
  Map<String, dynamic>? _reportPayload;
  String _activeReportLabel = 'Summary';
  String _activeReportEndpoint = ApiRoutes.reportSummary;
  Map<String, Map<String, dynamic>> _settingsPayloads = {};
  final Map<String, List<_LookupOption>> _lookupCache = {};
  String _stockMovementSearch = '';
  String _reportDateFilter = 'All';
  DateTimeRange? _customDateRange;

  static const _green = Color(0xFF059669);
  static const _blue = Color(0xFF2563EB);
  static const _yellow = Color(0xFFD97706);
  static const _pink = Color(0xFF7C3AED);

  @override
  void initState() {
    super.initState();
    _resources = _buildResources();
    if (widget.initialTab != null) {
      final tabExists = _resources.any((r) => r.tab == widget.initialTab);
      if (tabExists) {
        _activeTab = widget.initialTab!;
      }
    }
    _loadActiveTab();
  }

  List<String> get _tabs => _resources.map((item) => item.tab).toList();

  _ResourceConfig get _activeResource {
    return _resources.firstWhere(
      (item) => item.tab == _activeTab,
      orElse: () => _resources.first,
    );
  }

  List<_ResourceConfig> _buildResources() {
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final isSuperAdmin = authProvider.isSuperAdmin;

    const productFields = [
      _FieldConfig('name', 'Product name', required: true),
      _FieldConfig('product_code', 'Product code', required: true),
      _FieldConfig('barcode', 'Barcode'),
      _FieldConfig('description', 'Description'),
      _FieldConfig(
        'category_id',
        'Category',
        keyboardType: TextInputType.number,
        lookupEndpoint: ApiRoutes.categories,
      ),
      _FieldConfig(
        'brand_id',
        'Brand',
        keyboardType: TextInputType.number,
        lookupEndpoint: ApiRoutes.brands,
      ),
      _FieldConfig(
        'unit_id',
        'Unit',
        keyboardType: TextInputType.number,
        lookupEndpoint: ApiRoutes.units,
      ),
      _FieldConfig(
        'selling_price',
        'Selling price',
        keyboardType: TextInputType.number,
      ),
      _FieldConfig(
        'cost_price',
        'Cost price',
        keyboardType: TextInputType.number,
      ),
      _FieldConfig(
        'wholesale_price',
        'Wholesale price',
        keyboardType: TextInputType.number,
      ),
      _FieldConfig(
        'stock_quantity',
        'Stock quantity',
        keyboardType: TextInputType.number,
      ),
      _FieldConfig(
        'minimum_stock',
        'Minimum stock',
        keyboardType: TextInputType.number,
      ),
      _FieldConfig(
        'tax_rate',
        'Tax rate',
        keyboardType: TextInputType.number,
      ),
      _FieldConfig(
        'discount_rate',
        'Discount rate',
        keyboardType: TextInputType.number,
      ),
      _FieldConfig('image', 'Image path'),
      _FieldConfig('weight', 'Weight', keyboardType: TextInputType.number),
      _FieldConfig(
        'is_weighted',
        'Weighted item',
        options: [_FieldOption('true', 'Yes'), _FieldOption('false', 'No')],
      ),
      _FieldConfig('status', 'Status', options: _statusOptions),
    ];

    return [
      _ResourceConfig(
        tab: 'Products',
        title: 'Product catalog',
        subtitle: 'Manage SKU, barcode, price, stock, tax and status.',
        endpoint: ApiRoutes.products,
        icon: Icons.inventory_2_outlined,
        color: _green,
        fields: productFields,
        sample: [],
      ),
      _ResourceConfig(
        tab: 'Stocks',
        title: 'Current inventory',
        subtitle: 'View available stock, minimum levels and category.',
        endpoint: ApiRoutes.products,
        icon: Icons.inventory_rounded,
        color: Colors.orange,
        fields: productFields,
        sample: [],
        canCreate: false,
        canEdit: true,
        canDelete: true,
      ),
      _simpleResource(
        'Categories',
        'Product categories',
        'Group products by grocery, dairy, frozen and beverage.',
        ApiRoutes.categories,
        Icons.category_outlined,
        _blue,
      ),
      _simpleResource(
        'Brands',
        'Brands',
        'Manage product brand names and status.',
        ApiRoutes.brands,
        Icons.workspace_premium_outlined,
        _pink,
      ),
      _ResourceConfig(
        tab: 'Units',
        title: 'Units',
        subtitle: 'Configure pcs, kg, litre, pack and box units.',
        endpoint: ApiRoutes.units,
        icon: Icons.straighten,
        color: _blue,
        fields: const [
          _FieldConfig('name', 'Unit name', required: true),
          _FieldConfig('short_name', 'Short name', required: true),
          _FieldConfig('status', 'Status', options: _statusOptions),
        ],
        sample: [],
      ),
      _ResourceConfig(
        tab: 'Suppliers',
        title: 'Suppliers',
        subtitle: 'Supplier contact, phone, email and address.',
        endpoint: ApiRoutes.suppliers,
        icon: Icons.local_shipping_outlined,
        color: _yellow,
        fields: const [
          _FieldConfig('name', 'Supplier name', required: true),
          _FieldConfig('phone', 'Phone', keyboardType: TextInputType.phone),
          _FieldConfig(
            'email',
            'Email',
            keyboardType: TextInputType.emailAddress,
          ),
          _FieldConfig('address', 'Address'),
          _FieldConfig('status', 'Status', options: _statusOptions),
        ],
        sample: [],
      ),
      _ResourceConfig(
        tab: 'Product suppliers',
        title: 'Product supplier links',
        subtitle: 'Connect products with suppliers and supplier prices.',
        endpoint: ApiRoutes.productSuppliers,
        icon: Icons.link,
        color: _green,
        fields: const [
          _FieldConfig(
            'product_id',
            'Product',
            keyboardType: TextInputType.number,
            required: true,
            lookupEndpoint: ApiRoutes.products,
          ),
          _FieldConfig(
            'supplier_id',
            'Supplier',
            keyboardType: TextInputType.number,
            required: true,
            lookupEndpoint: ApiRoutes.suppliers,
          ),
          _FieldConfig(
            'supplier_price',
            'Supplier price',
            keyboardType: TextInputType.number,
          ),
        ],
        sample: [],
      ),
      _ResourceConfig(
        tab: 'Stock movements',
        title: 'Stock movements',
        subtitle: 'Track purchase, sale, adjustment and returns.',
        endpoint: ApiRoutes.stockMovements,
        icon: Icons.swap_vert,
        color: _blue,
        fields: const [
          _FieldConfig(
            'product_id',
            'Product',
            keyboardType: TextInputType.number,
            required: true,
            lookupEndpoint: ApiRoutes.products,
          ),
          _FieldConfig(
            'type',
            'Movement type',
            options: [
              _FieldOption('purchase', 'Purchase'),
              _FieldOption('sale', 'Sale'),
              _FieldOption('adjustment', 'Adjustment'),
              _FieldOption('return', 'Return'),
            ],
          ),
          _FieldConfig(
            'quantity',
            'Quantity',
            keyboardType: TextInputType.number,
            required: true,
          ),
          _FieldConfig(
            'stock_after',
            'Stock after',
            keyboardType: TextInputType.number,
          ),
          _FieldConfig(
            'reference_id',
            'Reference ID',
            keyboardType: TextInputType.number,
          ),
          _FieldConfig('reference_no', 'Reference no'),
          _FieldConfig('remarks', 'Remarks'),
        ],
        sample: [],
      ),
      _ResourceConfig(
        tab: 'Batches',
        title: 'Product batches',
        subtitle: 'Batch number, purchase price, selling price and expiry.',
        endpoint: ApiRoutes.productBatches,
        icon: Icons.layers_outlined,
        color: _pink,
        fields: const [
          _FieldConfig(
            'product_id',
            'Product',
            keyboardType: TextInputType.number,
            required: true,
            lookupEndpoint: ApiRoutes.products,
          ),
          _FieldConfig('batch_no', 'Batch number', required: true),
          _FieldConfig(
            'purchase_price',
            'Purchase price',
            keyboardType: TextInputType.number,
          ),
          _FieldConfig(
            'selling_price',
            'Selling price',
            keyboardType: TextInputType.number,
          ),
          _FieldConfig(
            'quantity',
            'Quantity',
            keyboardType: TextInputType.number,
          ),
          _FieldConfig('manufacture_date', 'Manufacture date'),
          _FieldConfig('expiry_date', 'Expiry date'),
        ],
        sample: [],
      ),
      _ResourceConfig(
        tab: 'Images',
        title: 'Product images',
        subtitle: 'Attach product image path or upload image.',
        endpoint: ApiRoutes.productImages,
        icon: Icons.image_outlined,
        color: _blue,
        fields: const [
          _FieldConfig(
            'product_id',
            'Product',
            keyboardType: TextInputType.number,
            required: true,
            lookupEndpoint: ApiRoutes.products,
          ),
          _FieldConfig('image_path', 'Image path', required: true),
        ],
        sample: [],
      ),
      _ResourceConfig(
        tab: 'Taxes',
        title: 'Tax rules',
        subtitle: 'Manage tax name, percentage and status.',
        endpoint: ApiRoutes.taxes,
        icon: Icons.receipt_long,
        color: _yellow,
        fields: const [
          _FieldConfig('name', 'Tax name', required: true),
          _FieldConfig(
            'percentage',
            'Percentage',
            keyboardType: TextInputType.number,
          ),
          _FieldConfig('status', 'Status', options: _statusOptions),
        ],
        sample: [],
      ),
      _ResourceConfig(
        tab: 'Discounts',
        title: 'Discount rules',
        subtitle: 'Fixed or percentage discount with date range.',
        endpoint: ApiRoutes.discounts,
        icon: Icons.discount_outlined,
        color: _pink,
        fields: const [
          _FieldConfig('name', 'Discount name', required: true),
          _FieldConfig(
            'discount_type',
            'Discount type',
            required: true,
            options: [
              _FieldOption('fixed', 'Fixed amount'),
              _FieldOption('percentage', 'Percentage'),
            ],
          ),
          _FieldConfig('value', 'Value', keyboardType: TextInputType.number),
          _FieldConfig('start_date', 'Start date'),
          _FieldConfig('end_date', 'End date'),
          _FieldConfig('status', 'Status', options: _statusOptions),
        ],
        sample: [],
      ),
      _ResourceConfig(
        tab: 'Variants',
        title: 'Product variants',
        subtitle: 'Variant barcode, cost, selling price and stock.',
        endpoint: ApiRoutes.productVariants,
        icon: Icons.alt_route,
        color: _green,
        fields: const [
          _FieldConfig(
            'product_id',
            'Product',
            keyboardType: TextInputType.number,
            required: true,
            lookupEndpoint: ApiRoutes.products,
          ),
          _FieldConfig('name', 'Variant name', required: true),
          _FieldConfig('barcode', 'Barcode'),
          _FieldConfig(
            'cost_price',
            'Cost price',
            keyboardType: TextInputType.number,
          ),
          _FieldConfig(
            'selling_price',
            'Selling price',
            keyboardType: TextInputType.number,
          ),
          _FieldConfig(
            'stock_quantity',
            'Stock quantity',
            keyboardType: TextInputType.number,
          ),
        ],
        sample: [],
      ),
      _ResourceConfig(
        tab: 'Customers',
        title: 'Credit customers',
        subtitle: 'Credit limit, balance, available credit and status.',
        endpoint: ApiRoutes.customers,
        icon: Icons.people_outline,
        color: _yellow,
        fields: const [
          _FieldConfig('name', 'Customer name', required: true),
          _FieldConfig('phone', 'Phone', keyboardType: TextInputType.phone),
          _FieldConfig(
            'email',
            'Email',
            keyboardType: TextInputType.emailAddress,
          ),
          _FieldConfig('address', 'Address'),
          _FieldConfig(
            'credit_limit',
            'Credit limit',
            keyboardType: TextInputType.number,
          ),
          _FieldConfig(
            'current_balance',
            'Current balance',
            keyboardType: TextInputType.number,
          ),
          _FieldConfig('status', 'Status', options: _statusOptions),
        ],
        sample: [],
      ),
      _ResourceConfig(
        tab: 'Credit ledger',
        title: 'Customer credit transactions',
        subtitle: 'Credit sale, payment and adjustment ledger.',
        endpoint: ApiRoutes.customerCreditTransactions,
        icon: Icons.account_balance_wallet_outlined,
        color: _yellow,
        fields: const [
          _FieldConfig(
            'customer_id',
            'Customer',
            keyboardType: TextInputType.number,
            required: true,
            lookupEndpoint: ApiRoutes.customers,
          ),
          _FieldConfig(
            'type',
            'Transaction type',
            options: [
              _FieldOption('credit_sale', 'Credit sale'),
              _FieldOption('payment', 'Payment'),
              _FieldOption('adjustment', 'Adjustment'),
            ],
          ),
          _FieldConfig(
            'amount',
            'Amount',
            keyboardType: TextInputType.number,
            required: true,
          ),
          _FieldConfig(
            'reference_id',
            'Reference',
            keyboardType: TextInputType.number,
          ),
          _FieldConfig('remarks', 'Remarks'),
        ],
        sample: [],
      ),
      if (isSuperAdmin) ...[
        _ResourceConfig(
          tab: 'Branches',
          title: 'Branches',
          subtitle: 'Branch name, code, contact details and status.',
          endpoint: ApiRoutes.branches,
          icon: Icons.store_mall_directory_outlined,
          color: _green,
          fields: const [
            _FieldConfig('name', 'Branch name', required: true),
            _FieldConfig('code', 'Branch code'),
            _FieldConfig('phone', 'Phone', keyboardType: TextInputType.phone),
            _FieldConfig(
              'email',
              'Email',
              keyboardType: TextInputType.emailAddress,
            ),
            _FieldConfig('address', 'Address'),
            _FieldConfig('status', 'Status', options: _statusOptions),
          ],
          sample: [],
        ),
        _ResourceConfig(
          tab: 'Roles',
          title: 'Roles',
          subtitle: 'Backend roles used by cashiers, admins and managers.',
          endpoint: ApiRoutes.roles,
          icon: Icons.admin_panel_settings_outlined,
          color: _pink,
          fields: const [
            _FieldConfig('name', 'Role name', required: true),
            _FieldConfig('role_name', 'Role display name'),
            _FieldConfig('description', 'Description'),
            _FieldConfig('status', 'Status', options: _statusOptions),
          ],
          sample: [],
        ),
        _ResourceConfig(
          tab: 'Users',
          title: 'Backend users',
          subtitle: 'View authenticated backend users and cashier accounts.',
          endpoint: ApiRoutes.authUsers,
          icon: Icons.verified_user_outlined,
          color: _blue,
          fields: const [
            _FieldConfig('name', 'Full name', required: true),
            _FieldConfig('phone', 'Phone', keyboardType: TextInputType.phone, required: true),
            _FieldConfig('email', 'Email', keyboardType: TextInputType.emailAddress, required: true),
            _FieldConfig('password', 'Password'),
            _FieldConfig(
              'role_id',
              'Role',
              keyboardType: TextInputType.number,
              required: true,
              lookupEndpoint: ApiRoutes.roles,
            ),
            _FieldConfig(
              'branch_id',
              'Branch',
              keyboardType: TextInputType.number,
              lookupEndpoint: ApiRoutes.branches,
            ),
            _FieldConfig('status', 'Status', options: _statusOptions),
          ],
          canCreate: isSuperAdmin,
          canEdit: isSuperAdmin,
          canDelete: isSuperAdmin,
          sample: [],
        ),
      ],
      _ResourceConfig(
        tab: 'POS sales',
        title: 'POS sales',
        subtitle: 'Create sales and update order/payment status.',
        endpoint: ApiRoutes.posSales,
        icon: Icons.point_of_sale,
        color: _blue,
        fields: const [
          _FieldConfig('sale_no', 'Sale number'),
          _FieldConfig(
            'customer_id',
            'Customer',
            keyboardType: TextInputType.number,
            lookupEndpoint: ApiRoutes.customers,
          ),
          _FieldConfig(
            'cashier_id',
            'Cashier',
            keyboardType: TextInputType.number,
            lookupEndpoint: ApiRoutes.authUsers,
          ),
          _FieldConfig('register_no', 'Register number'),
          _FieldConfig('shift_no', 'Shift number'),
          _FieldConfig(
            'subtotal',
            'Subtotal',
            keyboardType: TextInputType.number,
          ),
          _FieldConfig(
            'discount_total',
            'Discount total',
            keyboardType: TextInputType.number,
          ),
          _FieldConfig(
            'tax_total',
            'Tax total',
            keyboardType: TextInputType.number,
          ),
          _FieldConfig(
            'grand_total',
            'Grand total',
            keyboardType: TextInputType.number,
          ),
          _FieldConfig(
            'paid_amount',
            'Paid amount',
            keyboardType: TextInputType.number,
          ),
          _FieldConfig(
            'balance_amount',
            'Balance amount',
            keyboardType: TextInputType.number,
          ),
          _FieldConfig(
            'status',
            'Status',
            options: [
              _FieldOption('held', 'Held'),
              _FieldOption('completed', 'Completed'),
              _FieldOption('cancelled', 'Cancelled'),
              _FieldOption('refunded', 'Refunded'),
            ],
          ),
          _FieldConfig('notes', 'Notes'),
        ],
        canCreate: false,
        canEdit: false,
        canDelete: false,
        canUpdateStatus: true,
        sample: [],
      ),
      _ResourceConfig.report(),
      //_ResourceConfig.settings(),
    ];
  }

  _ResourceConfig _simpleResource(
    String tab,
    String title,
    String subtitle,
    String endpoint,
    IconData icon,
    Color color,
  ) {
    return _ResourceConfig(
      tab: tab,
      title: title,
      subtitle: subtitle,
      endpoint: endpoint,
      icon: icon,
      color: color,
      fields: const [
        _FieldConfig('name', 'Name', required: true),
        _FieldConfig('description', 'Description'),
        _FieldConfig('status', 'Status', options: _statusOptions),
      ],
      sample: [
        {
          'id': 1,
          'name': tab == 'Categories' ? 'Dairy' : 'Local Fresh',
          'description': subtitle,
          'status': true,
        },
      ],
    );
  }

  Future<void> _loadActiveTab() async {
    final resource = _activeResource;
    setState(() {
      _isLoading = true;
      _error = null;
      _records = [];
      _reportPayload = null;
      _settingsPayloads = {};
    });

    if (resource.kind == _ResourceKind.settings) {
      await _loadSettings();
      return;
    }

    try {
      if (resource.kind == _ResourceKind.report) {
        await _loadReport(ApiRoutes.reportSummary, label: 'Summary');
      } else {
        final rows = await DatabaseHelper().queryEndpoint(resource.endpoint);
        setState(() => _records = rows);
      }
    } catch (error) {
      setState(() {
        _error = _messageFor(error);
        _records = [];
      });
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _toggleReport(String endpoint, {required String label}) {
    if (_activeReportEndpoint == endpoint) {
      setState(() {
        _activeReportEndpoint = '';
        _reportPayload = null;
      });
    } else {
      _loadReport(endpoint, label: label);
    }
  }

  Future<void> _loadSettings() async {
    try {
      final gen = await DatabaseHelper().getSettingsByKey('posSettings');
      final pay = await DatabaseHelper().getSettingsByKey('posSettingsPaymentMethods');
      final rec = await DatabaseHelper().getSettingsByKey('posSettingsReceipt');
      final disc = await DatabaseHelper().getSettingsByKey('posSettingsDiscountRules');
      setState(() {
        _settingsPayloads = {
          'General': gen.isNotEmpty ? gen : {'tax_enabled': true, 'discount_enabled': true, 'default_currency': 'LKR'},
          'Payment methods': pay.isNotEmpty ? pay : {'enabled': ['Cash', 'Card', 'Credit', 'Online']},
          'Receipt': rec.isNotEmpty ? rec : {'show_logo': true, 'footer': 'Thank you for shopping with NOVA POS'},
          'Discount rules': disc.isNotEmpty ? disc : {'rules': []},
        };
      });
    } catch (error) {
      setState(() {
        _error = _messageFor(error);
        _settingsPayloads = {
          'General': {
            'endpoint': ApiRoutes.posSettings,
            'status': 'offline',
          },
          'Payment methods': {
            'endpoint': ApiRoutes.posSettingsPaymentMethods,
            'enabled': ['Cash', 'Card', 'Credit'],
          },
          'Receipt': {
            'endpoint': ApiRoutes.posSettingsReceipt,
            'footer': 'Thank you for shopping with NOVA POS',
          },
          'Discount rules': {
            'endpoint': ApiRoutes.posSettingsDiscountRules,
            'rules': [],
          },
        };
      });
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _loadReport(String endpoint, {required String label}) async {
    setState(() {
      _isLoading = true;
      _error = null;
      _reportPayload = null;
      _activeReportLabel = label;
      _activeReportEndpoint = endpoint;
    });

    try {
      final report = await DatabaseHelper().generateReport(
        endpoint,
        dateFilter: _reportDateFilter,
        customRange: _customDateRange,
      );
      setState(() => _reportPayload = report);
    } catch (error) {
      setState(() {
        _error = _messageFor(error);
        _reportPayload = {
          'message': 'Loaded local report data.',
          'endpoint': endpoint,
        };
      });
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Map<String, String?> _getReportDateParams() {
    final now = DateTime.now();
    DateTime? from;
    DateTime? to;

    switch (_reportDateFilter) {
      case 'Daily':
        from = DateTime(now.year, now.month, now.day);
        to = DateTime(now.year, now.month, now.day + 1);
        break;
      case 'Weekly':
        from = now.subtract(Duration(days: now.weekday - 1));
        from = DateTime(from.year, from.month, from.day);
        to = DateTime(now.year, now.month, now.day + 1);
        break;
      case 'Monthly':
        from = DateTime(now.year, now.month, 1);
        to = DateTime(now.year, now.month, now.day + 1);
        break;
      case 'Yearly':
        from = DateTime(now.year, 1, 1);
        to = DateTime(now.year, now.month, now.day + 1);
        break;
      case 'Custom':
        if (_customDateRange != null) {
          from = _customDateRange!.start;
          to = _customDateRange!.end.add(const Duration(days: 1));
        }
        break;
      default:
        return {'from': null, 'to': null};
    }

    String formatDate(DateTime d) => d.toIso8601String().split('T')[0];

    return {
      'from': from != null ? formatDate(from) : null,
      'to': to != null ? formatDate(to) : null,
    };
  }

  Future<void> _downloadReportPdf() async {
    final payload = _reportPayload;
    if (payload == null) {
      _showSnack('Load a report before downloading PDF', isError: true);
      return;
    }

    final pdf = _buildReportPdf(
      title: _activeReportLabel,
      endpoint: _activeReportEndpoint,
      payload: payload,
    );
    final filename =
        '${_activeReportLabel.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '-')}-report.pdf';

    await Printing.sharePdf(bytes: await pdf.save(), filename: filename);
  }

  Future<void> _downloadReportExcel() async {
    final payload = _reportPayload;
    if (payload == null) {
      _showSnack('Load a report before downloading Excel', isError: true);
      return;
    }

    try {
      final excel = Excel.createExcel();
      final sheet = excel['Sheet1'];

      payload.forEach((key, value) {
        if (key.toLowerCase().contains('recent')) return;
        if (value is List) {
          final rows = value.whereType<Map>().toList();
          if (rows.isNotEmpty) {
            sheet.appendRow([TextCellValue(_prettyLabel(key).toUpperCase())]);

            final keys = rows.first.keys.toList();
            sheet.appendRow(keys.map((k) => TextCellValue(_prettyLabel(k.toString()))).toList());

            for (final row in rows) {
              sheet.appendRow(keys.map((k) => TextCellValue(_simpleDisplay(row[k]))).toList());
            }
            sheet.appendRow([TextCellValue('')]);
          }
        } else if (value is Map) {
          sheet.appendRow([TextCellValue(_prettyLabel(key).toUpperCase())]);
          value.forEach((k, v) {
            sheet.appendRow([TextCellValue(_prettyLabel(k.toString())), TextCellValue(_simpleDisplay(v))]);
          });
          sheet.appendRow([TextCellValue('')]);
        } else {
          sheet.appendRow([TextCellValue(_prettyLabel(key)), TextCellValue(_simpleDisplay(value))]);
        }
      });

      final bytes = excel.save();
      if (bytes != null) {
        final directory = await getTemporaryDirectory();
        final filename = '${_activeReportLabel.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '-')}-report.xlsx';
        final file = File('${directory.path}/$filename');
        await file.writeAsBytes(bytes);
        await Printing.sharePdf(bytes: Uint8List.fromList(bytes), filename: filename);
      }
    } catch (error) {
      _showSnack('Excel generation failed: $error', isError: true);
    }
  }

  pw.Document _buildReportPdf({
    required String title,
    required String endpoint,
    required Map<String, dynamic> payload,
  }) {
    final generatedAt = DateTime.now().toString().substring(0, 16);
    final pdf = pw.Document();

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(28),
        build: (context) {
          return [
            pw.Text(
              'NOVA POS',
              style: pw.TextStyle(
                fontSize: 13,
                color: PdfColors.blueGrey700,
                fontWeight: pw.FontWeight.bold,
              ),
            ),
            pw.SizedBox(height: 6),
            pw.Text(
              '$title Report',
              style: pw.TextStyle(fontSize: 24, fontWeight: pw.FontWeight.bold),
            ),
            pw.SizedBox(height: 6),
            pw.Text(
              'Generated $generatedAt  |  /api/$endpoint',
              style: const pw.TextStyle(
                fontSize: 10,
                color: PdfColors.blueGrey600,
              ),
            ),
            pw.Divider(height: 24),
            ...payload.entries
                .where((entry) => !entry.key.toLowerCase().contains('recent'))
                .take(40)
                .expand((entry) => _pdfReportEntries(entry.key, entry.value)),
          ];
        },
      ),
    );

    return pdf;
  }

  List<pw.Widget> _pdfReportEntries(String label, dynamic value) {
    final title = _prettyLabel(label);

    if (value is List) {
      final rows = value.whereType<Map>().take(100).toList();
      return [
        _pdfSectionTitle(title),
        if (rows.isEmpty)
          pw.Text('-', style: const pw.TextStyle(fontSize: 10))
        else
          _pdfTable(rows),
        pw.SizedBox(height: 14),
      ];
    }

    if (value is Map) {
      return [
        _pdfSectionTitle(title),
        ...value.entries
            .take(30)
            .map(
              (entry) => _pdfKeyValue(
                _prettyLabel(entry.key.toString()),
                _simpleDisplay(entry.value),
              ),
            ),
        pw.SizedBox(height: 10),
      ];
    }

    return [
      _pdfKeyValue(title, _simpleDisplay(value)),
      pw.SizedBox(height: 5),
    ];
  }

  pw.Widget _pdfTable(List<Map> rows) {
    if (rows.isEmpty) return pw.Text('-');
    // Limit columns to prevent overflow/crash
    final keys = rows.first.keys.take(8).toList();

    return pw.TableHelper.fromTextArray(
      border: const pw.TableBorder(
        horizontalInside: pw.BorderSide(color: PdfColors.grey200, width: 0.5),
        bottom: pw.BorderSide(color: PdfColors.grey300, width: 0.5),
        top: pw.BorderSide(color: PdfColors.grey300, width: 0.5),
        left: pw.BorderSide(color: PdfColors.grey300, width: 0.5),
        right: pw.BorderSide(color: PdfColors.grey300, width: 0.5),
      ),
      headerStyle: pw.TextStyle(
        fontWeight: pw.FontWeight.bold,
        fontSize: 9,
        color: PdfColors.white,
      ),
      headerDecoration: const pw.BoxDecoration(color: PdfColors.blueGrey900),
      cellStyle: const pw.TextStyle(fontSize: 8),
      cellAlignment: pw.Alignment.centerLeft,
      headerAlignment: pw.Alignment.centerLeft,
      headers:
          keys.map((k) => _prettyLabel(k.toString()).toUpperCase()).toList(),
      data:
          rows
              .map(
                (row) =>
                    keys.map((k) => _simpleDisplay(row[k])).toList(),
              )
              .toList(),
    );
  }

  pw.Widget _pdfSectionTitle(String title) {
    return pw.Padding(
      padding: const pw.EdgeInsets.only(bottom: 6),
      child: pw.Text(
        title,
        style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold),
      ),
    );
  }

  pw.Widget _pdfKeyValue(String label, String value) {
    return pw.Padding(
      padding: const pw.EdgeInsets.only(bottom: 3),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.SizedBox(
            width: 140,
            child: pw.Text(
              label,
              style: const pw.TextStyle(
                fontSize: 10,
                color: PdfColors.blueGrey600,
              ),
            ),
          ),
          pw.Expanded(
            child: pw.Text(value, style: const pw.TextStyle(fontSize: 10)),
          ),
        ],
      ),
    );
  }

  List<Map<String, dynamic>> _extractRows(dynamic payload) {
    const rowKeys = [
      'data',
      'rows',
      'items',
      'products',
      'categories',
      'brands',
      'units',
      'suppliers',
      'product_suppliers',
      'productSuppliers',
      'stock_movements',
      'stockMovements',
      'product_batches',
      'productBatches',
      'product_images',
      'productImages',
      'product_variants',
      'productVariants',
      'taxes',
      'discounts',
      'sales',
      'pos_sales',
      'posSales',
      'customers',
      'customer_credit_transactions',
      'customerCreditTransactions',
      'branches',
      'roles',
      'users',
      'backend_users',
      'backendUsers',
      'records',
    ];

    if (payload is List) {
      return payload
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList();
    }

    if (payload is Map) {
      for (final key in rowKeys) {
        final value = payload[key];
        if (value is List) {
          return value
              .whereType<Map>()
              .map((item) => Map<String, dynamic>.from(item))
              .toList();
        }
        if (value is Map) {
          for (final nested in rowKeys) {
            final nestedValue = value[nested];
            if (nestedValue is List) {
              return nestedValue
                  .whereType<Map>()
                  .map((item) => Map<String, dynamic>.from(item))
                  .toList();
            }
          }
        }
      }
    }

    return [];
  }

  Map<String, dynamic> _asMap(dynamic payload) {
    if (payload is Map<String, dynamic>) return payload;
    if (payload is Map) return Map<String, dynamic>.from(payload);
    return {'data': payload};
  }

  String _messageFor(Object error) {
    if (error is DioException) {
      final status = error.response?.statusCode;
      final data = error.response?.data;
      if (status != null) return 'API $status: ${data ?? error.message}';
      return error.message ?? 'Network request failed';
    }
    return error.toString();
  }

  String? _recordId(Map<String, dynamic> record) {
    for (final key in [
      'id',
      '_id',
      'product_id',
      'category_id',
      'brand_id',
      'unit_id',
      'supplier_id',
      'customer_id',
      'branch_id',
      'role_id',
      'user_id',
      'backend_user_id',
      'sale_id',
    ]) {
      final value = record[key];
      if (value != null && value.toString().isNotEmpty) return value.toString();
    }
    return null;
  }

  Future<void> _saveRecord(
    _ResourceConfig resource,
    Map<String, dynamic>? existing,
    Map<String, dynamic> data,
  ) async {
    final id = existing == null ? null : _recordId(existing);
    final intId = id == null ? null : int.tryParse(id);
    try {
      setState(() => _isLoading = true);
      if (existing == null || intId == null) {
        await DatabaseHelper().insertEndpoint(resource.endpoint, data);
      } else {
        await DatabaseHelper().updateEndpoint(resource.endpoint, intId, data);
      }
      _lookupCache.remove(resource.endpoint);
      if (!mounted) return;
      Navigator.pop(context);
      _showSnack(
        existing == null ? '${resource.tab} added' : '${resource.tab} updated',
      );
      await _loadActiveTab();
    } catch (error) {
      _showSnack(_messageFor(error), isError: true);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _deleteRecord(
    _ResourceConfig resource,
    Map<String, dynamic> record,
  ) async {
    final id = _recordId(record);
    final intId = id == null ? null : int.tryParse(id);
    if (intId == null) {
      _showSnack(
        'Cannot delete this record because it has no id.',
        isError: true,
      );
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) {
        final theme = Theme.of(context);
        return AlertDialog(
          title: Text('Delete ${resource.tab}'),
          content: Text('Delete ${_titleFor(record)}?'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(context, true),
              style: ElevatedButton.styleFrom(
                backgroundColor: theme.colorScheme.error,
                foregroundColor: theme.colorScheme.onError,
              ),
              child: const Text('Delete'),
            ),
          ],
        );
      },
    );

    if (confirmed != true) return;

    try {
      setState(() => _isLoading = true);
      await DatabaseHelper().deleteEndpoint(resource.endpoint, intId);
      _showSnack('${resource.tab} deleted');
      await _loadActiveTab();
    } catch (error) {
      _showSnack(_messageFor(error), isError: true);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _updateSaleStatus(Map<String, dynamic> record) async {
    final id = _recordId(record);
    final intId = id == null ? null : int.tryParse(id);
    if (intId == null) {
      _showSnack('Sale id missing.', isError: true);
      return;
    }
    final controller = TextEditingController(
      text: record['status']?.toString() ?? 'completed',
    );
    final status = await showDialog<String>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Update sale status'),
        content: TextField(
          controller: controller,
          decoration: const InputDecoration(labelText: 'Status'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, controller.text.trim()),
            child: const Text('Update'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (status == null || status.isEmpty) return;

    try {
      setState(() => _isLoading = true);
      await DatabaseHelper().updateEndpoint(ApiRoutes.posSales, intId, {'status': status});
      _showSnack('Sale status updated');
      await _loadActiveTab();
    } catch (error) {
      _showSnack(_messageFor(error), isError: true);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _showSnack(String message, {bool isError = false}) {
    if (!mounted) return;
    if (isError) {
      CustomSnackBar.error(context, message);
    } else {
      CustomSnackBar.success(context, message);
    }
  }

  Future<void> _editSettingsEndpoint(
    String title, String endpoint, Map<String, dynamic> payload,
  ) async {
    if (title == 'Payment methods') {
      final enabled = _enabledPaymentMethods(payload).toSet();
      final edited = await showModalBottomSheet<Map<String, dynamic>>(
        context: context,
        isScrollControlled: true,
        backgroundColor: Theme.of(context).cardColor,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(12)),
        ),
        builder: (_) {
          return StatefulBuilder(
            builder: (context, setSheetState) {
              return SafeArea(
                top: false,
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                    18, 16, 18, MediaQuery.of(context).viewInsets.bottom + 16,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Payment methods',
                        style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '/$endpoint',
                        style: const TextStyle(color: Color(0xFF64748B), fontSize: 12),
                      ),
                      const SizedBox(height: 14),
                      ...['Cash', 'Card', 'Credit', 'Wallet'].map((method) {
                        return SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(method),
                          value: enabled.contains(method),
                          onChanged: (value) {
                            setSheetState(() {
                              if (value) {
                                enabled.add(method);
                              } else {
                                enabled.remove(method);
                              }
                            });
                          },
                        );
                      }),
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton.icon(
                          onPressed: enabled.isEmpty
                              ? null
                              : () => Navigator.pop(context, {
                                  ...payload,
                                  'enabled': enabled.toList(),
                                  'enabled_methods': enabled
                                      .map((value) => value.toLowerCase())
                                      .toList(),
                                }),
                          icon: const Icon(Icons.save_outlined),
                          label: const Text('Save payment methods'),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      );
      if (edited != null) await _saveSettingsPayload(title, endpoint, edited);
      return;
    }

    final fields = _settingsFields(title);
    if (fields.isNotEmpty) {
      final controllers = {
        for (final field in fields)
          if (field.type != _SettingFieldType.boolean)
            field.key: TextEditingController(
              text: _settingText(payload, field.key, field.fallback),
            ),
      };
      final boolValues = {
        for (final field in fields)
          if (field.type == _SettingFieldType.boolean)
            field.key: _settingBool(payload, field.key, field.boolFallback),
      };

      final edited = await showModalBottomSheet<Map<String, dynamic>>(
        context: context,
        isScrollControlled: true,
        backgroundColor: Theme.of(context).cardColor,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(12)),
        ),
        builder: (_) {
          return StatefulBuilder(
            builder: (context, setSheetState) {
              return SafeArea(
                top: false,
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                    18, 16, 18, MediaQuery.of(context).viewInsets.bottom + 16,
                  ),
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '/$endpoint',
                          style: const TextStyle(color: Color(0xFF64748B), fontSize: 12),
                        ),
                        const SizedBox(height: 14),
                        ...fields.map((field) {
                          if (field.type == _SettingFieldType.boolean) {
                            return SwitchListTile(
                              contentPadding: EdgeInsets.zero,
                              title: Text(field.label),
                              value: boolValues[field.key] ?? false,
                              onChanged: (value) => setSheetState(
                                () => boolValues[field.key] = value,
                              ),
                            );
                          }
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: TextField(
                              controller: controllers[field.key],
                              keyboardType: field.type == _SettingFieldType.number
                                  ? TextInputType.number
                                  : TextInputType.text,
                              decoration: InputDecoration(
                                labelText: field.label,
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(6),
                                ),
                              ),
                            ),
                          );
                        }),
                        const SizedBox(height: 12),
                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton.icon(
                            onPressed: () {
                              final next = Map<String, dynamic>.from(payload);
                              for (final field in fields) {
                                if (field.type == _SettingFieldType.boolean) {
                                  next[field.key] = boolValues[field.key] ?? false;
                                  continue;
                                }
                                final text = controllers[field.key]?.text.trim() ?? '';
                                if (text.isEmpty) continue;
                                next[field.key] = field.type == _SettingFieldType.number
                                    ? num.tryParse(text) ?? text
                                    : text;
                              }
                              Navigator.pop(context, next);
                            },
                            icon: const Icon(Icons.save_outlined),
                            label: Text('Save $title'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          );
        },
      );
      for (final controller in controllers.values) {
        controller.dispose();
      }
      if (edited != null) await _saveSettingsPayload(title, endpoint, edited);
      return;
    }

    final controller = TextEditingController(
      text: const JsonEncoder.withIndent('  ').convert(payload),
    );
    final edited = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).cardColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(12)),
      ),
      builder: (_) {
        return Padding(
          padding: EdgeInsets.only(
            left: 16, right: 16, top: 16, bottom: MediaQuery.of(context).viewInsets.bottom + 16,
          ),
          child: SizedBox(
            height: MediaQuery.of(context).size.height * 0.72,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${context.tr('edit')} $title',
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
                ),
                const SizedBox(height: 10),
                Expanded(
                  child: TextField(
                    controller: controller,
                    expands: true,
                    minLines: null,
                    maxLines: null,
                    textAlignVertical: TextAlignVertical.top,
                    decoration: const InputDecoration(
                      border: OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(6))),
                      alignLabelWithHint: true,
                      labelText: 'JSON payload',
                    ),
                    style: const TextStyle(fontFamily: 'monospace'),
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: () {
                      try {
                        final decoded = jsonDecode(controller.text);
                        if (decoded is! Map) {
                          throw const FormatException('Root must be an object.');
                        }
                        Navigator.pop(context, Map<String, dynamic>.from(decoded));
                      } catch (error) {
                        CustomSnackBar.error(context, 'Invalid JSON: $error');
                      }
                    },
                    icon: const Icon(Icons.save_outlined),
                    label: Text(context.tr('save_settings')),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
    controller.dispose();
    if (edited != null) await _saveSettingsPayload(title, endpoint, edited);
  }

  Future<void> _saveSettingsPayload(String title, String endpoint, Map<String, dynamic> edited) async {
    try {
      setState(() => _isLoading = true);
      String key = 'posSettings';
      if (endpoint.contains('payment-methods')) key = 'posSettingsPaymentMethods';
      if (endpoint.contains('receipt')) key = 'posSettingsReceipt';
      if (endpoint.contains('discount-rules')) key = 'posSettingsDiscountRules';

      await DatabaseHelper().saveSettingsByKey(key, edited);
      _showSnack('$title updated');
      await _loadSettings();
    } catch (error) {
      _showSnack(_messageFor(error), isError: true);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  List<String> _enabledPaymentMethods(Map<String, dynamic> payload) {
    final value = payload['enabled'] ?? payload['enabled_methods'] ?? payload['methods'] ?? payload['payment_methods'];
    if (value is List) return value.map((item) => _titleCase(item.toString())).toList();
    return const ['Cash', 'Card', 'Credit'];
  }

  List<_SettingFieldConfig> _settingsFields(String title) {
    switch (title) {
      case 'General':
        return const [
          _SettingFieldConfig('currency', 'Currency', fallback: 'LKR'),
          _SettingFieldConfig('default_tax_percent', 'Default tax percent', type: _SettingFieldType.number),
          _SettingFieldConfig('low_stock_alert_quantity', 'Low stock alert quantity', type: _SettingFieldType.number),
          _SettingFieldConfig('allow_hold_sales', 'Allow hold sales', type: _SettingFieldType.boolean, boolFallback: true),
        ];
      case 'Receipt':
        return const [
          _SettingFieldConfig('store_name', 'Store name'),
          _SettingFieldConfig('receipt_title', 'Receipt title'),
          _SettingFieldConfig('footer', 'Footer message'),
          _SettingFieldConfig('show_tax', 'Show tax', type: _SettingFieldType.boolean, boolFallback: true),
          _SettingFieldConfig('show_discount', 'Show discount', type: _SettingFieldType.boolean, boolFallback: true),
          _SettingFieldConfig('show_logo', 'Show logo', type: _SettingFieldType.boolean),
        ];
      case 'Discount rules':
        return const [
          _SettingFieldConfig('allow_manual_discount', 'Allow manual discount', type: _SettingFieldType.boolean, boolFallback: true),
          _SettingFieldConfig('max_discount_percent', 'Max discount percent', type: _SettingFieldType.number),
          _SettingFieldConfig('approval_required_above_percent', 'Approval required above percent', type: _SettingFieldType.number),
        ];
      default: return const [];
    }
  }

  String _settingText(Map<String, dynamic> payload, String key, String fallback) {
    final value = payload[key];
    if (value == null || value.toString().isEmpty) return fallback;
    return value.toString();
  }

  bool _settingBool(Map<String, dynamic> payload, String key, bool fallback) {
    final value = payload[key];
    if (value is bool) return value;
    if (value == null) return fallback;
    return ['true', '1', 'yes', 'active', 'enabled'].contains(value.toString().toLowerCase());
  }

  void _showDetails(_ResourceConfig resource, Map<String, dynamic> record) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        return _RecordDetailsSheet(
          resource: resource,
          record: record,
          formatLabel: _label,
          formatDisplay: _display,
          onCopy: (label, text) {
            Clipboard.setData(ClipboardData(text: text));
            _showSnack('$label copied');
          },
          onEdit: resource.canEdit
              ? () {
                  Navigator.pop(sheetContext);
                  _showForm(resource, record: record);
                }
              : null,
          onDelete: resource.canDelete
              ? () {
                  Navigator.pop(sheetContext);
                  _deleteRecord(resource, record);
                }
              : null,
        );
      },
    );
  }

  bool _supportsQuickAdd(_FieldConfig field) {
    return field.key == 'category_id' ||
        field.key == 'brand_id' ||
        field.key == 'unit_id';
  }

  Future<String?> _showQuickAddLookupDialog(_FieldConfig field) async {
    final endpoint = field.lookupEndpoint;
    if (endpoint == null) return null;

    final isUnit = field.key == 'unit_id';
    final title = field.key == 'category_id'
        ? 'Add Category'
        : field.key == 'brand_id'
            ? 'Add Brand'
            : 'Add Unit';
    final nameHint = field.key == 'category_id'
        ? 'e.g. Snacks'
        : field.key == 'brand_id'
            ? 'e.g. Unilever'
            : 'e.g. Litre';

    final nameController = TextEditingController();
    final secondController = TextEditingController();
    String? errorText;

    final createdId = await showDialog<String>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (dialogContext, setDialogState) {
            return AlertDialog(
              title: Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: nameController,
                    autofocus: true,
                    textCapitalization: TextCapitalization.words,
                    decoration: InputDecoration(
                      labelText: '${field.label} name *',
                      hintText: nameHint,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: secondController,
                    decoration: InputDecoration(
                      labelText: isUnit ? 'Short name *' : 'Description (optional)',
                      hintText: isUnit ? 'e.g. L, Pcs, Kg' : 'Short description',
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                  ),
                  if (errorText != null) ...[
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        errorText!,
                        style: TextStyle(
                          color: Theme.of(dialogContext).colorScheme.error,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: Text(context.tr('close')),
                ),
                ElevatedButton(
                  onPressed: () async {
                    final name = nameController.text.trim();
                    final second = secondController.text.trim();
                    if (name.isEmpty) {
                      setDialogState(() => errorText = '${field.label} name is required');
                      return;
                    }
                    if (isUnit && second.isEmpty) {
                      setDialogState(() => errorText = 'Short name is required');
                      return;
                    }
                    try {
                      final existingRows = await DatabaseHelper().queryEndpoint(endpoint);
                      final duplicate = existingRows.any(
                        (row) => (row['name']?.toString().trim().toLowerCase() ?? '') == name.toLowerCase(),
                      );
                      if (duplicate) {
                        setDialogState(() => errorText = '${field.label} "$name" already exists');
                        return;
                      }
                      final payload = <String, dynamic>{
                        'name': name,
                        'status': 1,
                        if (isUnit)
                          'short_name': second
                        else if (second.isNotEmpty)
                          'description': second,
                      };
                      final newId = await DatabaseHelper().insertEndpoint(endpoint, payload);
                      _lookupCache.remove(endpoint);
                      if (dialogContext.mounted) {
                        Navigator.pop(dialogContext, newId.toString());
                      }
                    } catch (e) {
                      setDialogState(() => errorText = _messageFor(e));
                    }
                  },
                  child: Text(context.tr('save')),
                ),
              ],
            );
          },
        );
      },
    );

    Future<void>.delayed(const Duration(milliseconds: 300), () {
      nameController.dispose();
      secondController.dispose();
    });

    return createdId;
  }

  Future<void> _showForm(_ResourceConfig resource, {Map<String, dynamic>? record}) async {
    final lookupOptions = <String, List<_LookupOption>>{};
    for (final field in resource.fields) {
      final endpoint = field.lookupEndpoint;
      if (endpoint != null) {
        _lookupCache.remove(endpoint);
        lookupOptions[field.key] = await _lookupOptions(endpoint);
      }
    }
    if (!mounted) return;
    final controllers = {
      for (final field in resource.fields) field.key: TextEditingController(text: _initialFieldText(field, record)),
    };
    showModalBottomSheet(
      context: context, isScrollControlled: true, backgroundColor: Theme.of(context).cardColor,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(12))),
      builder: (_) {
        return StatefulBuilder(
          builder: (sheetContext, setSheetState) {
            return SafeArea(
              top: false,
              child: Padding(
                padding: EdgeInsets.only(bottom: MediaQuery.of(sheetContext).viewInsets.bottom),
                child: SizedBox(
                  height: MediaQuery.of(sheetContext).size.height * 0.92,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(18, 14, 8, 10),
                        child: Row(
                          children: [
                            Container(
                              height: 38, width: 38,
                              decoration: BoxDecoration(color: Theme.of(sheetContext).colorScheme.surface, borderRadius: BorderRadius.circular(6)),
                              child: Icon(resource.icon, color: resource.color, size: 21),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(record == null ? '${context.tr('add')} ${context.tr(resource.tab.toLowerCase().replaceAll(' ', '_'))}' : '${context.tr('update')} ${context.tr(resource.tab.toLowerCase().replaceAll(' ', '_'))}', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
                                  Text(context.tr('${resource.tab.toLowerCase().replaceAll(' ', '_')}_subtitle'), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Color(0xFF6B7280), fontSize: 12)),
                                ],
                              ),
                            ),
                            IconButton(tooltip: context.tr('close'), onPressed: () => Navigator.pop(sheetContext), icon: const Icon(Icons.close)),
                          ],
                        ),
                      ),
                      const Divider(height: 1),
                      Expanded(
                        child: ListView(
                          padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
                          children: [
                            if (resource.tab == 'Products' || resource.tab == 'Stocks')
                              const _FormHintCard(message: 'Choose a category, brand, or unit — or tap + beside any field to add a new one.'),
                            ...resource.fields.map((field) {
                              final fieldOptions = field.options.map((option) => _LookupOption(value: option.value, label: option.label)).toList();
                              final canQuickAdd = _supportsQuickAdd(field);
                              return _FormInput(
                                fieldKey: field.key,
                                label: field.label,
                                controller: controllers[field.key]!,
                                keyboardType: field.keyboardType,
                                required: field.required,
                                options: lookupOptions[field.key] ?? fieldOptions,
                                allowQuickAdd: canQuickAdd,
                                quickAddTooltip: canQuickAdd ? 'Add new ${field.label.toLowerCase()}' : null,
                                onQuickAdd: canQuickAdd
                                    ? () async {
                                        final newId = await _showQuickAddLookupDialog(field);
                                        if (newId != null && field.lookupEndpoint != null) {
                                          final refreshed = await _lookupOptions(field.lookupEndpoint!);
                                          setSheetState(() {
                                            lookupOptions[field.key] = refreshed;
                                            controllers[field.key]!.text = newId;
                                          });
                                          _showSnack('${field.label} added');
                                        }
                                      }
                                    : null,
                              );
                            }),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.fromLTRB(18, 12, 18, 16),
                        decoration: BoxDecoration(color: Theme.of(sheetContext).cardColor),
                        child: SizedBox(
                          width: double.infinity,
                          child: ElevatedButton.icon(
                            onPressed: () {
                              final data = <String, dynamic>{};
                              for (final field in resource.fields) {
                                final value = controllers[field.key]!.text.trim();
                                if (field.required && value.isEmpty) { _showSnack('${context.tr(field.key.toLowerCase())} ${context.tr('is_required_lower')}', isError: true); return; }
                                if (value.isNotEmpty) data[field.key] = _fieldValue(field, value);
                              }
                              _saveRecord(resource, record, data);
                            },
                            icon: const Icon(Icons.save_outlined), label: Text(record == null ? context.tr('save') : context.tr('update')),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Theme.of(sheetContext).colorScheme.primary,
                              foregroundColor: Theme.of(sheetContext).colorScheme.onPrimary,
                              padding: const EdgeInsets.symmetric(vertical: 14), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    ).whenComplete(() {
      Future<void>.delayed(const Duration(seconds: 1), () { for (final controller in controllers.values) { controller.dispose(); } });
    });
  }

  String _initialFieldText(_FieldConfig field, Map<String, dynamic>? record) {
    if (record == null) return '';
    final directValue = record[field.key];
    if (directValue != null && directValue.toString().isNotEmpty) {
      if (field.key == 'status' || field.key.startsWith('is_')) {
        final lower = directValue.toString().toLowerCase();
        if (lower == '1' || lower == 'true' || lower == 'yes') return 'true';
        if (lower == '0' || lower == 'false' || lower == 'no') return 'false';
      }
      return directValue.toString();
    }
    if (field.key.endsWith('_id')) {
      final relationKey = field.key.substring(0, field.key.length - 3);
      final relation = record[relationKey];
      if (relation is Map) {
        final id = _recordId(Map<String, dynamic>.from(relation));
        if (id != null) return id;
      }
    }
    return '';
  }

  Future<List<_LookupOption>> _lookupOptions(String endpoint) async {
    final cached = _lookupCache[endpoint];
    if (cached != null) return cached;
    try {
      final rows = await DatabaseHelper().getLookupOptions(endpoint);
      final options = rows.map((record) {
        final id = _recordId(record);
        if (id == null) return null;
        return _LookupOption(value: id, label: _lookupLabel(record));
      }).nonNulls.toList();
      _lookupCache[endpoint] = options;
      return options;
    } catch (_) { return const []; }
  }

  String _lookupLabel(Map<String, dynamic> record) {
    final value = _firstValue(record, ['name', 'title', 'short_name', 'code', 'product_code', 'sku', 'phone', 'id']);
    return _display(value);
  }

  dynamic _typedValue(String value, TextInputType keyboardType) {
    if (keyboardType == TextInputType.number) return num.tryParse(value) ?? value;
    return value;
  }

  dynamic _fieldValue(_FieldConfig field, String value) {
    if (field.key == 'status' || field.key.startsWith('is_')) {
      final lower = value.toLowerCase();
      if (['true', '1', 'yes', 'active', 'enabled'].contains(lower)) return true;
      if (['false', '0', 'no', 'inactive', 'disabled'].contains(lower)) return false;
    }
    return _typedValue(value, field.keyboardType);
  }

  String _label(String key) {
    return key.replaceAll('_', ' ').split(' ').map((word) {
      if (word.isEmpty) return word;
      return '${word[0].toUpperCase()}${word.substring(1)}';
    }).join(' ');
  }

  String _display(dynamic value) {
    if (value == null) return '-';
    if (value is bool) return value ? 'Active' : 'Inactive';
    if (value is Map) return _nestedName(value);
    if (value is List) return '${value.length} item${value.length == 1 ? '' : 's'}';
    return value.toString();
  }

  String _nestedName(Map<dynamic, dynamic> value) {
    for (final key in ['name', 'sale_no', 'product_code', 'phone', 'email', 'id']) {
      final nested = value[key];
      if (nested != null && nested.toString().isNotEmpty) return nested.toString();
    }
    return value.toString();
  }

  dynamic _firstValue(Map<String, dynamic> record, List<String> keys) {
    for (final key in keys) {
      final value = record[key];
      if (value != null && value.toString().isNotEmpty) return value;
    }
    return null;
  }

  String _formatMoneyShort(dynamic value) {
    final amount = value is num
        ? value.toDouble()
        : (double.tryParse(value?.toString() ?? '') ?? 0);
    final isWhole = amount == amount.roundToDouble();
    final formatted = isWhole
        ? amount.toStringAsFixed(0)
        : amount.toStringAsFixed(2);
    final parts = formatted.split('.');
    final intPart = parts[0].replaceAllMapped(
      RegExp(r'(\d)(?=(\d{3})+(?!\d))'),
      (m) => '${m[1]},',
    );
    return parts.length > 1 ? 'LKR $intPart.${parts[1]}' : 'LKR $intPart';
  }

  String _formatStatusText(dynamic value) {
    if (value == null) return 'Active';
    final lower = value.toString().toLowerCase();
    if (lower == '1' || lower == 'true' || lower == 'active') return 'Active';
    if (lower == '0' || lower == 'false' || lower == 'inactive') return 'Inactive';
    return lower.isEmpty ? 'Active' : '${lower[0].toUpperCase()}${lower.substring(1)}';
  }

  String _formatShortDate(dynamic raw) {
    final s = raw?.toString() ?? '';
    final dt = DateTime.tryParse(s);
    if (dt == null) return s;
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  String _titleFor(Map<String, dynamic> record) {
    switch (_activeTab) {
      case 'Products':
      case 'Stocks':
        return record['name']?.toString() ?? 'Unnamed product';
      case 'Credit ledger':
        return record['customer_name']?.toString() ?? 'Walk-in customer';
      case 'POS sales':
        return _firstValue(record, ['invoice_number', 'sale_no', 'invoice_no'])?.toString() ?? 'POS Sale';
      case 'Product suppliers':
        return record['product_name']?.toString() ?? 'Product supplier';
      case 'Batches':
        final prod = record['product_name']?.toString();
        final batch = _firstValue(record, ['batch_number', 'batch_no'])?.toString();
        if (prod != null && batch != null && batch.isNotEmpty) return '$prod ($batch)';
        return prod ?? batch ?? 'Batch';
      case 'Images':
        return record['product_name']?.toString() ?? 'Product image';
      case 'Variants':
        final prod = record['product_name']?.toString();
        final variant = record['variant_name']?.toString();
        if (prod != null && variant != null && variant.isNotEmpty) return '$prod — $variant';
        return variant ?? prod ?? 'Variant';
      default:
        final title = _firstValue(record, [
          'name',
          'title',
          'customer_name',
          'product_name',
          'invoice_number',
          'sale_no',
          'batch_number',
          'variant_name',
          'code',
        ]);
        if (title != null) return _display(title);
        for (final key in ['product', 'supplier', 'customer', 'cashier']) {
          final value = record[key];
          if (value is Map) return _nestedName(value);
        }
        return _activeTab;
    }
  }

  String _subtitleFor(Map<String, dynamic> record) {
    switch (_activeTab) {
      case 'Products':
      case 'Stocks':
        final category = record['category_name'] ??
            (record['category'] is Map
                ? (record['category'] as Map)['name']
                : record['category']);
        final catName = (category?.toString().trim().isNotEmpty ?? false)
            ? category.toString().trim()
            : 'Uncategorized';
        final code = _firstValue(record, ['product_code', 'barcode', 'sku'])?.toString();
        return code != null ? '$code • $catName' : catName;

      case 'Categories':
      case 'Brands':
        final desc = record['description']?.toString().trim() ?? '';
        return desc.isNotEmpty ? desc : _formatStatusText(record['status']);

      case 'Units':
        final shortName = record['short_name']?.toString().trim() ?? '';
        return shortName.isNotEmpty ? 'Short name: $shortName' : _formatStatusText(record['status']);

      case 'Suppliers':
        final parts = <String>[
          if ((record['company_name']?.toString().trim().isNotEmpty ?? false))
            record['company_name'].toString().trim(),
          if ((record['phone']?.toString().trim().isNotEmpty ?? false))
            record['phone'].toString().trim(),
          if ((record['email']?.toString().trim().isNotEmpty ?? false))
            record['email'].toString().trim(),
        ];
        return parts.isNotEmpty ? parts.take(2).join(' • ') : _formatStatusText(record['status']);

      case 'Product suppliers':
        final sup = record['supplier_name']?.toString() ?? 'Supplier';
        return 'Supplier: $sup';

      case 'Batches':
        final parts = <String>[
          if ((record['batch_number']?.toString().trim().isNotEmpty ?? false))
            'Batch: ${record['batch_number']}',
          if ((record['expiry_date']?.toString().trim().isNotEmpty ?? false))
            'Exp: ${_formatShortDate(record['expiry_date'])}',
        ];
        return parts.isNotEmpty ? parts.join(' • ') : 'Product batch';

      case 'Images':
        return record['image_url']?.toString() ?? 'Image attached';

      case 'Taxes':
        return _formatStatusText(record['status']);

      case 'Discounts':
        final type = record['type']?.toString() ?? 'percentage';
        return '${_titleCase(type)} • ${_formatStatusText(record['status'])}';

      case 'Variants':
        final parts = <String>[
          if ((record['sku']?.toString().trim().isNotEmpty ?? false))
            'SKU: ${record['sku']}',
          'Stock: ${record['stock'] ?? 0}',
        ];
        return parts.join(' • ');

      case 'Customers':
        final parts = <String>[
          if ((record['phone']?.toString().trim().isNotEmpty ?? false))
            record['phone'].toString().trim(),
          'Limit: ${_formatMoneyShort(record['credit_limit'])}',
        ];
        return parts.join(' • ');

      case 'Credit ledger':
        final rawType = (record['transaction_type'] ?? record['type'] ?? 'credit_sale')
            .toString()
            .replaceAll('_', ' ');
        final typeLabel = _titleCase(rawType);
        final note = (record['note'] ?? record['remarks'])?.toString().trim() ?? '';
        final date = _formatShortDate(record['created_at']);
        final parts = <String>[
          typeLabel,
          if (note.isNotEmpty) note else if (date.isNotEmpty) date,
        ];
        return parts.join(' • ');

      case 'Branches':
        final parts = <String>[
          if ((record['code']?.toString().trim().isNotEmpty ?? false))
            record['code'].toString().trim(),
          if ((record['phone']?.toString().trim().isNotEmpty ?? false))
            record['phone'].toString().trim(),
          if ((record['address']?.toString().trim().isNotEmpty ?? false))
            record['address'].toString().trim(),
        ];
        return parts.isNotEmpty ? parts.take(2).join(' • ') : _formatStatusText(record['status']);

      case 'Roles':
        return record['description']?.toString().trim().isNotEmpty == true
            ? record['description'].toString().trim()
            : 'System role';

      case 'Users':
        final role = record['role_name']?.toString() ?? 'Cashier';
        final phone = record['phone']?.toString().trim() ?? '';
        return phone.isNotEmpty ? '$role • $phone' : role;

      case 'POS sales':
        final customer = record['customer_name']?.toString().trim().isNotEmpty == true
            ? record['customer_name'].toString().trim()
            : 'Walk-in customer';
        final method = _titleCase((record['payment_method'] ?? 'Cash').toString());
        final cashier = record['cashier_name']?.toString().trim() ?? '';
        return cashier.isNotEmpty
            ? '$customer • $method • $cashier'
            : '$customer • $method';

      default:
        final preferred = [
          'product_code',
          'sku',
          'code',
          'role_name',
          'phone',
          'email',
          'description',
          'note',
          'remarks',
          'created_at',
        ];
        final parts = <String>[];
        for (final key in preferred) {
          final value = record[key];
          if (value != null && value.toString().trim().isNotEmpty) {
            final text = key.endsWith('_at') ? _formatShortDate(value) : _display(value);
            parts.add(text);
          }
          if (parts.length == 2) break;
        }
        return parts.isNotEmpty ? parts.join(' • ') : _formatStatusText(record['status']);
    }
  }

  String _trailingFor(Map<String, dynamic> record) {
    switch (_activeTab) {
      case 'Products':
        return _formatMoneyShort(record['selling_price'] ?? record['price']);
      case 'Stocks':
        final qty = record['stock_quantity'] ?? record['stock'] ?? 0;
        final unit = record['unit_name']?.toString().trim() ?? '';
        return unit.isNotEmpty ? '$qty $unit' : 'Qty: $qty';
      case 'Categories':
      case 'Brands':
      case 'Suppliers':
      case 'Branches':
      case 'Users':
        return _formatStatusText(record['status']);
      case 'Units':
        return record['short_name']?.toString() ?? '';
      case 'Product suppliers':
        return _formatMoneyShort(record['supplier_price']);
      case 'Batches':
        return 'Qty: ${record['quantity'] ?? 0}';
      case 'Images':
        return 'Image';
      case 'Taxes':
        final rate = record['rate'] ?? record['percentage'] ?? 0;
        return '$rate%';
      case 'Discounts':
        final type = (record['type'] ?? 'percentage').toString().toLowerCase();
        final val = record['value'] ?? 0;
        return type.contains('percent') ? '$val%' : _formatMoneyShort(val);
      case 'Variants':
        return _formatMoneyShort(record['price']);
      case 'Customers':
        final bal = record['balance'] is num
            ? (record['balance'] as num).toDouble()
            : (double.tryParse(record['balance']?.toString() ?? '') ?? 0);
        return bal > 0 ? 'Due ${_formatMoneyShort(bal)}' : 'Clear';
      case 'Credit ledger':
        return _formatMoneyShort(record['amount']);
      case 'Roles':
        return '';
      case 'POS sales':
        return _formatMoneyShort(record['total'] ?? record['grand_total']);
      default:
        return '';
    }
  }

  String _stockProductName(Map<String, dynamic> record) {
    final direct = _firstValue(record, ['product_name', 'product', 'name', 'item_name']);
    if (direct is Map) return _nestedName(direct);
    if (direct != null) return _display(direct);
    final product = record['product'];
    if (product is Map) return _nestedName(product);
    return 'Product #${_display(record['product_id'])}';
  }

  String _stockProductCode(Map<String, dynamic> record) {
    final direct = _firstValue(record, ['product_code', 'sku', 'barcode', 'code']);
    if (direct != null) return _display(direct);
    final product = record['product'];
    if (product is Map) {
      final code = _firstValue(Map<String, dynamic>.from(product), ['product_code', 'sku', 'barcode', 'code']);
      if (code != null) return _display(code);
    }
    return '-';
  }

  String _stockMovementType(Map<String, dynamic> record) {
    return _display(_firstValue(record, ['type', 'movement_type', 'method'])).toLowerCase();
  }

  String _stockReference(Map<String, dynamic> record) {
    return _display(_firstValue(record, ['reference_no', 'reference', 'reference_id']));
  }

  @override
  Widget build(BuildContext context) {
    final resource = _activeResource;
    return AppBackScope(
      fallbackRoute: '/mainNavigation',
      child: Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        body: SafeArea(
          child: Column(
            children: [
              const ManagementHeader(),
              ManagementTabs(
                tabs: _tabs, activeTab: _activeTab,
                onChanged: (value) { setState(() => _activeTab = value); _loadActiveTab(); },
              ),
              Expanded(
                child: RefreshIndicator(
                  onRefresh: _loadActiveTab,
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 18),
                    children: [
                      _SectionTitle(title: resource.tab),
                      const SizedBox(height: 12),
                      ManagementOptionCard(
                        icon: resource.icon,
                        title: context.tr(resource.tab.toLowerCase().replaceAll(' ', '_')),
                        subtitle: context.tr('${resource.tab.toLowerCase().replaceAll(' ', '_')}_subtitle'),
                        value: resource.kind == _ResourceKind.report
                            ? '9 ${context.tr('reports')}'
                            : resource.kind == _ResourceKind.settings
                                ? context.tr('settings')
                                : '${_records.length} ${context.tr('rows')}',
                        color: resource.color,
                      ),
                      if (_error != null) _ApiNotice(message: _error!),
                      if (_isLoading) const _LoadingCard(),
                      ..._buildSection(resource),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _buildSection(_ResourceConfig resource) {
    if (resource.kind == _ResourceKind.settings) return _settingsCards();
    if (resource.kind == _ResourceKind.report) return _reportCards();
    if (resource.tab == 'Stock movements') return _stockMovementCards(resource);
    return [
      if (resource.canCreate) ...[
        SizedBox(
          width: double.infinity,
          child: ElevatedButton.icon(
            onPressed: () => _showForm(resource), icon: const Icon(Icons.add),
            label: Text('${context.tr('add')} ${context.tr(resource.tab.toLowerCase().replaceAll(' ', '_'))}'),
            style: ElevatedButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.primary, foregroundColor: Theme.of(context).colorScheme.onPrimary,
              padding: const EdgeInsets.symmetric(vertical: 13), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
          ),
        ),
        const SizedBox(height: 12),
      ],
      if (!_isLoading && _records.isEmpty) _EmptyCard(title: '${context.tr('no')} ${context.tr(resource.tab.toLowerCase().replaceAll(' ', '_'))} ${context.tr('found')}', subtitle: context.tr('pull_to_refresh_or_add')),
      ..._records.map((record) => _ResourceActionCard(
        icon: resource.icon, title: _titleFor(record), subtitle: _subtitleFor(record), trailing: _trailingFor(record),
        onView: () => _showDetails(resource, record),
        onEdit: resource.canEdit ? () => _showForm(resource, record: record) : null,
        onDelete: resource.canDelete ? () => _deleteRecord(resource, record) : null,
        extraAction: resource.canUpdateStatus ? IconButton(tooltip: 'Update status', onPressed: () => _updateSaleStatus(record), icon: const Icon(Icons.flag_outlined, color: _blue)) : null,
      )),
    ];
  }

  List<Widget> _stockMovementCards(_ResourceConfig resource) {
    final query = _stockMovementSearch.trim().toLowerCase();
    final filtered = query.isEmpty ? _records : _records.where((record) {
      return [_stockProductName(record), _stockProductCode(record), _stockMovementType(record), _stockReference(record), _display(record['remarks'])].any((v) => v.toLowerCase().contains(query));
    }).toList();
    return [
      _StockMovementPanel(
        records: filtered, allRecords: _records, endpoint: resource.endpoint, searchText: _stockMovementSearch, isLoading: _isLoading,
        onSearchChanged: (value) => setState(() => _stockMovementSearch = value),
        onAdd: () => _showForm(resource), onView: (record) => _showDetails(resource, record),
        onEdit: resource.canEdit ? (record) => _showForm(resource, record: record) : null,
        onDelete: resource.canDelete ? (record) => _deleteRecord(resource, record) : null,
      ),
      if (!_isLoading && _records.isEmpty) const Padding(padding: EdgeInsets.only(top: 12), child: _EmptyCard(title: 'No stock movements found', subtitle: 'Use Add movement to record inventory in or out.')),
    ];
  }

  List<Widget> _reportCards() {
    final reports = [
      _ReportConfig('Dashboard', ApiRoutes.dashboard, Icons.space_dashboard_outlined, 'Metrics, chart, cashier summaries and recent sales'),
      _ReportConfig('Summary', ApiRoutes.reportSummary, Icons.dashboard_outlined, 'Today at a glance'),
      _ReportConfig('Sales', ApiRoutes.reportSales, Icons.receipt_long, 'Bills, totals and sale status'),
      _ReportConfig('Cashiers', ApiRoutes.reportCashiers, Icons.badge_outlined, 'Performance by cashier'),
      _ReportConfig('Products', ApiRoutes.reportProducts, Icons.inventory_2_outlined, 'Product movement and value'),
      _ReportConfig('Items', ApiRoutes.reportItems, Icons.list_alt_outlined, 'Line items sold'),
      _ReportConfig('Inventory', ApiRoutes.reportInventory, Icons.warehouse_outlined, 'Stock position and alerts'),
      _ReportConfig('Payments', ApiRoutes.reportPayments, Icons.payments_outlined, 'Cash, card and other payments'),
      _ReportConfig('Tax discounts', ApiRoutes.reportTaxDiscounts, Icons.percent, 'Taxes, discounts and adjustments'),
      _ReportConfig('Credit', ApiRoutes.reportCredit, Icons.account_balance_wallet_outlined, 'Customer credit and balances'),
    ];
    return [
      _QueryHintCard(),
      const SizedBox(height: 12),
      ...reports.map((report) {
        final isSelected = report.endpoint == _activeReportEndpoint;
        return Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Column(
            children: [
              _ReportPickerCard(
                report: report,
                selected: isSelected,
                onTap: () => _toggleReport(report.endpoint, label: report.label),
              ),
              if (isSelected) ...[
                const SizedBox(height: 16),
                _ReportFilterBar(
                  selectedFilter: _reportDateFilter,
                  customRange: _customDateRange,
                  onFilterChanged: (filter) {
                    setState(() => _reportDateFilter = filter);
                    _loadReport(_activeReportEndpoint, label: _activeReportLabel);
                  },
                  onCustomRangePicked: (range) {
                    setState(() {
                      _reportDateFilter = 'Custom';
                      _customDateRange = range;
                    });
                    _loadReport(_activeReportEndpoint, label: _activeReportLabel);
                  },
                ),
                const SizedBox(height: 12),
                if (_reportPayload != null)
                  _ReportPayloadCard(
                    title: _activeReportLabel,
                    endpoint: _activeReportEndpoint,
                    payload: _reportPayload!,
                    onDownloadPdf: () => _downloadReportPdf(),
                    onDownloadExcel: () => _downloadReportExcel(),
                    dateFilter: _reportDateFilter,
                  ),
              ],
            ],
          ),
        );
      }),
    ];
  }

  List<Widget> _settingsCards() {
    final cards = [
      _SettingsEndpointConfig('General', ApiRoutes.posSettings, Icons.settings_outlined),
      _SettingsEndpointConfig('Payment methods', ApiRoutes.posSettingsPaymentMethods, Icons.payments_outlined),
      _SettingsEndpointConfig('Receipt', ApiRoutes.posSettingsReceipt, Icons.receipt_long),
      _SettingsEndpointConfig('Discount rules', ApiRoutes.posSettingsDiscountRules, Icons.discount_outlined),
    ];
    final languageProvider = Provider.of<LanguageProvider>(context);
    final locale = languageProvider.locale;

    return [
      ...cards.map((config) {
        final payload = _settingsPayloads[config.title] ?? const {};
        return _SettingsApiCard(icon: config.icon, title: config.title, endpoint: config.endpoint, payload: payload, onEdit: () => _editSettingsEndpoint(config.title, config.endpoint, payload));
      }),
      _SettingsTile(
        icon: Icons.language_outlined,
        title: context.tr('language'),
        subtitle: locale.languageCode == 'en' ? context.tr('english') : context.tr('sinhala'),
        trailing: DropdownButton<String>(
          value: locale.languageCode,
          underline: const SizedBox(),
          items: [
            DropdownMenuItem(value: 'en', child: Text(context.tr('english'))),
            DropdownMenuItem(value: 'si', child: Text(context.tr('sinhala'))),
          ],
          onChanged: (val) {
            if (val != null) {
              languageProvider.setLanguage(Locale(val));
            }
          },
        ),
      ),
      _SettingsTile(icon: Icons.sync, title: 'API sync', subtitle: 'Uses /api catalog, stock, sales, settings and report APIs', trailing: const Icon(Icons.verified, color: _green)),
    ];
  }
}

enum _ResourceKind { crud, report, settings }

class _ResourceConfig {
  final String tab; final String title; final String subtitle; final String endpoint; final IconData icon; final Color color; final List<_FieldConfig> fields; final List<Map<String, dynamic>> sample; final _ResourceKind kind; final bool canCreate; final bool canEdit; final bool canDelete; final bool canUpdateStatus;
  const _ResourceConfig({required this.tab, required this.title, required this.subtitle, required this.endpoint, required this.icon, required this.color, required this.fields, required this.sample, this.canCreate = true, this.canEdit = true, this.canDelete = true, this.canUpdateStatus = false}) : kind = _ResourceKind.crud;
   _ResourceConfig.report() : tab = 'Reports', title = 'POS reports', subtitle = 'Sales, cashiers, products, items, inventory, payments, tax and credit.', endpoint = '', icon = Icons.bar_chart, color = Color(0xFF2F80ED), fields = const [], sample = const [], kind = _ResourceKind.report, canCreate = false, canEdit = false, canDelete = false, canUpdateStatus = false;
   _ResourceConfig.settings() : tab = 'Settings', title = 'POS settings', subtitle = 'Payment methods, discount rules and receipt settings.', endpoint = '', icon = Icons.settings_outlined, color = Color(0xFF111827), fields = const [], sample = const [], kind = _ResourceKind.settings, canCreate = false, canEdit = false, canDelete = false, canUpdateStatus = false;
}

class _FieldConfig {
  final String key; final String label; final TextInputType keyboardType; final bool required; final String? lookupEndpoint; final List<_FieldOption> options;
  const _FieldConfig(this.key, this.label, {this.keyboardType = TextInputType.text, this.required = false, this.lookupEndpoint, this.options = const []});
}

class _FieldOption { final String value; final String label; const _FieldOption(this.value, this.label); }

class _LookupOption { final String value; final String label; const _LookupOption({required this.value, required this.label}); }

class _ReportConfig { final String label; final String endpoint; final IconData icon; final String description; const _ReportConfig(this.label, this.endpoint, this.icon, this.description); }

class _SettingsEndpointConfig { final String title; final String endpoint; final IconData icon; const _SettingsEndpointConfig(this.title, this.endpoint, this.icon); }

enum _SettingFieldType { text, number, boolean }

class _SettingFieldConfig { final String key; final String label; final _SettingFieldType type; final String fallback; final bool boolFallback; const _SettingFieldConfig(this.key, this.label, {this.type = _SettingFieldType.text, this.fallback = '', this.boolFallback = false}); }

class _SectionTitle extends StatelessWidget {
  final String title;
  const _SectionTitle({required this.title});
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Text(context.tr(title.toLowerCase().replaceAll(' ', '_')),
        style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w900,
            color: theme.colorScheme.onSurface));
  }
}

class _ApiNotice extends StatelessWidget {
  final String message; const _ApiNotice({required this.message});
  @override Widget build(BuildContext context) {
    final theme = Theme.of(context); final isDark = theme.brightness == Brightness.dark;
    return Container(
      margin: const EdgeInsets.only(bottom: 12), padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: isDark ? const Color(0xFF78350F).withValues(alpha: 0.2) : const Color(0xFFFFFBEB), borderRadius: BorderRadius.circular(8), border: material.Border.all(color: isDark ? const Color(0xFF92400E).withValues(alpha: 0.4) : const Color(0xFFFDE68A))),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [ Icon(Icons.info_outline, color: isDark ? const Color(0xFFFBBF24) : const Color(0xFFF59E0B), size: 20), const SizedBox(width: 8), Expanded(child: Text(message, style: TextStyle(color: isDark ? const Color(0xFFFDE68A) : const Color(0xFF92400E), fontSize: 12, fontWeight: FontWeight.w700))) ]),
    );
  }
}

class _LoadingCard extends StatelessWidget { const _LoadingCard(); @override Widget build(BuildContext context) { return const Padding(padding: EdgeInsets.symmetric(vertical: 18), child: Center(child: CircularProgressIndicator())); } }

class _StockMovementPanel extends StatelessWidget {
  final List<Map<String, dynamic>> records; final List<Map<String, dynamic>> allRecords; final String endpoint; final String searchText; final bool isLoading; final ValueChanged<String> onSearchChanged; final VoidCallback onAdd; final ValueChanged<Map<String, dynamic>> onView; final ValueChanged<Map<String, dynamic>>? onEdit; final ValueChanged<Map<String, dynamic>>? onDelete;
  const _StockMovementPanel({required this.records, required this.allRecords, required this.endpoint, required this.searchText, required this.isLoading, required this.onSearchChanged, required this.onAdd, required this.onView, required this.onEdit, required this.onDelete});
  @override Widget build(BuildContext context) {
    final stockIn = allRecords.where((r) => _isStockIn(_movementType(r))).fold<double>(0, (sum, r) => sum + _quantity(r).abs());
    final stockOut = allRecords.where((r) => _isStockOut(_movementType(r))).fold<double>(0, (sum, r) => sum + _quantity(r).abs());
    final adjustments = allRecords.where((r) => _movementType(r).contains('adjust')).length;
    final productCount = allRecords.map(_productIdentity).where((v) => v.isNotEmpty && v != '-').toSet().length;
    final theme = Theme.of(context); final isDark = theme.brightness == Brightness.dark;
    return Container(
      width: double.infinity, padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: theme.cardTheme.color ?? theme.colorScheme.surface, borderRadius: BorderRadius.circular(8), border: material.Border.all(color: theme.colorScheme.outline.withValues(alpha: isDark ? 0.1 : 0.2))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [ Text('Stock movements', style: TextStyle(color: theme.colorScheme.onSurface, fontWeight: FontWeight.w900, fontSize: 16)), const SizedBox(height: 4), Text('Record inventory in, sales out, returns, and stock corrections.', style: TextStyle(color: theme.colorScheme.onSurface.withValues(alpha: 0.6), fontSize: 12)) ])),
            ElevatedButton.icon(onPressed: onAdd, icon: const Icon(Icons.swap_vert, size: 18), label: const Text('Add movement'), style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF10B981), foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)))),
          ]),
          const SizedBox(height: 28),
          const Wrap(spacing: 24, runSpacing: 10, children: [ _StockPanelLink(icon: Icons.history, label: 'Movement history'), _StockPanelLink(icon: Icons.inventory_2_outlined, label: 'Remaining stock') ]),
          const SizedBox(height: 28),
          Wrap(spacing: 64, runSpacing: 18, children: [ _StockMetric(label: 'Movements', value: allRecords.length.toString()), _StockMetric(label: 'Stock in', value: '+${_formatNumber(stockIn)}'), _StockMetric(label: 'Stock out', value: '-${_formatNumber(stockOut)}') ]),
          const SizedBox(height: 28),
          Wrap(spacing: 24, runSpacing: 8, children: [ _StockInlineStat(label: 'Adjustments', value: adjustments.toString()), _StockInlineStat(label: 'Endpoint', value: '/$endpoint'), _StockInlineStat(label: 'Products tracked', value: productCount.toString()) ]),
          const SizedBox(height: 22),
          TextField(
            onChanged: onSearchChanged, style: const TextStyle(color: Color(0xFF0F172A)),
            decoration: InputDecoration(hintText: 'Search product, SKU, type, reference, or remarks', hintStyle: const TextStyle(color: Color(0xFF94A3B8)), prefixIcon: const Icon(Icons.search, color: Color(0xFF2563EB)), filled: true, fillColor: const Color(0xFFF8FAFC), border: OutlineInputBorder(borderRadius: BorderRadius.circular(6), borderSide: const BorderSide(color: Color(0xFFE5E7EB))), enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(6), borderSide: const BorderSide(color: Color(0xFFE5E7EB))), focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(6), borderSide: const BorderSide(color: Color(0xFF2563EB)))),
            controller: TextEditingController(text: searchText)..selection = TextSelection.collapsed(offset: searchText.length),
          ),
          const SizedBox(height: 14),
          if (isLoading) const LinearProgressIndicator() else _StockMovementTable(records: records, onView: onView, onEdit: onEdit, onDelete: onDelete),
        ],
      ),
    );
  }
  static bool _isStockIn(String type) => type.contains('purchase') || type.contains('return') || type.contains('in');
  static bool _isStockOut(String type) => type.contains('sale') || type.contains('out') || type.contains('damage') || type.contains('loss');
  static String _formatNumber(double value) => value == value.roundToDouble() ? value.toStringAsFixed(0) : value.toStringAsFixed(2);
}

class _StockMetric extends StatelessWidget {
  final String label; final String value; const _StockMetric({required this.label, required this.value});
  @override Widget build(BuildContext context) { final theme = Theme.of(context); return SizedBox(width: 160, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [ Text(label.toUpperCase(), style: TextStyle(color: theme.colorScheme.onSurface, fontSize: 11, fontWeight: FontWeight.w800)), const SizedBox(height: 8), Text(value, style: TextStyle(color: theme.colorScheme.onSurface, fontSize: 18, fontWeight: FontWeight.w900)) ])); }
}

class _StockInlineStat extends StatelessWidget {
  final String label; final String value; const _StockInlineStat({required this.label, required this.value});
  @override Widget build(BuildContext context) { final theme = Theme.of(context); return Text.rich(material.TextSpan(text: '$label: ', style: TextStyle(color: theme.colorScheme.onSurface.withValues(alpha: 0.6), fontSize: 12), children: [ material.TextSpan(text: value, style: TextStyle(color: theme.colorScheme.onSurface, fontWeight: FontWeight.w900)) ])); }
}

class _StockPanelLink extends StatelessWidget {
  final IconData icon; final String label; const _StockPanelLink({required this.icon, required this.label});
  @override Widget build(BuildContext context) { final theme = Theme.of(context); return Row(mainAxisSize: MainAxisSize.min, children: [ Icon(icon, color: theme.colorScheme.primary, size: 14), const SizedBox(width: 6), Text(label, style: TextStyle(color: theme.colorScheme.onSurface, fontSize: 12, fontWeight: FontWeight.w800)) ]); }
}

class _StockMovementTable extends StatelessWidget {
  final List<Map<String, dynamic>> records; final ValueChanged<Map<String, dynamic>> onView; final ValueChanged<Map<String, dynamic>>? onEdit; final ValueChanged<Map<String, dynamic>>? onDelete;
  const _StockMovementTable({required this.records, required this.onView, required this.onEdit, required this.onDelete});
  @override Widget build(BuildContext context) {
    if (records.isEmpty) return Container(width: double.infinity, padding: const EdgeInsets.all(18), decoration: BoxDecoration(color: const Color(0xFFF8FAFC), borderRadius: BorderRadius.circular(6), border: material.Border.all(color: const Color(0xFFE5E7EB))), child: const Text('No movements match the current search.', style: TextStyle(color: Color(0xFF64748B), fontWeight: FontWeight.w700)));
    final theme = Theme.of(context); final isDark = theme.brightness == Brightness.dark;
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: DataTable(
          showCheckboxColumn: false,
          headingRowColor: WidgetStateProperty.all(isDark ? theme.colorScheme.surfaceContainerHighest : const Color(0xFF102516)),
          dataRowColor: WidgetStateProperty.all(theme.cardTheme.color ?? theme.colorScheme.surface),
          headingTextStyle: TextStyle(color: isDark ? theme.colorScheme.onSurface : Colors.white, fontSize: 11, fontWeight: FontWeight.w900),
          dataTextStyle: TextStyle(color: theme.colorScheme.onSurface, fontSize: 12), columnSpacing: 36,
          columns: const [ DataColumn(label: Text('DATE')), DataColumn(label: Text('PRODUCT')), DataColumn(label: Text('TYPE')), DataColumn(label: Text('QUANTITY')), DataColumn(label: Text('STOCK AFTER')), DataColumn(label: Text('REFERENCE')), DataColumn(label: Text('REMARKS')), DataColumn(label: Text('')) ],
          rows: records.map((record) {
            final type = _movementType(record);
            return DataRow(
              onSelectChanged: (_) => onView(record),
              cells: [
                DataCell(Text(_movementDate(record))),
                DataCell(SizedBox(width: 220, child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [ Text(_productName(record), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w900)), const SizedBox(height: 2), Text(_productCode(record), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Color(0xFF64748B), fontSize: 11, fontWeight: FontWeight.w700)) ]))),
                DataCell(_MovementTypeChip(type: type)),
                DataCell(Text(_formatSignedQuantity(record), style: TextStyle(color: _quantityColor(context, type), fontWeight: FontWeight.w900))),
                DataCell(Text(_display(_firstValue(record, ['stock_after'])))),
                DataCell(Text(_reference(record))),
                DataCell(SizedBox(width: 260, child: Text(_display(record['remarks'] ?? record['note']), maxLines: 1, overflow: TextOverflow.ellipsis))),
                DataCell(Row(children: [ IconButton(tooltip: 'View movement', onPressed: () => onView(record), icon: const Icon(Icons.visibility_outlined, color: Color(0xFF2563EB), size: 18)), if (onEdit != null) IconButton(tooltip: 'Edit movement', onPressed: () => onEdit!(record), icon: const Icon(Icons.edit_outlined, color: Color(0xFF334155), size: 18)), if (onDelete != null) IconButton(tooltip: 'Delete movement', onPressed: () => onDelete!(record), icon: const Icon(Icons.delete_outline, color: Color(0xFFFCA5A5), size: 18)) ]))
              ],
            );
          }).toList(),
        ),
      ),
    );
  }
}

class _MovementTypeChip extends StatelessWidget {
  final String type; const _MovementTypeChip({required this.type});
  @override Widget build(BuildContext context) {
    final stockIn = _StockMovementPanel._isStockIn(type); final color = stockIn ? const Color(0xFF22C55E) : const Color(0xFFEF4444);
    return Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5), decoration: BoxDecoration(color: color.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(999), border: material.Border.all(color: color.withValues(alpha: 0.45))), child: Text(_titleCase(type), style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w900)));
  }
}

class _EmptyCard extends StatelessWidget {
  final String title; final String subtitle; const _EmptyCard({required this.title, required this.subtitle});
  @override Widget build(BuildContext context) { return Container(padding: const EdgeInsets.all(16), decoration: _cardDecoration(context), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [ Text(title, style: const TextStyle(fontWeight: FontWeight.w900)), const SizedBox(height: 4), Text(subtitle, style: const TextStyle(color: Color(0xFF6B7280), fontSize: 12)) ])); }
}

class _ResourceActionCard extends StatelessWidget {
  final IconData icon; final String title; final String subtitle; final String trailing; final VoidCallback onView; final VoidCallback? onEdit; final VoidCallback? onDelete; final Widget? extraAction;
  const _ResourceActionCard({required this.icon, required this.title, required this.subtitle, required this.trailing, required this.onView, required this.onEdit, required this.onDelete, this.extraAction});
  @override Widget build(BuildContext context) {
    final theme = Theme.of(context); final colorScheme = theme.colorScheme; final isDark = theme.brightness == Brightness.dark;
    return Container(
      margin: const EdgeInsets.only(bottom: 8), padding: const EdgeInsets.fromLTRB(12, 12, 12, 10), decoration: _cardDecoration(context),
      child: Column(children: [
        Row(children: [
          Container(height: 36, width: 36, decoration: BoxDecoration(color: isDark ? colorScheme.surface : Colors.white, borderRadius: BorderRadius.circular(8)), child: Icon(icon, color: isDark ? colorScheme.primary : const Color(0xFF334155), size: 20)),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [ Text(title, style: TextStyle(fontWeight: FontWeight.w800, color: colorScheme.onSurface)), const SizedBox(height: 3), Text(subtitle, style: TextStyle(color: colorScheme.onSurface.withValues(alpha: 0.6), fontSize: 12)) ])),
          Text(trailing, style: TextStyle(fontWeight: FontWeight.w800, color: colorScheme.onSurface)),
        ]),
        const Divider(height: 18),
        Row(children: [
          Expanded(child: OutlinedButton.icon(onPressed: onView, icon: const Icon(Icons.visibility_outlined, size: 18), label: const Text('View'), style: _rowButtonStyle(context))),
          const SizedBox(width: 8),
          Expanded(child: OutlinedButton.icon(onPressed: onEdit, icon: const Icon(Icons.edit_outlined, size: 18), label: const Text('Edit'), style: _rowButtonStyle(context))),
          const SizedBox(width: 8),
          Expanded(child: OutlinedButton.icon(onPressed: onDelete, icon: const Icon(Icons.delete_outline, size: 18), label: const Text('Delete'), style: OutlinedButton.styleFrom(foregroundColor: const Color(0xFFEF4444), side: BorderSide.none, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)), padding: const EdgeInsets.symmetric(vertical: 11)))),
          if (extraAction != null) extraAction!,
        ]),
      ]),
    );
  }
}

class _QueryHintCard extends StatelessWidget {
  @override Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(14), decoration: _cardDecoration(context),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(Icons.insights_outlined, color: theme.colorScheme.primary, size: 22),
        const SizedBox(width: 10),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [ Text('Choose a report to review', style: TextStyle(color: theme.colorScheme.onSurface, fontWeight: FontWeight.w800, fontSize: 15)), const SizedBox(height: 4), Text('Tap a report card below. Filters such as date range, branch, cashier, customer, product, category, payment method and status can be sent by the API.', style: TextStyle(color: theme.colorScheme.onSurface.withValues(alpha: 0.6), fontWeight: FontWeight.w500, fontSize: 12, height: 1.35)) ])),
      ]),
    );
  }
}

class _ReportPickerCard extends StatelessWidget {
  final _ReportConfig report; final bool selected; final VoidCallback onTap;
  const _ReportPickerCard({required this.report, required this.selected, required this.onTap});
  @override Widget build(BuildContext context) {
    final theme = Theme.of(context); final colorScheme = theme.colorScheme; final isDark = theme.brightness == Brightness.dark;
    return Material(
      color: selected ? (isDark ? colorScheme.primary.withValues(alpha: 0.2) : const Color(0xFFDBEAFE)) : (isDark ? colorScheme.surfaceContainerHighest : const Color(0xFFEAF1FB)),
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        onTap: onTap, borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.all(13),
          child: Row(children: [
            Container(height: 40, width: 40, decoration: BoxDecoration(color: isDark ? colorScheme.surface : Colors.white, borderRadius: BorderRadius.circular(8)), child: Icon(report.icon, color: colorScheme.primary)),
            const SizedBox(width: 12),
            Expanded(child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [ Text(report.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: colorScheme.onSurface, fontWeight: FontWeight.w800)), const SizedBox(height: 4), Text(report.description, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: colorScheme.onSurface.withValues(alpha: 0.6), fontSize: 12, height: 1.2)) ])),
            const SizedBox(width: 8),
            Icon(selected ? Icons.check_circle : Icons.chevron_right, color: selected ? colorScheme.primary : colorScheme.onSurface.withValues(alpha: 0.4), size: 20),
          ]),
        ),
      ),
    );
  }
}

class _ReportFilterBar extends StatelessWidget {
  final String selectedFilter; final DateTimeRange? customRange; final ValueChanged<String> onFilterChanged; final ValueChanged<DateTimeRange?> onCustomRangePicked;
  const _ReportFilterBar({required this.selectedFilter, required this.customRange, required this.onFilterChanged, required this.onCustomRangePicked});
  @override Widget build(BuildContext context) {
    final theme = Theme.of(context); final filters = ['All', 'Daily', 'Weekly', 'Monthly', 'Yearly'];
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(padding: const EdgeInsets.only(left: 4, bottom: 8), child: Text('FILTER BY DATE', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: theme.colorScheme.onSurface.withValues(alpha: 0.6), letterSpacing: 0.5))),
      SingleChildScrollView(scrollDirection: Axis.horizontal, child: Row(children: [
        ...filters.map((filter) {
          final selected = selectedFilter == filter;
          return Padding(padding: const EdgeInsets.only(right: 8), child: ChoiceChip(label: Text(filter), selected: selected, onSelected: (val) { if (val) onFilterChanged(filter); }, selectedColor: theme.colorScheme.primary, labelStyle: TextStyle(color: selected ? theme.colorScheme.onPrimary : theme.colorScheme.onSurface, fontWeight: selected ? FontWeight.bold : FontWeight.normal, fontSize: 12)));
        }),
        Padding(padding: const EdgeInsets.only(right: 8), child: ChoiceChip(label: Row(mainAxisSize: MainAxisSize.min, children: [ const Icon(Icons.calendar_month_outlined, size: 14), const SizedBox(width: 4), Text(selectedFilter == 'Custom' && customRange != null ? '${customRange!.start.toString().split(' ')[0]} - ${customRange!.end.toString().split(' ')[0]}' : 'Custom Range') ]), selected: selectedFilter == 'Custom', onSelected: (val) async {
          final picked = await showDateRangePicker(context: context, firstDate: DateTime(2020), lastDate: DateTime.now().add(const Duration(days: 1)), initialDateRange: customRange);
          if (picked != null) onCustomRangePicked(picked);
        }, selectedColor: theme.colorScheme.primary, labelStyle: TextStyle(color: selectedFilter == 'Custom' ? theme.colorScheme.onPrimary : theme.colorScheme.onSurface, fontWeight: selectedFilter == 'Custom' ? FontWeight.bold : FontWeight.normal, fontSize: 12))),
      ])),

    ]);
  }
}

class _ReportPayloadCard extends StatelessWidget {
  final String title;
  final String endpoint;
  final Map<String, dynamic> payload;
  final VoidCallback onDownloadPdf;
  final VoidCallback onDownloadExcel;
  final String dateFilter;

  const _ReportPayloadCard({
    required this.title,
    required this.endpoint,
    required this.payload,
    required this.onDownloadPdf,
    required this.onDownloadExcel,
    required this.dateFilter,
  });

  @override
  Widget build(BuildContext context) {
    final entries = payload.entries.where((entry) {
      final key = entry.key.toLowerCase();
      if (key.contains('recent')) return false;
      if (dateFilter == 'Daily' || dateFilter == 'All') return true;
      // For Monthly/Yearly, hide detailed "list" sections
      // but keep the aggregation sections.
      if (key.contains('list') || key.contains('item')) {
        return false;
      }
      return true;
    }).toList();

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: _cardDecoration(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.summarize_outlined, color: Color(0xFF2563EB)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '$title report',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Download Excel',
                onPressed: onDownloadExcel,
                icon: const Icon(Icons.table_chart_outlined, color: Colors.green),
              ),
              IconButton(
                tooltip: 'Download PDF',
                onPressed: onDownloadPdf,
                icon: const Icon(Icons.picture_as_pdf_outlined, color: Colors.red),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            endpoint,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Color(0xFF64748B), fontSize: 12),
          ),
          const SizedBox(height: 16),
          ...entries.map((entry) => _ReportSection(
                label: _sectionLabel(entry.key),
                value: entry.value,
              )),
        ],
      ),
    );
  }

  String _sectionLabel(String key) {
    if (dateFilter == 'Daily') return key;
    if (key.toLowerCase().contains('daily')) {
      return key.toLowerCase().replaceAll('daily', dateFilter.toLowerCase());
    }
    return key;
  }
}

class _ReportSection extends StatelessWidget {
  final String label; final dynamic value; const _ReportSection({required this.label, required this.value});
  @override Widget build(BuildContext context) {
    final theme = Theme.of(context); final isDark = theme.brightness == Brightness.dark;
    if (value is List) {
      final rows = value.whereType<Map>().toList();
      if (rows.isEmpty) return const SizedBox.shrink();
      final keys = rows.first.keys.where((k) {
        final key = k.toString().toLowerCase();
        return key != 'id' &&
            !key.endsWith('_id') &&
            key != 'sync_status' &&
            key != 'password' &&
            key != 'items';
      }).toList();
      if (keys.isEmpty) return const SizedBox.shrink();
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Text(_prettyLabel(label).toUpperCase(), style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13, color: theme.colorScheme.primary))),
        ClipRRect(borderRadius: BorderRadius.circular(8), child: SingleChildScrollView(scrollDirection: Axis.horizontal, child: DataTable(headingRowColor: WidgetStateProperty.all(isDark ? theme.colorScheme.surfaceContainerHighest : const Color(0xFF102516)), headingTextStyle: TextStyle(color: isDark ? theme.colorScheme.onSurface : Colors.white, fontSize: 11, fontWeight: FontWeight.w900), columns: keys.map<DataColumn>((k) => DataColumn(label: Text(_prettyLabel(k.toString()).toUpperCase()))).toList(), rows: rows.map<DataRow>((row) => DataRow(cells: keys.map<DataCell>((k) => DataCell(Text(_simpleDisplay(row[k])))).toList())).toList()))),
        const SizedBox(height: 20),
      ]);
    }
    if (value is Map) {
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Text(_prettyLabel(label).toUpperCase(), style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13, color: theme.colorScheme.primary))),
        ...value.entries.map((e) => _DetailRow(label: _prettyLabel(e.key.toString()), value: _simpleDisplay(e.value))),
        const SizedBox(height: 12),
      ]);
    }
    return _DetailRow(label: _prettyLabel(label), value: _simpleDisplay(value));
  }
}

class _SmallReportTile extends StatelessWidget {
  final String title; final String? subtitle; const _SmallReportTile({required this.title, this.subtitle});
  @override Widget build(BuildContext context) {
    final theme = Theme.of(context); final isDark = theme.brightness == Brightness.dark;
    return Container(
      width: double.infinity, margin: const EdgeInsets.only(bottom: 8), padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(color: theme.cardTheme.color ?? theme.colorScheme.surface, borderRadius: BorderRadius.circular(8), border: material.Border.all(color: theme.colorScheme.outline.withValues(alpha: isDark ? 0.1 : 0.2))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [ Text(title, style: const TextStyle(fontWeight: FontWeight.w800)), if (subtitle != null && subtitle!.isNotEmpty) ...[ const SizedBox(height: 3), Text(subtitle!, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: theme.colorScheme.onSurface.withValues(alpha: 0.6), fontSize: 12)) ] ]),
    );
  }
}

class _SettingsApiCard extends StatelessWidget {
  final IconData icon; final String title; final String endpoint; final Map<String, dynamic> payload; final VoidCallback onEdit;
  const _SettingsApiCard({required this.icon, required this.title, required this.endpoint, required this.payload, required this.onEdit});
  @override Widget build(BuildContext context) {
    final preview = payload.isEmpty ? 'No settings loaded yet' : const JsonEncoder.withIndent('  ').convert(payload);
    return Container(
      margin: const EdgeInsets.only(bottom: 10), padding: const EdgeInsets.all(14), decoration: _cardDecoration(context),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(height: 36, width: 36, decoration: BoxDecoration(color: Theme.of(context).colorScheme.surface, borderRadius: BorderRadius.circular(8)), child: Icon(icon, color: Theme.of(context).colorScheme.primary, size: 20)),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [ Text(title, style: const TextStyle(fontWeight: FontWeight.w800)), const SizedBox(height: 3), Text(endpoint, style: TextStyle(color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6), fontSize: 12)) ])),
          IconButton(tooltip: 'Edit settings', onPressed: onEdit, icon: const Icon(Icons.edit_outlined)),
        ]),
        const SizedBox(height: 10),
        Container(width: double.infinity, padding: const EdgeInsets.all(10), decoration: BoxDecoration(color: Theme.of(context).colorScheme.surface, borderRadius: BorderRadius.circular(8), border: material.Border.all(color: Theme.of(context).colorScheme.outline.withValues(alpha: 0.1))), child: Text(preview, maxLines: 6, overflow: TextOverflow.ellipsis, style: TextStyle(color: Theme.of(context).colorScheme.onSurface, fontSize: 12, fontFamily: 'monospace'))),
      ]),
    );
  }
}

class _SettingsTile extends StatelessWidget {
  final IconData icon; final String title; final String subtitle; final Widget trailing;
  const _SettingsTile({required this.icon, required this.title, required this.subtitle, required this.trailing});
  @override Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10), padding: const EdgeInsets.all(14), decoration: _cardDecoration(context),
      child: Row(children: [
        Container(height: 36, width: 36, decoration: BoxDecoration(color: Theme.of(context).colorScheme.surface, borderRadius: BorderRadius.circular(8)), child: Icon(icon, color: Theme.of(context).colorScheme.primary, size: 20)),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [ Text(title, style: const TextStyle(fontWeight: FontWeight.w800)), const SizedBox(height: 3), Text(subtitle, style: TextStyle(color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6), fontSize: 12)) ])),
        trailing,
      ]),
    );
  }
}

class _DetailRow extends StatelessWidget {
  final String label; final String value; const _DetailRow({required this.label, required this.value});
  @override Widget build(BuildContext context) { return Padding(padding: const EdgeInsets.only(bottom: 9), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [ Expanded(child: Text(label, style: const TextStyle(color: Color(0xFF6B7280)))), const SizedBox(width: 12), Expanded(child: Text(value, textAlign: TextAlign.right, style: const TextStyle(fontWeight: FontWeight.w900))) ])); }
}

class _RecordDetailsSheet extends StatelessWidget {
  final _ResourceConfig resource;
  final Map<String, dynamic> record;
  final String Function(String key) formatLabel;
  final String Function(dynamic value) formatDisplay;
  final void Function(String label, String text) onCopy;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;

  const _RecordDetailsSheet({
    required this.resource,
    required this.record,
    required this.formatLabel,
    required this.formatDisplay,
    required this.onCopy,
    this.onEdit,
    this.onDelete,
  });

  static const _hiddenKeys = {
    'id',
    'password',
    'sync_status',
    'remarks', // shown via note on stock_movements
  };

  bool _shouldHideKey(String key) {
    final lower = key.toLowerCase();
    if (_hiddenKeys.contains(lower)) return true;
    if (lower.endsWith('_id')) return true;
    if (lower == 'category' &&
        record['category_name'] != null &&
        record['category_name'].toString().isNotEmpty) {
      return true;
    }
    if (lower == 'price' && record['selling_price'] != null) return true;
    if (lower == 'stock' && record['stock_quantity'] != null) return true;
    return false;
  }

  String _friendlyLabel(String key) {
    switch (key) {
      case 'customer_name':
        return 'Customer';
      case 'customer_phone':
        return 'Customer Phone';
      case 'product_name':
        return 'Product';
      case 'category_name':
        return 'Category';
      case 'brand_name':
        return 'Brand';
      case 'unit_name':
        return 'Unit';
      case 'supplier_name':
        return 'Supplier';
      case 'role_name':
        return 'Role';
      case 'branch_name':
        return 'Branch';
      case 'transaction_type':
        return 'Transaction Type';
      case 'is_weighted':
        return 'Weighted Item';
      default:
        return formatLabel(key);
    }
  }
  static const _moneyKeys = {
    'price',
    'selling_price',
    'cost_price',
    'wholesale_price',
    'supplier_price',
    'total',
    'grand_total',
    'subtotal',
    'tax',
    'discount',
    'paid_amount',
    'credit_amount',
    'amount',
    'credit_limit',
    'balance',
    'balance_after',
  };
  static const _percentKeys = {'tax_rate', 'discount_rate', 'rate'};
  static const _copyableKeys = {
    'barcode',
    'product_code',
    'sku',
    'invoice_number',
    'sale_no',
    'phone',
    'email',
    'batch_number',
    'code',
  };

  double _toNum(dynamic val) {
    if (val is num) return val.toDouble();
    return double.tryParse(val?.toString() ?? '') ?? 0;
  }

  String _formatMoney(dynamic val) {
    final amount = _toNum(val);
    final isWhole = amount == amount.roundToDouble();
    final formatted = isWhole
        ? amount.toStringAsFixed(0)
        : amount.toStringAsFixed(2);
    final parts = formatted.split('.');
    final intPart = parts[0].replaceAllMapped(
      RegExp(r'(\d)(?=(\d{3})+(?!\d))'),
      (m) => '${m[1]},',
    );
    return parts.length > 1 ? 'LKR $intPart.${parts[1]}' : 'LKR $intPart';
  }

  String _formatDate(String raw) {
    final dt = DateTime.tryParse(raw);
    if (dt == null) return raw;
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    return '$y-$m-$d • $hh:$mm';
  }

  String _primaryTitle() {
    if (resource.tab == 'Credit ledger') {
      final name = record['customer_name']?.toString().trim();
      if (name != null && name.isNotEmpty) return name;
    }
    if (resource.tab == 'POS sales') {
      final inv = (record['invoice_number'] ?? record['sale_no'])?.toString().trim();
      if (inv != null && inv.isNotEmpty) return inv;
    }
    if (resource.tab == 'Variants') {
      final prod = record['product_name']?.toString().trim();
      final variant = record['variant_name']?.toString().trim();
      if (prod != null && variant != null && variant.isNotEmpty) {
        return '$prod — $variant';
      }
    }
    for (final key in [
      'name',
      'customer_name',
      'product_name',
      'invoice_number',
      'sale_no',
      'variant_name',
      'batch_number',
      'company_name',
      'code',
    ]) {
      final val = record[key];
      if (val != null && val.toString().trim().isNotEmpty) {
        return val.toString().trim();
      }
    }
    return resource.title;
  }

  String _subtitle() {
    final parts = <String>[resource.tab];
    if (resource.tab == 'Credit ledger' &&
        record['customer_phone'] != null &&
        record['customer_phone'].toString().trim().isNotEmpty) {
      parts.add(record['customer_phone'].toString().trim());
    } else if (record['product_code'] != null &&
        record['product_code'].toString().trim().isNotEmpty) {
      parts.add(record['product_code'].toString().trim());
    } else if (record['barcode'] != null &&
        record['barcode'].toString().trim().isNotEmpty) {
      parts.add(record['barcode'].toString().trim());
    } else if (record['phone'] != null &&
        record['phone'].toString().trim().isNotEmpty) {
      parts.add(record['phone'].toString().trim());
    } else if (record['role_name'] != null &&
        record['role_name'].toString().trim().isNotEmpty) {
      parts.add(record['role_name'].toString().trim());
    }
    return parts.join(' • ');
  }

  ({String label, Color color})? _statusBadge() {
    if (resource.tab == 'Products' || resource.tab == 'Stocks') {
      final stock = _toNum(record['stock_quantity'] ?? record['stock']);
      final minStock = _toNum(record['minimum_stock']);
      if (stock <= 0) {
        return (label: 'Out of Stock', color: const Color(0xFFEF4444));
      }
      if (stock <= minStock) {
        return (label: 'Low Stock', color: const Color(0xFFF59E0B));
      }
      return (label: 'In Stock', color: const Color(0xFF10B981));
    }

    final rawStatus = record['status'];
    if (rawStatus == null) return null;
    final lower = rawStatus.toString().toLowerCase();
    if (lower == '1' || lower == 'true' || lower == 'active' || lower == 'completed') {
      return (
        label: lower == 'completed' ? 'Completed' : 'Active',
        color: const Color(0xFF10B981),
      );
    }
    if (lower == 'held' || lower == 'pending') {
      return (
        label: lower == 'held' ? 'Held' : 'Pending',
        color: const Color(0xFFF59E0B),
      );
    }
    if (lower == '0' || lower == 'false' || lower == 'inactive' || lower == 'cancelled') {
      return (
        label: lower == 'cancelled' ? 'Cancelled' : 'Inactive',
        color: const Color(0xFFEF4444),
      );
    }
    return (label: rawStatus.toString(), color: resource.color);
  }

  List<({String label, String value, Color color, IconData icon})> _heroMetrics() {
    if (resource.tab == 'Products' || resource.tab == 'Stocks') {
      final selling = _toNum(record['selling_price'] ?? record['price']);
      final cost = _toNum(record['cost_price']);
      final stock = _toNum(record['stock_quantity'] ?? record['stock']);
      final isWeighted = record['is_weighted'] == true ||
          record['is_weighted'] == 1 ||
          record['is_weighted']?.toString() == '1' ||
          record['is_weighted']?.toString().toLowerCase() == 'true';
      final unit = (record['unit_name']?.toString().trim().isNotEmpty ?? false)
          ? record['unit_name'].toString().trim()
          : (isWeighted ? 'kg' : 'Pcs');
      final stockText = isWeighted
          ? '${stock.toStringAsFixed(2)} $unit'
          : '${stock == stock.roundToDouble() ? stock.toInt() : stock} $unit';
      return [
        (
          label: 'Selling Price',
          value: _formatMoney(selling),
          color: const Color(0xFF10B981),
          icon: Icons.sell_outlined,
        ),
        (
          label: 'Stock',
          value: stockText,
          color: stock <= 0 ? const Color(0xFFEF4444) : const Color(0xFF2F80ED),
          icon: Icons.inventory_2_outlined,
        ),
        (
          label: 'Cost Price',
          value: _formatMoney(cost),
          color: const Color(0xFF8B5CF6),
          icon: Icons.payments_outlined,
        ),
      ];
    }

    if (resource.tab == 'POS sales') {
      final total = _toNum(record['total']);
      final paid = _toNum(record['paid_amount']);
      final credit = _toNum(record['credit_amount']);
      return [
        (
          label: 'Total',
          value: _formatMoney(total),
          color: const Color(0xFF10B981),
          icon: Icons.receipt_long_outlined,
        ),
        (
          label: 'Paid',
          value: _formatMoney(paid > 0 || credit > 0 ? paid : total),
          color: const Color(0xFF2F80ED),
          icon: Icons.check_circle_outline,
        ),
        (
          label: 'Credit Due',
          value: _formatMoney(credit),
          color: credit > 0 ? const Color(0xFFF59E0B) : const Color(0xFF6B7280),
          icon: Icons.account_balance_wallet_outlined,
        ),
      ];
    }

    if (resource.tab == 'Customers') {
      final limit = _toNum(record['credit_limit']);
      final balance = _toNum(record['balance']);
      final available = (limit - balance).clamp(0.0, double.infinity);
      return [
        (
          label: 'Credit Limit',
          value: _formatMoney(limit),
          color: const Color(0xFF2F80ED),
          icon: Icons.credit_score_outlined,
        ),
        (
          label: 'Balance Due',
          value: _formatMoney(balance),
          color: balance > 0 ? const Color(0xFFF59E0B) : const Color(0xFF10B981),
          icon: Icons.account_balance_wallet_outlined,
        ),
        (
          label: 'Available',
          value: _formatMoney(available),
          color: const Color(0xFF10B981),
          icon: Icons.savings_outlined,
        ),
      ];
    }

    if (resource.tab == 'Credit ledger') {
      return [
        (
          label: 'Amount',
          value: _formatMoney(record['amount']),
          color: const Color(0xFFF59E0B),
          icon: Icons.payments_outlined,
        ),
        (
          label: 'Balance After',
          value: _formatMoney(record['balance_after']),
          color: const Color(0xFF2F80ED),
          icon: Icons.account_balance_outlined,
        ),
      ];
    }

    if (resource.tab == 'Stock movements') {
      final qty = _toNum(record['quantity']);
      final type = (record['type'] ?? 'movement').toString().toUpperCase();
      return [
        (
          label: 'Movement Type',
          value: type,
          color: type == 'SALE' ? const Color(0xFFEF4444) : const Color(0xFF10B981),
          icon: Icons.swap_vert,
        ),
        (
          label: 'Quantity',
          value: qty == qty.roundToDouble() ? '${qty.toInt()}' : qty.toStringAsFixed(2),
          color: const Color(0xFF2F80ED),
          icon: Icons.numbers,
        ),
      ];
    }

    return const [];
  }

  List<Map<String, dynamic>> _parsedSaleItems() {
    final raw = record['items'];
    if (raw is List) {
      return raw.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
    }
    if (raw is String && raw.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          return decoded
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList();
        }
      } catch (_) {}
    }
    return const [];
  }

  IconData _iconForKey(String key) {
    if (key.contains('phone')) return Icons.phone_outlined;
    if (key.contains('email')) return Icons.email_outlined;
    if (key.contains('address')) return Icons.location_on_outlined;
    if (key.contains('barcode') || key.contains('sku') || key.contains('code')) {
      return Icons.qr_code_2;
    }
    if (key.contains('price') ||
        key.contains('total') ||
        key.contains('amount') ||
        key.contains('balance') ||
        key.contains('credit') ||
        key.contains('tax') ||
        key.contains('discount')) {
      return Icons.payments_outlined;
    }
    if (key.contains('stock') || key.contains('quantity')) {
      return Icons.inventory_2_outlined;
    }
    if (key.contains('category')) return Icons.category_outlined;
    if (key.contains('brand')) return Icons.workspace_premium_outlined;
    if (key.contains('unit')) return Icons.straighten;
    if (key.contains('weight')) return Icons.scale_outlined;
    if (key.contains('date') || key.endsWith('_at')) {
      return Icons.schedule_outlined;
    }
    if (key.contains('payment')) return Icons.credit_card_outlined;
    if (key.contains('cashier') || key.contains('customer') || key.contains('user')) {
      return Icons.person_outline;
    }
    if (key.contains('note') || key.contains('description')) {
      return Icons.notes_outlined;
    }
    if (key == 'status') return Icons.verified_outlined;
    return Icons.label_outline;
  }

  String _formatFieldValue(String key, dynamic val) {
    if (val == null || val.toString().trim().isEmpty) return '—';
    if (key == 'is_weighted') {
      final lower = val.toString().toLowerCase();
      return (lower == '1' || lower == 'true' || lower == 'yes') ? 'Yes' : 'No';
    }
    if (key == 'status') {
      final lower = val.toString().toLowerCase();
      if (lower == '1' || lower == 'true') return 'Active';
      if (lower == '0' || lower == 'false') return 'Inactive';
      return val.toString()[0].toUpperCase() + val.toString().substring(1);
    }
    if (key == 'role_id') {
      final id = int.tryParse(val.toString());
      if (id == 1) return 'Super Admin';
      if (id == 2) return 'Cashier';
    }
    if (_moneyKeys.contains(key)) {
      return _formatMoney(val);
    }
    if (_percentKeys.contains(key)) {
      final numVal = _toNum(val);
      return numVal == numVal.roundToDouble()
          ? '${numVal.toInt()}%'
          : '${numVal.toStringAsFixed(1)}%';
    }
    if (key.endsWith('_at') || key.contains('date')) {
      return _formatDate(val.toString());
    }
    if (key == 'transaction_type' || key == 'type') {
      final cleaned = val.toString().replaceAll('_', ' ').trim();
      return cleaned.isEmpty ? '—' : _titleCase(cleaned);
    }
    if (key == 'payment_method') {
      final s = val.toString();
      return s.isEmpty ? '—' : '${s[0].toUpperCase()}${s.substring(1)}';
    }
    return formatDisplay(val);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final badge = _statusBadge();
    final heroMetrics = _heroMetrics();
    final saleItems = resource.tab == 'POS sales' ? _parsedSaleItems() : const <Map<String, dynamic>>[];

    final detailEntries = record.entries.where((entry) {
      if (_shouldHideKey(entry.key)) return false;
      if (entry.key == 'items' && saleItems.isNotEmpty) return false;
      return true;
    }).toList();

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.72,
      maxChildSize: 0.94,
      minChildSize: 0.42,
      builder: (_, scrollController) {
        return Container(
          decoration: BoxDecoration(
            color: theme.scaffoldBackgroundColor,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.2),
                blurRadius: 24,
                offset: const Offset(0, -6),
              ),
            ],
          ),
          child: SafeArea(
            top: false,
            child: Column(
              children: [
                // Drag handle
                Padding(
                  padding: const EdgeInsets.only(top: 10, bottom: 6),
                  child: Container(
                    width: 42,
                    height: 4.5,
                    decoration: BoxDecoration(
                      color: colors.onSurface.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(99),
                    ),
                  ),
                ),

                // Header section
                Container(
                  padding: const EdgeInsets.fromLTRB(20, 10, 12, 16),
                  decoration: BoxDecoration(
                    border: material.Border(
                      bottom: BorderSide(
                        color: theme.dividerColor.withValues(alpha: 0.6),
                      ),
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          color: resource.color.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(14),
                          border: material.Border.all(
                            color: resource.color.withValues(alpha: 0.28),
                          ),
                        ),
                        child: Icon(resource.icon, color: resource.color, size: 24),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _primaryTitle(),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 19,
                                fontWeight: FontWeight.w900,
                                color: colors.onSurface,
                                height: 1.2,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Wrap(
                              spacing: 8,
                              runSpacing: 4,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(
                                  _subtitle(),
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                    color: colors.onSurface.withValues(alpha: 0.6),
                                  ),
                                ),
                                if (badge != null)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 2.5,
                                    ),
                                    decoration: BoxDecoration(
                                      color: badge.color.withValues(alpha: 0.14),
                                      borderRadius: BorderRadius.circular(99),
                                      border: material.Border.all(
                                        color: badge.color.withValues(alpha: 0.35),
                                      ),
                                    ),
                                    child: Text(
                                      badge.label,
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w800,
                                        color: badge.color,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: context.tr('close'),
                        onPressed: () => Navigator.pop(context),
                        icon: Icon(
                          Icons.close_rounded,
                          color: colors.onSurface.withValues(alpha: 0.65),
                        ),
                      ),
                    ],
                  ),
                ),

                // Scrollable body
                Expanded(
                  child: ListView(
                    controller: scrollController,
                    padding: const EdgeInsets.fromLTRB(18, 16, 18, 20),
                    children: [
                      // Hero KPI summary cards
                      if (heroMetrics.isNotEmpty) ...[
                        Row(
                          children: heroMetrics.asMap().entries.map((e) {
                            final idx = e.key;
                            final metric = e.value;
                            return Expanded(
                              child: Container(
                                margin: EdgeInsets.only(
                                  right: idx < heroMetrics.length - 1 ? 10 : 0,
                                ),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 12,
                                ),
                                decoration: BoxDecoration(
                                  color: theme.cardColor,
                                  borderRadius: BorderRadius.circular(14),
                                  border: material.Border.all(
                                    color: metric.color.withValues(
                                      alpha: isDark ? 0.35 : 0.25,
                                    ),
                                  ),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Icon(
                                          metric.icon,
                                          size: 14,
                                          color: metric.color,
                                        ),
                                        const SizedBox(width: 5),
                                        Expanded(
                                          child: Text(
                                            metric.label,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w700,
                                              color: colors.onSurface
                                                  .withValues(alpha: 0.6),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      metric.value,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w900,
                                        color: metric.color,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                        const SizedBox(height: 16),
                      ],

                      // Structured items list for POS Sales
                      if (saleItems.isNotEmpty) ...[
                        Padding(
                          padding: const EdgeInsets.only(left: 4, bottom: 8),
                          child: Text(
                            'ITEMS (${saleItems.length})',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.8,
                              color: colors.onSurface.withValues(alpha: 0.55),
                            ),
                          ),
                        ),
                        Container(
                          decoration: BoxDecoration(
                            color: theme.cardColor,
                            borderRadius: BorderRadius.circular(14),
                            border: material.Border.all(
                              color: theme.dividerColor.withValues(alpha: 0.7),
                            ),
                          ),
                          child: Column(
                            children: saleItems.asMap().entries.map((entry) {
                              final idx = entry.key;
                              final item = entry.value;
                              final name = (item['name'] ??
                                      item['product_name'] ??
                                      'Item #${item['product_id'] ?? idx + 1}')
                                  .toString();
                              final qty = _toNum(item['quantity'] ?? item['qty'] ?? 1);
                              final price = _toNum(item['price'] ?? item['unit_price']);
                              final lineTotal = _toNum(item['line_total']) > 0
                                  ? _toNum(item['line_total'])
                                  : qty * price;
                              final qtyStr = qty == qty.roundToDouble()
                                  ? '${qty.toInt()}'
                                  : qty.toStringAsFixed(3);
                              final unit = item['unit_name']?.toString() ?? '';

                              return Column(
                                children: [
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 11,
                                    ),
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                name,
                                                style: TextStyle(
                                                  fontWeight: FontWeight.w800,
                                                  fontSize: 13.5,
                                                  color: colors.onSurface,
                                                ),
                                              ),
                                              const SizedBox(height: 2),
                                              Text(
                                                '$qtyStr${unit.isNotEmpty ? ' $unit' : ''} × ${_formatMoney(price)}',
                                                style: TextStyle(
                                                  fontSize: 12,
                                                  color: colors.onSurface
                                                      .withValues(alpha: 0.6),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        Text(
                                          _formatMoney(lineTotal),
                                          style: TextStyle(
                                            fontWeight: FontWeight.w900,
                                            fontSize: 13.5,
                                            color: colors.onSurface,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  if (idx < saleItems.length - 1)
                                    Divider(
                                      height: 1,
                                      indent: 14,
                                      endIndent: 14,
                                      color: theme.dividerColor.withValues(alpha: 0.5),
                                    ),
                                ],
                              );
                            }).toList(),
                          ),
                        ),
                        const SizedBox(height: 16),
                      ],

                      // Record specifications / attributes card
                      Padding(
                        padding: const EdgeInsets.only(left: 4, bottom: 8),
                        child: Text(
                          'DETAILS',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.8,
                            color: colors.onSurface.withValues(alpha: 0.55),
                          ),
                        ),
                      ),
                      Container(
                        decoration: BoxDecoration(
                          color: theme.cardColor,
                          borderRadius: BorderRadius.circular(14),
                          border: material.Border.all(
                            color: theme.dividerColor.withValues(alpha: 0.7),
                          ),
                        ),
                        child: Column(
                          children: detailEntries.asMap().entries.map((entry) {
                            final idx = entry.key;
                            final field = entry.value;
                            final label = _friendlyLabel(field.key);
                            final value = _formatFieldValue(field.key, field.value);
                            final canCopy = _copyableKeys.contains(field.key) &&
                                value != '—' &&
                                value.isNotEmpty;

                            return Column(
                              children: [
                                InkWell(
                                  onTap: canCopy ? () => onCopy(label, value) : null,
                                  borderRadius: BorderRadius.vertical(
                                    top: idx == 0
                                        ? const Radius.circular(14)
                                        : Radius.zero,
                                    bottom: idx == detailEntries.length - 1
                                        ? const Radius.circular(14)
                                        : Radius.zero,
                                  ),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 12,
                                    ),
                                    child: Row(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Icon(
                                          _iconForKey(field.key),
                                          size: 16,
                                          color: colors.primary.withValues(alpha: 0.8),
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          flex: 4,
                                          child: Text(
                                            label,
                                            style: TextStyle(
                                              fontSize: 13,
                                              fontWeight: FontWeight.w600,
                                              color: colors.onSurface
                                                  .withValues(alpha: 0.62),
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          flex: 5,
                                          child: Row(
                                            mainAxisAlignment: MainAxisAlignment.end,
                                            crossAxisAlignment:
                                                CrossAxisAlignment.center,
                                            children: [
                                              Flexible(
                                                child: Text(
                                                  value,
                                                  textAlign: TextAlign.right,
                                                  style: TextStyle(
                                                    fontSize: 13.5,
                                                    fontWeight: FontWeight.w800,
                                                    color: colors.onSurface,
                                                  ),
                                                ),
                                              ),
                                              if (canCopy) ...[
                                                const SizedBox(width: 6),
                                                Icon(
                                                  Icons.copy_rounded,
                                                  size: 14,
                                                  color: colors.onSurface
                                                      .withValues(alpha: 0.4),
                                                ),
                                              ],
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                if (idx < detailEntries.length - 1)
                                  Divider(
                                    height: 1,
                                    indent: 40,
                                    endIndent: 14,
                                    color: theme.dividerColor.withValues(alpha: 0.45),
                                  ),
                              ],
                            );
                          }).toList(),
                        ),
                      ),
                    ],
                  ),
                ),

                // Sticky bottom action bar
                Container(
                  padding: const EdgeInsets.fromLTRB(18, 12, 18, 14),
                  decoration: BoxDecoration(
                    color: theme.cardColor,
                    border: material.Border(
                      top: BorderSide(
                        color: theme.dividerColor.withValues(alpha: 0.6),
                      ),
                    ),
                  ),
                  child: Row(
                    children: [
                      if (onDelete != null) ...[
                        OutlinedButton.icon(
                          onPressed: onDelete,
                          icon: const Icon(Icons.delete_outline, size: 18),
                          label: const Text('Delete'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: const Color(0xFFEF4444),
                            side: const BorderSide(color: Color(0xFFEF4444)),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 12,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                      ],
                      if (onEdit != null) ...[
                        Expanded(
                          child: ElevatedButton.icon(
                            onPressed: onEdit,
                            icon: const Icon(Icons.edit_outlined, size: 18),
                            label: Text(context.tr('edit')),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: colors.primary,
                              foregroundColor: colors.onPrimary,
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                          ),
                        ),
                      ] else ...[
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () => Navigator.pop(context),
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                            child: Text(context.tr('close')),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _FormInput extends StatelessWidget {
  final String fieldKey;
  final String label;
  final TextEditingController controller;
  final TextInputType keyboardType;
  final bool required;
  final List<_LookupOption> options;
  final bool allowQuickAdd;
  final String? quickAddTooltip;
  final VoidCallback? onQuickAdd;

  const _FormInput({
    required this.fieldKey,
    required this.label,
    required this.controller,
    required this.keyboardType,
    required this.required,
    required this.options,
    this.allowQuickAdd = false,
    this.quickAddTooltip,
    this.onQuickAdd,
  });

  @override
  Widget build(BuildContext context) {
    final menuOptions = options.isNotEmpty ? options : const <_LookupOption>[];
    if (menuOptions.isNotEmpty || allowQuickAdd) {
      final selected = menuOptions.any((option) => option.value == controller.text)
          ? controller.text
          : null;
      final dropdown = DropdownButtonFormField<String>(
        key: ValueKey('${fieldKey}_${selected ?? ''}_${menuOptions.length}'),
        initialValue: selected,
        isExpanded: true,
        decoration: InputDecoration(
          labelText: required ? '$label *' : label,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(6)),
        ),
        items: menuOptions
            .map(
              (option) => DropdownMenuItem<String>(
                value: option.value,
                child: Text(option.label, overflow: TextOverflow.ellipsis),
              ),
            )
            .toList(),
        onChanged: (value) {
          controller.text = value ?? '';
        },
      );

      if (allowQuickAdd && onQuickAdd != null) {
        return Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: dropdown),
              const SizedBox(width: 8),
              Tooltip(
                message: quickAddTooltip ?? 'Add $label',
                child: SizedBox(
                  height: 56,
                  width: 48,
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      padding: EdgeInsets.zero,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                    onPressed: onQuickAdd,
                    child: const Icon(Icons.add),
                  ),
                ),
              ),
            ],
          ),
        );
      }

      return Padding(padding: const EdgeInsets.only(bottom: 10), child: dropdown);
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: TextField(
        controller: controller,
        keyboardType: keyboardType,
        decoration: InputDecoration(
          labelText: required ? '$label *' : label,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(6)),
          suffixIcon: fieldKey == 'barcode'
              ? IconButton(
                  icon: const Icon(Icons.qr_code_scanner),
                  onPressed: () async {
                    final result = await Navigator.push<String>(
                      context,
                      MaterialPageRoute(builder: (_) => const BarcodeScannerView()),
                    );
                    if (result != null) controller.text = result;
                  },
                )
              : null,
        ),
      ),
    );
  }
}

class _FormHintCard extends StatelessWidget {
  final String message; const _FormHintCard({required this.message});
  @override Widget build(BuildContext context) { return Container(margin: const EdgeInsets.only(bottom: 12), padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: const Color(0xFFEFF6FF), borderRadius: BorderRadius.circular(6)), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [ const Icon(Icons.info_outline, color: Color(0xFF2F80ED), size: 20), const SizedBox(width: 8), Expanded(child: Text(message, style: const TextStyle(color: Color(0xFF1E3A8A), fontWeight: FontWeight.w700, fontSize: 12))) ])); }
}

dynamic _firstValue(Map<String, dynamic> record, List<String> keys) {
  for (final key in keys) {
    final value = record[key];
    if (value != null && value.toString().isNotEmpty) return value;
  }
  return null;
}

String _display(dynamic value) {
  if (value == null) return '-';
  if (value is bool) return value ? 'Active' : 'Inactive';
  if (value is Map) {
    return _display(_firstValue(Map<String, dynamic>.from(value), ['name', 'sale_no', 'product_code', 'sku', 'phone', 'email', 'id']));
  }
  if (value is List) return '${value.length} items';
  return value.toString();
}

String _movementType(Map<String, dynamic> record) {
  return _display(_firstValue(record, ['type', 'movement_type', 'method'])).toLowerCase();
}

double _quantity(Map<String, dynamic> record) {
  final value = _firstValue(record, ['quantity', 'qty', 'stock_quantity']);
  if (value is num) return value.toDouble();
  return double.tryParse(value?.toString() ?? '') ?? 0;
}

String _productName(Map<String, dynamic> record) {
  final direct = _firstValue(record, ['product_name', 'product', 'name', 'item_name']);
  if (direct != null) return _display(direct);
  return 'Product #${_display(record['product_id'])}';
}

String _productCode(Map<String, dynamic> record) {
  final direct = _firstValue(record, ['product_code', 'sku', 'barcode', 'code']);
  if (direct != null) return _display(direct);
  final product = record['product'];
  if (product is Map) return _display(_firstValue(Map<String, dynamic>.from(product), ['product_code', 'sku', 'barcode', 'code']));
  return '-';
}

String _productIdentity(Map<String, dynamic> record) {
  return _display(_firstValue(record, ['product_id', 'product_code', 'sku']) ?? _productName(record));
}

String _reference(Map<String, dynamic> record) {
  final value = _firstValue(record, ['reference_no', 'reference', 'reference_id', 'sale_no']);
  final text = _display(value);
  return text == '-' ? '-' : '#$text';
}

String _movementDate(Map<String, dynamic> record) {
  final value = _firstValue(record, ['created_at', 'date', 'movement_date', 'updated_at']);
  return _formatDateTime(value);
}

String _formatSignedQuantity(Map<String, dynamic> record) {
  final type = _movementType(record);
  final amount = _quantity(record).abs();
  final text = _StockMovementPanel._formatNumber(amount);
  if (_StockMovementPanel._isStockOut(type)) return '-$text';
  if (_StockMovementPanel._isStockIn(type)) return '+$text';
  return _StockMovementPanel._formatNumber(_quantity(record));
}

Color _quantityColor(BuildContext context, String type) {
  final theme = Theme.of(context);
  if (_StockMovementPanel._isStockIn(type)) return const Color(0xFF10B981);
  if (_StockMovementPanel._isStockOut(type)) return const Color(0xFFF87171);
  return theme.colorScheme.onSurface;
}

String _titleCase(String value) {
  return value.replaceAll('_', ' ').split(' ').where((word) => word.isNotEmpty).map((word) => '${word[0].toUpperCase()}${word.substring(1)}').join(' ');
}

BoxDecoration _cardDecoration(BuildContext context) {
  final theme = Theme.of(context); final isDark = theme.brightness == Brightness.dark;
  return BoxDecoration(color: isDark ? theme.colorScheme.surfaceContainerHighest : const Color(0xFFEAF1FB), borderRadius: BorderRadius.circular(8), border: isDark ? material.Border.all(color: theme.colorScheme.outline.withValues(alpha: 0.1)) : null);
}

ButtonStyle _rowButtonStyle(BuildContext context) {
  final theme = Theme.of(context); final colorScheme = theme.colorScheme;
  return OutlinedButton.styleFrom(foregroundColor: colorScheme.onSurface, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)), padding: const EdgeInsets.symmetric(vertical: 11), backgroundColor: colorScheme.surface, disabledBackgroundColor: colorScheme.surface.withValues(alpha: 0.5), side: BorderSide(color: colorScheme.outline.withValues(alpha: 0.2)));
}

String _prettyLabel(String key) {
  return key.replaceAll('_', ' ').split(' ').map((word) {
    if (word.isEmpty) return word;
    return '${word[0].toUpperCase()}${word.substring(1)}';
  }).join(' ');
}

String _simpleDisplay(dynamic value) {
  if (value == null) return '-';
  if (value is bool) return value ? 'Active' : 'Inactive';
  if (value is List) return '${value.length} item${value.length == 1 ? '' : 's'}';
  if (value is Map) {
    final nested = _firstReportValue(value, ['name', 'sale_no', 'product_name', 'customer_name', 'cashier_name', 'product_code', 'id']);
    return nested == null ? value.toString() : nested.toString();
  }
  final str = value.toString();
  if (str.length >= 10 && str.contains('-') && (str.contains('T') || str.contains(':'))) {
    return _formatDateTime(str);
  }
  return str;
}

String _formatDateTime(dynamic value) {
  if (value == null) return '-';
  final str = value.toString();
  if (str.isEmpty || str == '-') return str;
  final parsed = DateTime.tryParse(str);
  if (parsed == null) return str;

  final y = parsed.year;
  final m = parsed.month.toString().padLeft(2, '0');
  final d = parsed.day.toString().padLeft(2, '0');
  final hh = parsed.hour.toString().padLeft(2, '0');
  final mm = parsed.minute.toString().padLeft(2, '0');

  return '$y-$m-$d : $hh.$mm';
}

dynamic _firstReportValue(Map<dynamic, dynamic> record, List<String> keys) {
  for (final key in keys) {
    final value = record[key];
    if (value != null && value.toString().isNotEmpty) return value;
  }
  return null;
}
