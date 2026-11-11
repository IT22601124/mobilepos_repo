import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:mpos/database/database_helper.dart';

class FirebaseSyncService {
  static final FirebaseSyncService _instance = FirebaseSyncService._internal();
  factory FirebaseSyncService() => _instance;
  FirebaseSyncService._internal();

  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final DatabaseHelper _db = DatabaseHelper();

  bool _isSyncing = false;
  bool get isSyncing => _isSyncing;

  Future<void> init() async {
    try {
      _firestore.settings = const Settings(
        persistenceEnabled: true,
        cacheSizeBytes: Settings.CACHE_SIZE_UNLIMITED,
      );
      debugPrint('Firebase Firestore offline persistence enabled');
    } catch (e) {
      debugPrint('Error enabling Firestore persistence: $e');
    }
  }

  /// Sync local offline sales to Firebase Cloud Firestore
  Future<void> syncPendingSalesToCloud() async {
    if (_isSyncing) return;
    _isSyncing = true;

    try {
      final sales = await _db.getSales();
      final unsynced = sales.where((s) => s['sync_status'] == 0).toList();

      for (var sale in unsynced) {
        final docRef = _firestore.collection('sales').doc();
        await docRef.set({
          'id': sale['id'],
          'invoice_number': sale['invoice_number'],
          'payment_method': sale['payment_method'],
          'cashier_name': sale['cashier_name'],
          'customer_name': sale['customer_name'],
          'subtotal': sale['subtotal'],
          'tax': sale['tax'],
          'discount': sale['discount'],
          'total': sale['total'],
          'items': sale['items'],
          'created_at': sale['created_at'],
          'synced_at': FieldValue.serverTimestamp(),
        });

        // Mark as synced locally
        final db = await _db.database;
        await db.update(
          'sales',
          {'sync_status': 1},
          where: 'id = ?',
          whereArgs: [sale['id']],
        );
      }
      debugPrint('Synced ${unsynced.length} sales to Firebase');
    } catch (e) {
      debugPrint('Failed to sync sales to Firebase: $e');
    } finally {
      _isSyncing = false;
    }
  }

  /// Upload local products catalog to Cloud Firestore
  Future<void> uploadProductsToCloud() async {
    try {
      final products = await _db.getProducts();
      final batch = _firestore.batch();
      final collection = _firestore.collection('products');

      for (var product in products) {
        final docRef = collection.doc(product['id'].toString());
        batch.set(docRef, product, SetOptions(merge: true));
      }

      await batch.commit();
      debugPrint('Uploaded ${products.length} products to Firebase');
    } catch (e) {
      debugPrint('Error uploading products to Firebase: $e');
    }
  }

  /// Fetch products catalog from Cloud Firestore and cache in local SQLite
  Future<List<Map<String, dynamic>>> fetchProductsFromCloud() async {
    try {
      final snapshot = await _firestore.collection('products').get();
      final products = snapshot.docs.map((doc) => doc.data()).toList();

      if (products.isNotEmpty) {
        await _db.saveProducts(products);
      }
      return products;
    } catch (e) {
      debugPrint('Falling back to local SQLite products: $e');
      return await _db.getProducts();
    }
  }
}
