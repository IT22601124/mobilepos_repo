import 'dart:convert';
import 'package:mpos/utils/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:mpos/database/database_helper.dart';
import 'package:mpos/provider/auth_provider/auth_provider.dart';
import 'package:mpos/provider/connectivity_provider.dart';
import 'package:mpos/provider/sync_provider.dart';
import 'package:provider/provider.dart';
import 'package:mpos/screens/pos_screen/widgets/barcode_scanner_view.dart';
import 'package:mpos/screens/pos_screen/widgets/card_tems.dart';
import 'package:mpos/screens/pos_screen/widgets/category_tabs.dart';
import 'package:mpos/screens/pos_screen/widgets/payment_panel.dart';
import 'package:mpos/screens/pos_screen/widgets/product_card.dart';
import 'package:mpos/screens/pos_screen/widgets/searchbox.dart';
import 'package:mpos/screens/pos_screen/widgets/weight_input_dialog.dart';
import 'package:mpos/utils/app_back_scope.dart';
import 'package:mpos/utils/custom_snackbar.dart';

import '../../provider/printing_provider.dart';

class PosTerminalScreen extends StatefulWidget {
  const PosTerminalScreen({super.key});

  @override
  State<PosTerminalScreen> createState() => _PosTerminalScreenState();
}

class _PosTerminalScreenState extends State<PosTerminalScreen> {
  final _searchController = TextEditingController();
  final _searchFocusNode = FocusNode();

  late List<Map<String, dynamic>> products = [];
  final List<Map<String, dynamic>> cart = [];

  String selectedCategory = 'All';
  String paymentMethod = 'Cash';
  String query = '';
  double discount = 0;
  double taxRate = 0;
  bool isLoading = true;
  String? error;

  List<String> categories = ['All', 'Dairy', 'Grocery', 'Beverage'];

  @override
  void initState() {
    super.initState();
    _loadCatalog();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  double get subtotal {
    return cart.fold(
      0,
      (sum, item) => sum + ((item['price'] as num) * (item['qty'] as num)),
    );
  }

  double get discountAmount => discount.clamp(0, subtotal).toDouble();

  double get tax {
    return (subtotal - discountAmount) * (taxRate / 100);
  }

  double get total {
    return subtotal - discountAmount + tax;
  }

  bool _isWeighted(dynamic value) {
    if (value is bool) return value;
    if (value is num) return value != 0;
    final lower = value?.toString().trim().toLowerCase() ?? '';
    return lower == 'true' || lower == '1' || lower == 'yes';
  }

  Map<String, dynamic> _normalizeLocalProduct(Map<String, dynamic> item) {
    final isWeighted = _isWeighted(item['is_weighted']);
    final id = item['id'];
    return {
      ...item,
      'id': id,
      'name': item['name']?.toString() ?? 'Unnamed',
      'sku': (item['sku'] ??
              item['product_code'] ??
              item['barcode'] ??
              id ??
              '')
          .toString(),
      'barcode': item['barcode']?.toString(),
      'product_code': item['product_code']?.toString(),
      'price': _toDouble(item['selling_price'] ?? item['price']),
      'stock': _toDouble(item['stock_quantity'] ?? item['stock']),
      'category': item['category']?.toString().isNotEmpty == true
          ? item['category'].toString()
          : 'General',
      'unit_name': item['unit_name']?.toString().isNotEmpty == true
          ? item['unit_name'].toString()
          : (isWeighted ? 'kg' : 'Pcs'),
      'is_weighted': isWeighted,
      'tax_rate': _toDouble(item['tax_rate']),
      'discount_rate': _toDouble(item['discount_rate']),
    };
  }

  Future<void> addToCart(Map<String, dynamic> product) async {
    final isWeighted = _isWeighted(product['is_weighted']);
    final productId = product['id']?.toString();
    final index = cart.indexWhere((item) {
      if (productId != null && productId.isNotEmpty) {
        return item['id']?.toString() == productId;
      }
      return item['sku'] == product['sku'];
    });
    final stock = _toDouble(product['stock'] ?? product['stock_quantity']);
    final currentQty = index >= 0 ? _toDouble(cart[index]['qty']) : 0.0;

    if (isWeighted) {
      final double? weight = await showDialog<double>(
        context: context,
        builder: (context) => WeightInputDialog(
          productName: product['name']?.toString() ?? 'Item',
          unitName: product['unit_name']?.toString() ?? 'kg',
          currentWeight: currentQty,
          stockAvailable: stock,
        ),
      );

      if (weight != null && weight > 0) {
        setState(() {
          if (index >= 0) {
            cart[index]['qty'] = weight;
            cart[index]['is_weighted'] = true;
          } else {
            cart.add({...product, 'is_weighted': true, 'qty': weight});
          }
        });
      }
      return;
    }

    if (currentQty >= stock) {
      CustomSnackBar.warning(context, 'Only ${stock.toInt()} items available in stock.');
      return;
    }

    setState(() {
      if (index >= 0) {
        cart[index]['qty'] += 1.0;
      } else {
        cart.add({...product, 'is_weighted': false, 'qty': 1.0});
      }
    });
  }

  void updateQty(int index, dynamic qtyInput) {
    final double qty = _toDouble(qtyInput);
    final item = cart[index];
    final isWeighted = _isWeighted(item['is_weighted']);

    if (isWeighted && qty > 0) {
      addToCart(item);
      return;
    }

    if (qty > 0) {
      final stock = _toDouble(item['stock']);
      if (qty > stock) {
        CustomSnackBar.warning(context, 'Only $stock items available in stock.');
        return;
      }
    }

    setState(() {
      if (qty <= 0) {
        cart.removeAt(index);
      } else {
        cart[index]['qty'] = qty;
      }
    });
  }

  Future<void> openScanner() async {
    final String? scannedCode = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (_) => const BarcodeScannerView()),
    );

