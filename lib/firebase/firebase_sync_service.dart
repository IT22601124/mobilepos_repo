import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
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

  // --- User Registration Cloud Storage (Firestore) ---
  // Internet is used ONLY during user registration to store user details in
  // Firebase Cloud Firestore for future use. All other app operations run
  // strictly offline against the local SQLite database.

  String _userDocId(String phone) => phone.trim().replaceAll('/', '_');

  Future<bool> hasInternetConnection() async {
    try {
      final results = await Connectivity().checkConnectivity();
      return results.any((r) => r != ConnectivityResult.none);
    } catch (e) {
      debugPrint('Connectivity check failed: $e');
      return false;
    }
  }

  /// Check if a user with the given phone or email already exists in Firestore
  Future<bool> userExistsInCloud({required String phone, String? email}) async {
    final trimmedPhone = phone.trim();
    final doc = await _firestore
        .collection('users')
        .doc(_userDocId(trimmedPhone))
        .get(const GetOptions(source: Source.server))
        .timeout(const Duration(seconds: 10));
    if (doc.exists) return true;

    final phoneQuery = await _firestore
        .collection('users')
        .where('phone', isEqualTo: trimmedPhone)
        .limit(1)
        .get(const GetOptions(source: Source.server))
        .timeout(const Duration(seconds: 10));
    if (phoneQuery.docs.isNotEmpty) return true;

    final trimmedEmail = email?.trim().toLowerCase() ?? '';
    if (trimmedEmail.isNotEmpty) {
      final emailQuery = await _firestore
          .collection('users')
          .where('email_lower', isEqualTo: trimmedEmail)
          .limit(1)
          .get(const GetOptions(source: Source.server))
          .timeout(const Duration(seconds: 10));
      if (emailQuery.docs.isNotEmpty) return true;
    }

    return false;
  }

  /// Store a newly registered cashier account in Cloud Firestore.
  /// Throws if offline or if the cloud write cannot be confirmed.
  Future<void> registerUserInCloud(Map<String, dynamic> userData) async {
    final phone = userData['phone']?.toString().trim() ?? '';
    if (phone.isEmpty) {
      throw 'Mobile number is required.';
    }

    final isOnline = await hasInternetConnection();
    if (!isOnline) {
      throw 'Internet connection is required to register. Please connect to the internet and try again.';
    }

    final email = userData['email']?.toString().trim() ?? '';
    final payload = <String, dynamic>{
      'username': userData['username']?.toString() ?? phone,
      'name': userData['name']?.toString().trim() ?? '',
      'phone': phone,
      'email': email,
      'email_lower': email.toLowerCase(),
      'password': userData['password']?.toString() ?? '',
      'role_id': 2, // Always Cashier
      'role': 'Cashier',
      'branch_id': userData['branch_id'] ?? 1,
      'status': userData['status'] ?? 1,
      'created_at': FieldValue.serverTimestamp(),
      'updated_at': FieldValue.serverTimestamp(),
    };

    try {
      await _firestore
          .collection('users')
          .doc(_userDocId(phone))
          .set(payload)
          .timeout(const Duration(seconds: 12));
      debugPrint('Registered cashier saved to Cloud Firestore: $phone');
    } on TimeoutException {
      throw 'Registration timed out while connecting to Firebase. Please check your internet connection and try again.';
    } on FirebaseException catch (e) {
      debugPrint('Cloud Firestore user save failed (${e.code}): ${e.message}');
      if (e.code == 'permission-denied') {
        throw 'Firebase Firestore permission denied. Please update Firestore rules for the "users" collection.';
      }
      throw 'Could not save registration to Firebase Cloud (${e.code}). Please try again.';
    } catch (e) {
      debugPrint('Cloud Firestore user save failed: $e');
      throw 'Could not save registration to Firebase Cloud. Please check your internet connection and try again.';
    }
  }
}
