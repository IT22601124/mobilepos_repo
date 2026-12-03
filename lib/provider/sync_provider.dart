import 'dart:async';
import 'package:flutter/material.dart';
import 'package:mpos/database/database_helper.dart';
import 'package:mpos/firebase/firebase_sync_service.dart';

class SyncProvider extends ChangeNotifier {
  final _db = DatabaseHelper();
  final _firebaseSync = FirebaseSyncService();

  bool _isSyncing = false;
  bool get isSyncing => _isSyncing;

  int _pendingCount = 0;
  int get pendingCount => _pendingCount;

  int _salesVersion = 0;
  int get salesVersion => _salesVersion;

  SyncProvider() {
    _updatePendingCount();
  }

  Future<void> _updatePendingCount() async {
    final sales = await _db.getSales();
    _pendingCount = sales.where((s) => s['sync_status'] == 0).length;
    notifyListeners();
  }

  // --- Catalog Sync ---

  Future<Map<String, dynamic>> loadCatalogData(bool isOnline) async {
    final localProducts = await _db.getProducts();
    final localCategories = await _db.getCategories();
    final localSettings = await _db.getStoreProfile();

    return {
      'products': localProducts,
      'categories': localCategories,
      'settings': localSettings,
      'storeProfile': localSettings,
      'source': 'local'
    };
  }

  // --- Sale Submission ---

  Future<void> processSale(Map<String, dynamic> payload, bool isOnline) async {
    // Always save locally to SQLite
    await _db.insertSale(payload);
    _salesVersion++;
    await _updatePendingCount();
  }

  // --- Background Sync Task ---

  Future<void> syncQueue() async {
    // Offline mode active - no remote sync needed
    await _updatePendingCount();
  }

  // --- Helpers ---

  Map<String, dynamic> _formatProductForDb(Map<String, dynamic> item) {
    final category = item['category'];
    final unit = item['unit'];
    return {
      'id': item['id'],
      'name': item['name']?.toString() ?? 'Unnamed',
      'sku': (item['product_code'] ?? item['sku'] ?? item['barcode'] ?? item['id']).toString(),
      'barcode': item['barcode']?.toString(),
      'product_code': item['product_code']?.toString(),
      'price': _toDouble(item['selling_price'] ?? item['price']),
      'stock': _toDouble(item['stock_quantity'] ?? item['stock']),
      'category': category is Map ? category['name']?.toString() : item['category_name']?.toString(),
      'unit_name': unit is Map ? unit['short_name'] : item['unit_short_name'],
      'is_weighted': (item['is_weighted'] == true || item['is_weighted'] == 1) ? 1 : 0,
      'tax_rate': _toDouble(item['tax_rate']),
      'discount_rate': _toDouble(item['discount_rate']),
    };
  }

  List<Map<String, dynamic>> _extractRows(dynamic payload) {
    if (payload is List) return payload.map((e) => _asMap(e)).toList();
    if (payload is Map) {
      for (final key in ['products', 'categories', 'data', 'rows', 'items']) {
        if (payload[key] is List) return (payload[key] as List).map((e) => _asMap(e)).toList();
      }
    }
    return [];
  }

  Map<String, dynamic> _asMap(dynamic payload) {
    if (payload is Map<String, dynamic>) return payload;
    if (payload is Map) return Map<String, dynamic>.from(payload);
    return {};
  }

  double _toDouble(dynamic value) {
    if (value is num) return value.toDouble();
    return double.tryParse(value?.toString() ?? '') ?? 0;
  }
}