    if (scannedCode != null && scannedCode.isNotEmpty) {
      final code = scannedCode.trim().toLowerCase();
      final product = products.cast<Map<String, dynamic>?>().firstWhere(
        (p) {
          if (p == null) return false;
          final sku = p['sku']?.toString().toLowerCase();
          final barcode = p['barcode']?.toString().toLowerCase();
          final pCode = p['product_code']?.toString().toLowerCase();
          return sku == code || barcode == code || pCode == code;
        },
        orElse: () => null,
      );

      if (product != null) {
        addToCart(product);
        if (mounted) {
          CustomSnackBar.success(context, 'Added ${product['name']} to cart');
        }
      } else {
        setState(() {
          query = scannedCode;
        });
        if (mounted) {
          CustomSnackBar.warning(context, 'Product not found. SKU: $scannedCode');
        }
      }
    }
  }

  List<Map<String, dynamic>> get filteredProducts {
    Iterable<Map<String, dynamic>> result = products;

    if (selectedCategory != 'All') {
      result = result.where((item) => item['category'] == selectedCategory);
    }

    final normalizedQuery = query.trim().toLowerCase();
    if (normalizedQuery.isNotEmpty) {
      result = result.where((item) {
        final name = item['name'].toString().toLowerCase();
        final sku = item['sku'].toString().toLowerCase();
        final barcode = item['barcode']?.toString().toLowerCase() ?? '';
        final pCode = item['product_code']?.toString().toLowerCase() ?? '';
        return name.contains(normalizedQuery) ||
            sku.contains(normalizedQuery) ||
            barcode.contains(normalizedQuery) ||
            pCode.contains(normalizedQuery);
      });
    }

    return result.toList();
  }

  String money(double value) {
    return 'LKR ${value.toStringAsFixed(0)}';
  }

  Future<void> _loadCatalog() async {
    setState(() {
      isLoading = true;
      error = null;
    });

    try {
      final isOnline = context.read<ConnectivityProvider>().isOnline;
      final syncProvider = context.read<SyncProvider>();

      final data = await syncProvider.loadCatalogData(isOnline);

      final productRows = (data['products'] as List).cast<Map<String, dynamic>>();
      final loadedCategories = (data['categories'] as List).cast<String>();
      
      final settingsData = _asMap(data['settings']);
      final fetchedTaxRate = _toDouble(settingsData['default_tax_percent']);

      final loadedProducts = productRows.map((item) {
        if (data['source'] == 'local') return _normalizeLocalProduct(item);
        return _productFromApi(item);
      }).toList();

      final storeProfile = _asMap(data['storeProfile']);
      final logoUrl = _logoUrl(storeProfile);
      if (mounted) {
        context.read<PrintingProvider>().fetchAndCacheLogo(logoUrl);
      }

      setState(() {
        products = loadedProducts;
        taxRate = fetchedTaxRate;
        categories = ['All', ...loadedCategories];
        if (!categories.contains(selectedCategory)) selectedCategory = 'All';
      });

      // If we are back online, trigger a queue sync
      if (isOnline) {
        syncProvider.syncQueue();
      }
    } catch (apiError) {
      setState(() {
        products = [];
        categories = ['All'];
        error = 'Failed to load catalog. ${apiError.toString()}';
      });
    } finally {
      if (mounted) setState(() => isLoading = false);
    }
  }

  String _logoUrl(Map<String, dynamic> profile) {
    final logoPath = profile['logo_path']?.toString() ?? '';
    if (logoPath.isNotEmpty) return logoPath;

    final logoUrl = profile['logo_url']?.toString() ?? '';
    final logo = profile['logo']?.toString() ?? '';

    if (logoUrl.isNotEmpty) {
      return logoUrl.replaceFirst(
        'http://localhost:5000',
        'http://10.0.2.2:5000',
      );
    }
    if (logo.startsWith('http')) {
      return logo.replaceFirst('http://localhost:5000', 'http://10.0.2.2:5000');
    }
    if (logo.startsWith('/uploads')) return 'http://10.0.2.2:5000$logo';

    return '';
  }

  List<Map<String, dynamic>> _extractRows(dynamic payload) {
    const keys = [
      'products',
      'categories',
      'pos_sales',
      'sales',
      'data',
      'rows',
      'items',
      'records',
    ];
    if (payload is List) {
      return payload
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList();
    }
    if (payload is Map) {
      for (final key in keys) {
        final value = payload[key];
        if (value is List) {
          return value
              .whereType<Map>()
              .map((item) => Map<String, dynamic>.from(item))
              .toList();
        }
      }
    }
    return [];
  }

  Map<String, dynamic> _asMap(dynamic payload) {
    if (payload is Map<String, dynamic>) return payload;
    if (payload is Map) return Map<String, dynamic>.from(payload);
    return {};
  }

  Map<String, dynamic> _productFromApi(Map<String, dynamic> item) {
    final category = item['category'];
    final unit = item['unit'];
    return {
      'id': item['id'],
      'name': item['name']?.toString() ?? 'Unnamed product',
      'sku':
          (item['product_code'] ?? item['sku'] ?? item['barcode'] ?? item['id'])
              .toString(),
      'barcode': item['barcode']?.toString(),
      'product_code': item['product_code']?.toString(),
      'price': _toDouble(item['selling_price'] ?? item['price']),
      'stock': _toDouble(item['stock_quantity'] ?? item['stock']),
      'category': category is Map
          ? category['name']?.toString() ?? 'Uncategorized'
          : item['category_name']?.toString() ?? 'Uncategorized',
      'unit_name': unit is Map
          ? unit['short_name'] ?? unit['name']
          : item['unit_short_name'] ?? item['unit_name'],
      'is_weighted': item['is_weighted'] == true || item['is_weighted'] == 1,
      'tax_rate': _toDouble(item['tax_rate']),
      'discount_rate': _toDouble(item['discount_rate']),
    };
  }

  double _toDouble(dynamic value) {
    if (value is num) return value.toDouble();
    return double.tryParse(value?.toString() ?? '') ?? 0;
  }

  void completeSale() {
    if (cart.isEmpty) return;
    context.go(
      '/pos_payment',
      extra: {
        'subtotal': subtotal,
        'discount': discountAmount,
        'tax': tax,
        'taxRate': taxRate,
        'total': total,
        'paymentMethod': paymentMethod,
        'cart': List<Map<String, dynamic>>.from(cart),
      },
    );
  }

  Future<void> holdOrder() async {
    if (cart.isEmpty) return;

    try {
      final payload = _salePayload('held');
      await DatabaseHelper().insertSale(payload);
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(context.tr('order_held_success'))));

      setState(() {
        cart.clear();
        discount = 0;
      });
    } catch (apiError) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Could not hold order. ${apiError.toString()}'),
          backgroundColor: const Color(0xFFEF4444),
        ),
      );
    }
  }

  Map<String, dynamic> _salePayload(String status) {
    final cashierName =
        context.read<AuthProvider>().currentUserName ?? 'Cashier';
    return {
      'invoice_number': 'HOLD-${DateTime.now().millisecondsSinceEpoch}',
      'cashier_name': cashierName,
      'customer_name': 'Walk-in customer',
      'subtotal': subtotal,
      'discount': discountAmount,
      'discount_total': discountAmount,
      'tax': tax,
      'tax_total': tax,
      'tax_rate': taxRate,
      'grand_total': total,
      'total': total,
      'paid_amount': 0,
      'balance_amount': total,
      'status': status,
      'notes': 'Held from mobile POS',
      'items': cart.map(_saleItemPayload).toList(),
      'payments': const [],
    };
  }

  Map<String, dynamic> _saleItemPayload(Map<String, dynamic> item) {
    final qty = _toDouble(item['qty']);
    final unitPrice = _toDouble(item['price']);
    final gross = qty * unitPrice;
    final itemDiscount = subtotal <= 0
        ? 0
        : discountAmount * (gross / subtotal);
    final taxable = gross - itemDiscount;
    final taxRate = _toDouble(item['tax_rate']);
    final itemTax = taxRate > 0
        ? taxable * (taxRate / 100)
        : tax * (gross / subtotal);

    return {
      'id': item['id'],
      'product_id': item['id'],
      'name': item['name']?.toString() ?? 'Item',
      'sku': item['sku']?.toString(),
      'barcode': item['barcode']?.toString(),
      'unit_name': item['unit_name']?.toString() ?? 'Pcs',
      'is_weighted': _isWeighted(item['is_weighted']),
      'qty': qty,
      'quantity': qty,
      'price': unitPrice,
      'unit_price': unitPrice,
      'discount': itemDiscount,
      'tax': itemTax,
      'tax_rate': taxRate,
      'line_total': taxable + itemTax,
    };
  }

  Future<void> showHeldOrders() async {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).cardColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (_) => _HeldOrdersSheet(
        loadOrders: _loadHeldOrders,
        deleteOrder: _deleteHeldOrder,
        onResume: _resumeHeldOrder,
      ),
    );
  }

  Future<List<Map<String, dynamic>>> _loadHeldOrders() async {
    final sales = await DatabaseHelper().getSales();
    return sales.where((s) => s['status'] == 'held').toList();
  }

  Future<String> _deleteHeldOrder(dynamic saleId) async {
    final db = await DatabaseHelper().database;
    await db.delete('sales', where: 'id = ?', whereArgs: [saleId]);
    return 'Held order removed';
  }

  Future<void> _resumeHeldOrder(Map<String, dynamic> sale) async {
    final rawItems = sale['items'];
    List items = const [];
    if (rawItems is List) {
      items = rawItems;
    } else if (rawItems is String && rawItems.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawItems);
        if (decoded is List) items = decoded;
      } catch (_) {}
    }

    final restoredCart = items
        .whereType<Map>()
        .map((item) => _cartItemFromHeldSale(Map<String, dynamic>.from(item)))
        .whereType<Map<String, dynamic>>()
        .toList();

    if (restoredCart.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Held order has no items to resume.')),
      );
      return;
    }

    if (sale['id'] != null) {
      await _deleteHeldOrder(sale['id']);
    }

    if (!mounted) return;
    setState(() {
      cart
        ..clear()
        ..addAll(restoredCart);
      discount = _toDouble(sale['discount'] ?? sale['discount_total']);
      paymentMethod = 'Cash';
    });

    Navigator.pop(context);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Resumed ${sale['invoice_number'] ?? sale['sale_no'] ?? 'held order'}',
        ),
      ),
    );
  }

  Map<String, dynamic>? _cartItemFromHeldSale(Map<String, dynamic> item) {
    final product = item['product'];
    final productMap = product is Map
        ? Map<String, dynamic>.from(product)
        : null;
    final productId = item['product_id'] ?? productMap?['id'];
    final existingProduct = products.cast<Map<String, dynamic>?>().firstWhere(
      (product) => product?['id']?.toString() == productId?.toString(),
      orElse: () => null,
    );

    final source = existingProduct ?? _productFromHeldItem(item, productMap);
    if (source == null) return null;

    final isWeighted = _isWeighted(source['is_weighted'] ?? item['is_weighted']);
    final rawQty = _toDouble(item['qty'] ?? item['quantity']);
    final restoredQty = isWeighted
        ? (rawQty > 0 ? rawQty : 1.0)
        : rawQty.toInt().clamp(1, 999999).toDouble();
    return {...source, 'is_weighted': isWeighted, 'qty': restoredQty};
  }

  Map<String, dynamic>? _productFromHeldItem(
    Map<String, dynamic> item,
    Map<String, dynamic>? product,
  ) {
    final productId = item['product_id'] ?? product?['id'];
    if (productId == null) return null;

    final category = product?['category'];
    return {
      'id': productId,
      'name': item['name']?.toString() ?? product?['name']?.toString() ?? 'Product $productId',
      'sku':
          (item['sku'] ??
                  product?['product_code'] ??
                  product?['sku'] ??
                  product?['barcode'] ??
                  productId)
              .toString(),
      'barcode': item['barcode']?.toString() ?? product?['barcode']?.toString(),
      'product_code': product?['product_code']?.toString(),
      'unit_name': item['unit_name']?.toString() ?? product?['unit_name']?.toString() ?? 'Pcs',
      'price': _toDouble(item['price'] ?? item['unit_price'] ?? product?['selling_price']),
      'stock': _toDouble(product?['stock_quantity']).toInt(),
      'category': category is Map
          ? category['name']?.toString() ?? 'Uncategorized'
          : 'Uncategorized',
      'tax_rate': _toDouble(item['tax_rate'] ?? product?['tax_rate']),
      'discount_rate': _toDouble(product?['discount_rate']),
    };
  }

  @override
  Widget build(BuildContext context) {
    final isOnline = context.watch<ConnectivityProvider>().isOnline;
    final pendingCount = context.watch<SyncProvider>().pendingCount;

    return AppBackScope(
      fallbackRoute: '/mainNavigation',
      child: Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        appBar: PreferredSize(
          preferredSize: const Size.fromHeight(56),
          child: _TerminalHeader(
            cartCount: cart.fold<double>(
              0,
              (sum, item) => sum + ((item['qty'] as num?)?.toDouble() ?? 0),
            ).toInt(),
            total: money(total),
            isLoading: isLoading,
            isOnline: isOnline,
            pendingCount: pendingCount,
            onRefresh: _loadCatalog,
            onHeldOrders: showHeldOrders,
            onHome: () => context.go('/mainNavigation'),
          ),
        ),
        body: Column(
          children: [
            SearchBox(
              controller: _searchController,
              focusNode: _searchFocusNode,
              suggestions: products,
              onSuggestionSelected: (product) {
                addToCart(product);
                _searchController.clear();
                setState(() {
                  query = '';
                });
              },
              onChanged: (value) {
                setState(() {
                  query = value;
                });
              },
              onScanTap: openScanner,
            ),
            CategoryTabs(
              categories: categories,
              selectedCategory: selectedCategory,
              onChanged: (value) {
                setState(() {
                  selectedCategory = value;
                });
              },
            ),
            const SizedBox(height: 8),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                children: [
                  if (error != null)
                    _CatalogNotice(message: error!, onRetry: _loadCatalog),
                  if (isLoading)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 32),
                      child: Center(child: CircularProgressIndicator(strokeWidth: 3)),
                    ),
                  _SectionHeader(
                    title: context.tr('current_cart'),
                    subtitle: '${cart.length} unique',
                  ),
                  const SizedBox(height: 10),
                  if (cart.isEmpty)
                    const _EmptyCart()
                  else
                    ...cart.asMap().entries.map(
                      (entry) => CartItem(
                        item: entry.value,
                        onMinus: () =>
                            updateQty(entry.key, entry.value['qty'] - 1),
                        onPlus: () =>
                            updateQty(entry.key, entry.value['qty'] + 1),
                        onRemove: () => updateQty(entry.key, 0),
                      ),
                    ),
                  // const SizedBox(height: 20),
                  // _SectionHeader(
                  //   title: 'Products',
                  //   subtitle: '${filteredProducts.length} items',
                  // ),
                  // const SizedBox(height: 10),
                  // ...filteredProducts.map(
                  //   (product) {
                  //     final cartItem = cart.firstWhere(
                  //       (item) => item['sku'] == product['sku'],
                  //       orElse: () => {},
                  //     );
                  //     final cartQty = (cartItem['qty'] as num?)?.toDouble() ?? 0.0;
                  //
                  //     return ProductCard(
                  //       product: product,
                  //       cartQty: cartQty,
                  //       onTap: () => addToCart(product),
                  //     );
                  //   },
                  // ),
                  // if (filteredProducts.isEmpty && !isLoading) const _NoProductsFound(),
                  const SizedBox(height: 20),
                ],
              ),
            ),
            PaymentPanel(
              subtotal: subtotal,
              discount: discount,
              tax: tax,
              total: total,
              paymentMethod: paymentMethod,
              isCartEmpty: cart.isEmpty,
              onDiscountChanged: (value) {
                setState(() {
                  discount = value.clamp(0, subtotal).toDouble();
                });
              },
              onPaymentChanged: (value) {
                setState(() {
                  paymentMethod = value;
                });
              },
              onHold: holdOrder,
              onPay: completeSale,
            ),
          ],
        ),
      ),
    );
  }
}

class _TerminalHeader extends StatelessWidget {
  final int cartCount;
  final String total;
  final bool isLoading;
  final bool isOnline;
  final int pendingCount;
  final VoidCallback onRefresh;
  final VoidCallback onHeldOrders;
  final VoidCallback onHome;

  const _TerminalHeader({
    required this.cartCount,
    required this.total,
    required this.isLoading,
    required this.isOnline,
    required this.pendingCount,
    required this.onRefresh,
    required this.onHeldOrders,
    required this.onHome,
  });

  @override
  Widget build(BuildContext context) {
    return AppBar(
      backgroundColor: Theme.of(context).cardColor,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      centerTitle: false,
      leading: Padding(
        padding: const EdgeInsets.all(8.0),
        child: Container(
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(
            Icons.point_of_sale_rounded,
            color: Theme.of(context).colorScheme.primary,
            size: 20,
          ),
        ),
      ),
      titleSpacing: 0,
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
           Text(
            context.tr('terminal'),
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.5,
            ),
          ),
          Text(
            '$cartCount items • $total',
            style: TextStyle(
              color: Theme.of(context).hintColor,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
      actions: [
        if (pendingCount > 0)
          Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.orange.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.orange.withValues(alpha: 0.5)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.sync_problem, size: 12, color: Colors.orange),
                  const SizedBox(width: 4),
                  Text(
                    '$pendingCount pending',
                    style: const TextStyle(
                      color: Colors.orange,
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
          ),
        _HeaderAction(
          icon: Icons.pause_circle_filled_rounded,
          onTap: onHeldOrders,
          tooltip: context.tr('held_orders'),
        ),
        _HeaderAction(
          icon: isLoading ? Icons.hourglass_empty_rounded : Icons.refresh_rounded,
          onTap: isLoading ? null : onRefresh,
          tooltip: 'Refresh',
          isLoading: isLoading,
        ),
        _HeaderAction(
          icon: Icons.home_rounded,
          onTap: onHome,
          tooltip: 'Home',
        ),
        const SizedBox(width: 8),
      ],
      bottom: PreferredSize(
        preferredSize: const Size.fromHeight(1),
        child: Divider(height: 1, color: Theme.of(context).dividerColor.withValues(alpha: 0.5)),
      ),
    );
  }
}

class _ConnectionBadge extends StatelessWidget {
  final bool isOnline;

  const _ConnectionBadge({required this.isOnline});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: (isOnline ? Colors.green : Colors.red).withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(
          color: (isOnline ? Colors.green : Colors.red).withValues(alpha: 0.3),
        ),
      ),
      child: Text(
        isOnline ? 'ONLINE' : 'OFFLINE',
        style: TextStyle(
          color: isOnline ? Colors.green : Colors.red,
          fontSize: 8,
          fontWeight: FontWeight.w900,
        ),
      ),
    );
  }
}

class _HeaderAction extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onTap;
  final String tooltip;
  final bool isLoading;

  const _HeaderAction({
    required this.icon,
    this.onTap,
    required this.tooltip,
    this.isLoading = false,
  });

  @override
  Widget build(BuildContext context) {
    return IconButton(
      onPressed: onTap,
      tooltip: tooltip,
      icon: isLoading
          ? const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2.5),
            )
          : Icon(icon, size: 22, color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.7)),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;
  final String subtitle;

  const _SectionHeader({required this.title, required this.subtitle});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
          ),
        ),
        Text(
          subtitle,
          style: const TextStyle(
            color: Color(0xFF6B7280),
            fontSize: 12,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}

class _EmptyCart extends StatelessWidget {
  const _EmptyCart();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: _cardDecoration(context),
      child: Center(
        child: Text(
          context.tr('no_items_added'),
          style: const TextStyle(color: Color(0xFF6B7280)),
        ),
      ),
    );
  }
}

class _NoProductsFound extends StatelessWidget {
  const _NoProductsFound();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: _cardDecoration(context),
      child: const Center(
        child: Text(
          'No products found',
          style: TextStyle(color: Color(0xFF6B7280)),
        ),
      ),
    );
  }
}

class _CatalogNotice extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;

  const _CatalogNotice({required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Theme.of(context).brightness == Brightness.dark
            ? const Color(0xFF422006)
            : const Color(0xFFFFFBEB),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFFFDE68A)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.info_outline, color: Color(0xFFF59E0B), size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Color(0xFF92400E),
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          TextButton(onPressed: onRetry, child: Text(context.tr('retry'))),
        ],
      ),
    );
  }
}

class _HeldOrdersSheet extends StatefulWidget {
  final Future<List<Map<String, dynamic>>> Function() loadOrders;
  final Future<String> Function(dynamic saleId) deleteOrder;
  final ValueChanged<Map<String, dynamic>> onResume;

  const _HeldOrdersSheet({
    required this.loadOrders,
    required this.deleteOrder,
    required this.onResume,
  });

  @override
  State<_HeldOrdersSheet> createState() => _HeldOrdersSheetState();
}

class _HeldOrdersSheetState extends State<_HeldOrdersSheet> {
  bool _isLoading = true;
  String? _error;
  List<Map<String, dynamic>> _heldOrders = [];
  final Set<String> _deletingIds = {};

  @override
  void initState() {
    super.initState();
    _loadOrders();
  }

  Future<void> _loadOrders() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final orders = await widget.loadOrders();
      if (!mounted) return;
      setState(() => _heldOrders = orders);
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _removeHeldOrder(Map<String, dynamic> order) async {
    final saleId = order['id'];
    if (saleId == null) {
      _showSnack('Held order id missing', isError: true);
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(context.tr('remove_held_order')),
        content: Text(context.tr('remove_held_order_confirm')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(context.tr('cancel')),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFEF4444),
              foregroundColor: Colors.white,
            ),
            child: Text(context.tr('remove')),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    final idText = saleId.toString();
    setState(() => _deletingIds.add(idText));

    try {
      final message = await widget.deleteOrder(saleId);
      if (!mounted) return;
      setState(() {
        _heldOrders.removeWhere((item) => item['id']?.toString() == idText);
      });
      _showSnack(message);
    } catch (error) {
      if (!mounted) return;
      _showSnack(_errorMessage(error), isError: true);
    } finally {
      if (mounted) {
        setState(() => _deletingIds.remove(idText));
      }
    }
  }

  void _showSnack(String message, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError
            ? const Color(0xFFEF4444)
            : const Color(0xFF23C16B),
      ),
    );
  }

  String _errorMessage(Object error) {
    final text = error.toString();
    if (text.contains('error:')) return text.split('error:').last.trim();
    if (text.contains('message:')) return text.split('message:').last.trim();
    return text.replaceFirst('Exception: ', '');
  }

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.7,
      minChildSize: 0.35,
      maxChildSize: 0.92,
      builder: (context, controller) {
        return ListView(
          controller: controller,
          padding: const EdgeInsets.all(16),
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    context.tr('held_orders'),
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w900,
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                ),
                IconButton(
                  onPressed: _isLoading ? null : _loadOrders,
                  icon: const Icon(Icons.refresh),
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (_isLoading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 30),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_error != null)
              _HeldOrderNotice(message: _error!, onRetry: _loadOrders)
            else if (_heldOrders.isEmpty)
              const _HeldOrderEmpty()
            else
              ..._heldOrders.map((order) {
                final idText = order['id']?.toString() ?? '';
                return _HeldOrderCard(
                  order: order,
                  isDeleting: _deletingIds.contains(idText),
                  onResume: () => widget.onResume(order),
                  onRemove: () => _removeHeldOrder(order),
                );
              }),
          ],
        );
      },
    );
  }
}

class _HeldOrderCard extends StatelessWidget {
  final Map<String, dynamic> order;
  final bool isDeleting;
  final VoidCallback onResume;
  final VoidCallback onRemove;

  const _HeldOrderCard({
    required this.order,
    required this.isDeleting,
    required this.onResume,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final items = (order['items'] as List?) ?? const [];
    final total = _money(_toDoubleStatic(order['grand_total']));
    final soldAt =
        order['sold_at']?.toString() ?? order['created_at']?.toString() ?? '';

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: _cardDecoration(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const CircleAvatar(
                backgroundColor: Color(0xFFEFF6FF),
                child: Icon(
                  Icons.pause_circle_outline,
                  color: Color(0xFF2F80ED),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      order['sale_no']?.toString() ?? 'Held order',
                      style: const TextStyle(fontWeight: FontWeight.w900),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${items.length} item${items.length == 1 ? '' : 's'} / $soldAt',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Color(0xFF6B7280),
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                total,
                style: const TextStyle(
                  color: Color(0xFF23C16B),
                  fontWeight: FontWeight.w900,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: isDeleting ? null : onResume,
                  icon: const Icon(Icons.shopping_cart_checkout),
                  label: Text(context.tr('resume_cart')),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF23C16B),
                    foregroundColor: Colors.white,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton(
                tooltip: 'Remove held order',
                onPressed: isDeleting ? null : onRemove,
                icon: isDeleting
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(
                        Icons.delete_outline,
                        color: Color(0xFFEF4444),
                      ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _HeldOrderNotice extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;

  const _HeldOrderNotice({required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: _cardDecoration(context),
      child: Column(
        children: [
          const Icon(Icons.error_outline, color: Color(0xFFEF4444)),
          const SizedBox(height: 8),
          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(color: Color(0xFF6B7280)),
          ),
          const SizedBox(height: 8),
          OutlinedButton(onPressed: onRetry, child: const Text('Retry')),
        ],
      ),
    );
  }
}

class _HeldOrderEmpty extends StatelessWidget {
  const _HeldOrderEmpty();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: _cardDecoration(context),
      child: Center(
        child: Text(
          context.tr('no_held_orders'),
          style: const TextStyle(color: Color(0xFF6B7280)),
        ),
      ),
    );
  }
}

String _money(double value) => 'LKR ${value.toStringAsFixed(0)}';

double _toDoubleStatic(dynamic value) {
  if (value is num) return value.toDouble();
  return double.tryParse(value?.toString() ?? '') ?? 0;
}

BoxDecoration _cardDecoration(BuildContext context) {
  return BoxDecoration(
    color: Theme.of(context).cardColor,
    borderRadius: BorderRadius.circular(12),
    boxShadow: [
      BoxShadow(
        color: Colors.black.withValues(alpha: 0.04),
        blurRadius: 10,
        offset: const Offset(0, 4),
      ),
    ],
  );
}
