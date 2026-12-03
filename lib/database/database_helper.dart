import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';

class DatabaseHelper {
  static final DatabaseHelper _instance = DatabaseHelper._internal();
  factory DatabaseHelper() => _instance;
  DatabaseHelper._internal();

  static Database? _database;

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDatabase();
    return _database!;
  }

  Future<Database> _initDatabase() async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, 'mpos_offline.db');

    return await openDatabase(
      path,
      version: 3,
      onCreate: _onCreate,
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 3) {
          final existingCols = await db.rawQuery('PRAGMA table_info(sales)');
          final colNames = existingCols.map((c) => c['name']?.toString()).toSet();
          if (!colNames.contains('paid_amount')) {
            await db.execute('ALTER TABLE sales ADD COLUMN paid_amount REAL DEFAULT 0.0');
          }
          if (!colNames.contains('credit_amount')) {
            await db.execute('ALTER TABLE sales ADD COLUMN credit_amount REAL DEFAULT 0.0');
          }
          if (!colNames.contains('status')) {
            await db.execute("ALTER TABLE sales ADD COLUMN status TEXT DEFAULT 'completed'");
          }
          if (!colNames.contains('notes')) {
            await db.execute('ALTER TABLE sales ADD COLUMN notes TEXT');
          }
        }
      },
    );
  }

  Future<void> _onCreate(Database db, int version) async {
    // 1. Products Table
    await db.execute('''
      CREATE TABLE products (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        product_code TEXT,
        barcode TEXT,
        description TEXT,
        category_id INTEGER,
        brand_id INTEGER,
        unit_id INTEGER,
        cost_price REAL DEFAULT 0.0,
        selling_price REAL DEFAULT 0.0,
        price REAL DEFAULT 0.0,
        wholesale_price REAL DEFAULT 0.0,
        stock_quantity REAL DEFAULT 0.0,
        stock REAL DEFAULT 0.0,
        minimum_stock REAL DEFAULT 0.0,
        tax_rate REAL DEFAULT 0.0,
        discount_rate REAL DEFAULT 0.0,
        category TEXT,
        unit_name TEXT,
        image TEXT,
        is_weighted INTEGER DEFAULT 0,
        status INTEGER DEFAULT 1,
        created_at TEXT,
        updated_at TEXT
      )
    ''');

    // 2. Categories Table
    await db.execute('''
      CREATE TABLE categories (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT UNIQUE,
        description TEXT,
        status INTEGER DEFAULT 1
      )
    ''');

    // 3. Brands Table
    await db.execute('''
      CREATE TABLE brands (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT UNIQUE,
        description TEXT,
        status INTEGER DEFAULT 1
      )
    ''');

    // 4. Units Table
    await db.execute('''
      CREATE TABLE units (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT UNIQUE,
        short_name TEXT,
        status INTEGER DEFAULT 1
      )
    ''');

    // 5. Suppliers Table
    await db.execute('''
      CREATE TABLE suppliers (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT,
        company_name TEXT,
        email TEXT,
        phone TEXT,
        address TEXT,
        status INTEGER DEFAULT 1
      )
    ''');

    // 6. Product Suppliers Table
    await db.execute('''
      CREATE TABLE product_suppliers (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        product_id INTEGER,
        supplier_id INTEGER,
        supplier_price REAL DEFAULT 0.0
      )
    ''');

    // 7. Stock Movements Table
    await db.execute('''
      CREATE TABLE stock_movements (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        product_id INTEGER,
        type TEXT,
        quantity REAL DEFAULT 0.0,
        note TEXT,
        created_at TEXT
      )
    ''');

    // 8. Product Batches Table
    await db.execute('''
      CREATE TABLE product_batches (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        product_id INTEGER,
        batch_number TEXT,
        expiry_date TEXT,
        quantity REAL DEFAULT 0.0
      )
    ''');

    // 9. Product Images Table
    await db.execute('''
      CREATE TABLE product_images (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        product_id INTEGER,
        image_url TEXT
      )
    ''');

    // 10. Product Variants Table
    await db.execute('''
      CREATE TABLE product_variants (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        product_id INTEGER,
        variant_name TEXT,
        sku TEXT,
        price REAL DEFAULT 0.0,
        stock REAL DEFAULT 0.0
      )
    ''');

    // 11. Taxes Table
    await db.execute('''
      CREATE TABLE taxes (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT,
        rate REAL DEFAULT 0.0,
        status INTEGER DEFAULT 1
      )
    ''');

    // 12. Discounts Table
    await db.execute('''
      CREATE TABLE discounts (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT,
        type TEXT,
        value REAL DEFAULT 0.0,
        status INTEGER DEFAULT 1
      )
    ''');

    // 13. Customers Table
    await db.execute('''
      CREATE TABLE customers (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT,
        phone TEXT,
        email TEXT,
        address TEXT,
        credit_limit REAL DEFAULT 0.0,
        balance REAL DEFAULT 0.0,
        status INTEGER DEFAULT 1
      )
    ''');

    // 14. Customer Credit Transactions
    await db.execute('''
      CREATE TABLE customer_credit_transactions (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        customer_id INTEGER,
        transaction_type TEXT,
        amount REAL DEFAULT 0.0,
        balance_after REAL DEFAULT 0.0,
        note TEXT,
        created_at TEXT
      )
    ''');

    // 15. Branches Table
    await db.execute('''
      CREATE TABLE branches (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT,
        code TEXT,
        address TEXT,
        phone TEXT,
        status INTEGER DEFAULT 1
      )
    ''');

    // 16. Roles Table
    await db.execute('''
      CREATE TABLE roles (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT,
        description TEXT
      )
    ''');

    // 17. Users Table
    await db.execute('''
      CREATE TABLE users (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        username TEXT,
        password TEXT,
        name TEXT,
        phone TEXT,
        email TEXT,
        role_id INTEGER DEFAULT 2,
        branch_id INTEGER DEFAULT 1,
        status INTEGER DEFAULT 1
      )
    ''');

    // 18. Sales Table
    await db.execute('''
      CREATE TABLE sales (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        invoice_number TEXT,
        payment_method TEXT,
        cashier_name TEXT,
        customer_name TEXT,
        customer_id INTEGER,
        subtotal REAL DEFAULT 0.0,
        tax REAL DEFAULT 0.0,
        discount REAL DEFAULT 0.0,
        total REAL DEFAULT 0.0,
        paid_amount REAL DEFAULT 0.0,
        credit_amount REAL DEFAULT 0.0,
        status TEXT DEFAULT 'completed',
        notes TEXT,
        items TEXT,
        created_at TEXT,
        sync_status INTEGER DEFAULT 0
      )
    ''');

    // 19. Sync Queue Table
    await db.execute('''
      CREATE TABLE sync_queue (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        endpoint TEXT,
        payload TEXT,
        created_at TEXT,
        retry_count INTEGER DEFAULT 0
      )
    ''');

    // 20. Store Profile Table
    await db.execute('''
      CREATE TABLE store_profile (
        id INTEGER PRIMARY KEY DEFAULT 1,
        data TEXT
      )
    ''');

    // 21. POS Settings Table
    await db.execute('''
      CREATE TABLE pos_settings (
        key TEXT PRIMARY KEY,
        value TEXT
      )
    ''');

    // --- SEED INITIAL DEFAULT DATA ---
    await _seedInitialData(db);
  }

  Future<void> _seedInitialData(Database db) async {
    // System Roles (required for cashier registration & role mapping)
    await db.insert('roles', {'id': 1, 'name': 'Super Admin', 'description': 'Full System Access'});
    await db.insert('roles', {'id': 2, 'name': 'Cashier', 'description': 'POS Terminal User'});

    // Default App Configuration Settings
    await db.insert('pos_settings', {
      'key': 'posSettings',
      'value': jsonEncode({
        'enable_tax': true,
        'enable_discount': true,
        'default_currency': 'LKR',
        'receipt_paper_width': '80mm',
        'auto_print_receipt': false,
      })
    });

    await db.insert('pos_settings', {
      'key': 'posSettingsPaymentMethods',
      'value': jsonEncode({
        'methods': ['Cash', 'Card', 'Credit', 'Wallet']
      })
    });

    await db.insert('pos_settings', {
      'key': 'posSettingsReceipt',
      'value': jsonEncode({
        'show_logo': true,
        'show_footer': true,
        'header_title': '',
        'footer_message': 'Thank you for your business!'
      })
    });

    await db.insert('pos_settings', {
      'key': 'posSettingsDiscountRules',
      'value': jsonEncode({
        'max_discount_percentage': 50.0,
        'require_manager_approval': false
      })
    });
  }

  // --- Helper Mapping ---

  String endpointToTable(String endpoint) {
    final clean = endpoint.trim().replaceAll('/api/', '').split('?').first;
    switch (clean) {
      case 'products':
        return 'products';
      case 'categories':
        return 'categories';
      case 'brands':
        return 'brands';
      case 'units':
        return 'units';
      case 'suppliers':
        return 'suppliers';
      case 'product-suppliers':
        return 'product_suppliers';
      case 'stock-movements':
        return 'stock_movements';
      case 'product-batches':
        return 'product_batches';
      case 'product-images':
        return 'product_images';
      case 'product-variants':
        return 'product_variants';
      case 'taxes':
        return 'taxes';
      case 'discounts':
        return 'discounts';
      case 'customers':
        return 'customers';
      case 'customer-credit-transactions':
        return 'customer_credit_transactions';
      case 'branches':
        return 'branches';
      case 'roles':
        return 'roles';
      case 'auth':
      case 'auth/users':
        return 'users';
      case 'pos-sales':
      case 'sales':
        return 'sales';
      default:
        return clean.replaceAll('-', '_');
    }
  }

  // --- General Table CRUD ---

  Future<List<Map<String, dynamic>>> queryEndpoint(
    String endpoint, {
    String? search,
  }) async {
    final table = endpointToTable(endpoint);
    final db = await database;

    try {
      List<Map<String, dynamic>> rawRows;
      if (search != null && search.trim().isNotEmpty) {
        final queryStr = '%${search.trim()}%';
        if (table == 'products') {
          rawRows = await db.query(
            table,
            where: 'name LIKE ? OR product_code LIKE ? OR barcode LIKE ?',
            whereArgs: [queryStr, queryStr, queryStr],
            orderBy: 'id DESC',
          );
        } else if (table == 'categories' || table == 'brands' || table == 'units' || table == 'taxes' || table == 'discounts' || table == 'roles') {
          rawRows = await db.query(
            table,
            where: 'name LIKE ?',
            whereArgs: [queryStr],
            orderBy: 'id DESC',
          );
        } else if (table == 'customers' || table == 'suppliers' || table == 'users' || table == 'branches') {
          rawRows = await db.query(
            table,
            where: 'name LIKE ? OR phone LIKE ?',
            whereArgs: [queryStr, queryStr],
            orderBy: 'id DESC',
          );
        } else {
          rawRows = await db.query(table, orderBy: 'id DESC');
        }
      } else {
        rawRows = await db.query(table, orderBy: 'id DESC');
      }

      return await _enrichRows(db, table, rawRows);
    } catch (e) {
      debugPrint('Error querying table $table for endpoint $endpoint: $e');
      return [];
    }
  }

  Future<Map<int, Map<String, dynamic>>> _lookupMapById(
    Database db,
    String table,
  ) async {
    try {
      final rows = await db.query(table);
      return {
        for (final row in rows)
          if (row['id'] is int) row['id'] as int: row,
      };
    } catch (_) {
      return {};
    }
  }

  Future<List<Map<String, dynamic>>> _enrichRows(
    Database db,
    String table,
    List<Map<String, dynamic>> rawRows,
  ) async {
    if (rawRows.isEmpty) return rawRows;
    final rows = rawRows.map((r) => Map<String, dynamic>.from(r)).toList();

    switch (table) {
      case 'products':
        final categories = await _lookupMapById(db, 'categories');
        final brands = await _lookupMapById(db, 'brands');
        final units = await _lookupMapById(db, 'units');
        for (final row in rows) {
          final catId = int.tryParse(row['category_id']?.toString() ?? '');
          if (catId != null && categories[catId] != null) {
            final catName = categories[catId]!['name']?.toString();
            if (catName != null && catName.isNotEmpty) {
              row['category_name'] = catName;
              row['category'] = catName;
            }
          }
          final brandId = int.tryParse(row['brand_id']?.toString() ?? '');
          if (brandId != null && brands[brandId] != null) {
            row['brand_name'] = brands[brandId]!['name']?.toString();
          }
          final unitId = int.tryParse(row['unit_id']?.toString() ?? '');
          if (unitId != null && units[unitId] != null) {
            final shortName = units[unitId]!['short_name']?.toString();
            final name = units[unitId]!['name']?.toString();
            row['unit_name'] = (shortName != null && shortName.isNotEmpty)
                ? shortName
                : (name ?? row['unit_name']);
          }
        }
        break;

      case 'customer_credit_transactions':
        final customers = await _lookupMapById(db, 'customers');
        for (final row in rows) {
          final custId = int.tryParse(row['customer_id']?.toString() ?? '');
          final cust = custId != null ? customers[custId] : null;
          row['customer_name'] =
              cust?['name']?.toString() ?? 'Walk-in customer';
          if (cust?['phone'] != null && cust!['phone'].toString().isNotEmpty) {
            row['customer_phone'] = cust['phone'].toString();
          }
        }
        break;

      case 'stock_movements':
        final products = await _lookupMapById(db, 'products');
        for (final row in rows) {
          final prodId = int.tryParse(row['product_id']?.toString() ?? '');
          final prod = prodId != null ? products[prodId] : null;
          row['product_name'] = prod?['name']?.toString() ?? 'Unknown product';
          row['product_code'] =
              prod?['product_code']?.toString() ?? prod?['barcode']?.toString() ?? '-';
          row['remarks'] ??= row['note'];
        }
        break;

      case 'product_suppliers':
        final products = await _lookupMapById(db, 'products');
        final suppliers = await _lookupMapById(db, 'suppliers');
        for (final row in rows) {
          final prodId = int.tryParse(row['product_id']?.toString() ?? '');
          final supId = int.tryParse(row['supplier_id']?.toString() ?? '');
          row['product_name'] =
              products[prodId]?['name']?.toString() ?? 'Unknown product';
          row['supplier_name'] =
              suppliers[supId]?['name']?.toString() ?? 'Unknown supplier';
        }
        break;

      case 'product_batches':
      case 'product_images':
      case 'product_variants':
        final products = await _lookupMapById(db, 'products');
        for (final row in rows) {
          final prodId = int.tryParse(row['product_id']?.toString() ?? '');
          final prod = prodId != null ? products[prodId] : null;
          row['product_name'] = prod?['name']?.toString() ?? 'Unknown product';
          if (prod?['product_code'] != null) {
            row['product_code'] = prod!['product_code'].toString();
          }
        }
        break;

      case 'users':
        final roles = await _lookupMapById(db, 'roles');
        final branches = await _lookupMapById(db, 'branches');
        for (final row in rows) {
          final roleId = int.tryParse(row['role_id']?.toString() ?? '');
          final branchId = int.tryParse(row['branch_id']?.toString() ?? '');
          row['role_name'] =
              roles[roleId]?['name']?.toString() ?? (roleId == 1 ? 'Super Admin' : 'Cashier');
          row['branch_name'] =
              branches[branchId]?['name']?.toString() ?? 'Main Branch';
        }
        break;

      case 'sales':
        final customers = await _lookupMapById(db, 'customers');
        for (final row in rows) {
          final existingName = row['customer_name']?.toString().trim() ?? '';
          if (existingName.isEmpty) {
            final custId = int.tryParse(row['customer_id']?.toString() ?? '');
            row['customer_name'] =
                customers[custId]?['name']?.toString() ?? 'Walk-in customer';
          }
        }
        break;
    }

    return rows;
  }

  Future<Set<String>> _tableColumns(Database db, String table) async {
    final info = await db.rawQuery('PRAGMA table_info($table)');
    return info
        .map((row) => row['name']?.toString())
        .whereType<String>()
        .toSet();
  }

  Future<int> insertEndpoint(String endpoint, Map<String, dynamic> rawData) async {
    final table = endpointToTable(endpoint);
    final db = await database;

    final data = Map<String, dynamic>.from(rawData);
    data.remove('id'); // Auto-increment

    // Set prices/stock/relation name fallbacks for product
    if (table == 'products') {
      if (data['selling_price'] != null && data['price'] == null) {
        data['price'] = _toDouble(data['selling_price']);
      }
      if (data['price'] != null && data['selling_price'] == null) {
        data['selling_price'] = _toDouble(data['price']);
      }
      if (data['stock_quantity'] != null && data['stock'] == null) {
        data['stock'] = _toDouble(data['stock_quantity']);
      }
      if (data['stock'] != null && data['stock_quantity'] == null) {
        data['stock_quantity'] = _toDouble(data['stock']);
      }
      await _populateProductRelationNames(db, data);
      data['created_at'] = DateTime.now().toIso8601String();
      data['updated_at'] = DateTime.now().toIso8601String();
    } else if (table == 'customer_credit_transactions') {
      final type = (data['transaction_type'] ?? data['type'] ?? 'credit_sale')
          .toString()
          .toLowerCase();
      final amount = _toDouble(data['amount']);
      final customerId = int.tryParse(data['customer_id']?.toString() ?? '');
      data['transaction_type'] = type;
      if (data['note'] == null && data['remarks'] != null) {
        data['note'] = data['remarks'].toString();
      }
      data['created_at'] ??= DateTime.now().toIso8601String();

      if (customerId != null) {
        final custRows = await db.query(
          'customers',
          where: 'id = ?',
          whereArgs: [customerId],
          limit: 1,
        );
        if (custRows.isNotEmpty) {
          final currentBalance = _toDouble(custRows.first['balance']);
          final double newBalance = type == 'payment'
              ? (currentBalance - amount).clamp(0.0, double.infinity).toDouble()
              : currentBalance + amount;
          data['balance_after'] = newBalance;
          await db.update(
            'customers',
            {'balance': newBalance},
            where: 'id = ?',
            whereArgs: [customerId],
          );
        }
      }
    } else if (table == 'stock_movements') {
      final type = (data['type'] ?? 'adjustment').toString().toLowerCase();
      final qty = _toDouble(data['quantity']);
      final productId = int.tryParse(data['product_id']?.toString() ?? '');
      if (data['note'] == null && data['remarks'] != null) {
        data['note'] = data['remarks'].toString();
      }
      data['created_at'] ??= DateTime.now().toIso8601String();

      if (productId != null && qty != 0) {
        if (type == 'sale') {
          await reduceProductStock(productId, qty.abs());
        } else if (type == 'purchase' || type == 'return') {
          await db.rawUpdate(
            'UPDATE products SET stock_quantity = stock_quantity + ?, stock = stock + ? WHERE id = ?',
            [qty.abs(), qty.abs(), productId],
          );
        } else if (type == 'adjustment') {
          await db.rawUpdate(
            'UPDATE products SET stock_quantity = MAX(0, stock_quantity + ?), stock = MAX(0, stock + ?) WHERE id = ?',
            [qty, qty, productId],
          );
        }
      }
    }

    // Normalize booleans to 1/0 for SQLite and strip unknown columns
    final validCols = await _tableColumns(db, table);
    final sanitized = <String, dynamic>{};
    for (final entry in data.entries) {
      if (validCols.isEmpty || validCols.contains(entry.key)) {
        final val = entry.value;
        sanitized[entry.key] = val is bool ? (val ? 1 : 0) : val;
      }
    }

    return await db.insert(table, sanitized, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<int> updateEndpoint(String endpoint, int id, Map<String, dynamic> rawData) async {
    final table = endpointToTable(endpoint);
    final db = await database;

    final data = Map<String, dynamic>.from(rawData);
    data.remove('id');

    if (table == 'products') {
      if (data['selling_price'] != null) data['price'] = _toDouble(data['selling_price']);
      if (data['stock_quantity'] != null) data['stock'] = _toDouble(data['stock_quantity']);
      await _populateProductRelationNames(db, data);
      data['updated_at'] = DateTime.now().toIso8601String();
    }

    final validCols = await _tableColumns(db, table);
    final sanitized = <String, dynamic>{};
    for (final entry in data.entries) {
      if (validCols.isEmpty || validCols.contains(entry.key)) {
        final val = entry.value;
        sanitized[entry.key] = val is bool ? (val ? 1 : 0) : val;
      }
    }

    return await db.update(table, sanitized, where: 'id = ?', whereArgs: [id]);
  }

  Future<void> _populateProductRelationNames(
    Database db,
    Map<String, dynamic> data,
  ) async {
    final categoryId = int.tryParse(data['category_id']?.toString() ?? '');
    if (categoryId != null) {
      final rows = await db.query(
        'categories',
        columns: ['name'],
        where: 'id = ?',
        whereArgs: [categoryId],
        limit: 1,
      );
      if (rows.isNotEmpty && rows.first['name'] != null) {
        data['category'] = rows.first['name'].toString();
      }
    }

    final unitId = int.tryParse(data['unit_id']?.toString() ?? '');
    if (unitId != null) {
      final rows = await db.query(
        'units',
        columns: ['short_name', 'name'],
        where: 'id = ?',
        whereArgs: [unitId],
        limit: 1,
      );
      if (rows.isNotEmpty) {
        final shortName = rows.first['short_name']?.toString();
        final name = rows.first['name']?.toString();
        if (shortName != null && shortName.isNotEmpty) {
          data['unit_name'] = shortName;
        } else if (name != null && name.isNotEmpty) {
          data['unit_name'] = name;
        }
      }
    }
  }

  Future<int> deleteEndpoint(String endpoint, int id) async {
    final table = endpointToTable(endpoint);
    final db = await database;
    return await db.delete(table, where: 'id = ?', whereArgs: [id]);
  }

  Future<List<Map<String, dynamic>>> getLookupOptions(String endpoint) async {
    final list = await queryEndpoint(endpoint);
    return list;
  }

  // --- POS Settings ---

  Future<Map<String, dynamic>> getSettingsByKey(String key) async {
    final db = await database;
    final res = await db.query('pos_settings', where: 'key = ?', whereArgs: [key]);
    if (res.isNotEmpty && res.first['value'] != null) {
      try {
        return jsonDecode(res.first['value'] as String);
      } catch (e) {
        return {};
      }
    }
    return {};
  }

  Future<void> saveSettingsByKey(String key, Map<String, dynamic> data) async {
    final db = await database;
    await db.insert(
      'pos_settings',
      {'key': key, 'value': jsonEncode(data)},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  // --- Reports & Dashboard Calculation ---

  bool _isCompletedSale(Map<String, dynamic> sale) {
    final status = sale['status']?.toString().toLowerCase() ?? 'completed';
    return status != 'held' && status != 'cancelled' && status != 'void';
  }

  double _saleCollected(Map<String, dynamic> sale) {
    final total = _toDouble(sale['total']);
    final method = (sale['payment_method'] ?? 'cash').toString().toLowerCase();
    final hasPaid = sale.containsKey('paid_amount') && sale['paid_amount'] != null;
    final hasCredit = sale.containsKey('credit_amount') && sale['credit_amount'] != null;

    if (method.contains('credit')) {
      if (hasPaid) return _toDouble(sale['paid_amount']).clamp(0.0, total);
      if (hasCredit) return (total - _toDouble(sale['credit_amount'])).clamp(0.0, total);
      return 0.0;
    }
    if (hasPaid) {
      final paid = _toDouble(sale['paid_amount']);
      if (paid > 0) return paid > total ? total : paid;
    }
    return total;
  }

  double _saleCreditDue(Map<String, dynamic> sale) {
    final total = _toDouble(sale['total']);
    final method = (sale['payment_method'] ?? 'cash').toString().toLowerCase();
    final hasCredit = sale.containsKey('credit_amount') && sale['credit_amount'] != null;
    if (hasCredit) {
      final credit = _toDouble(sale['credit_amount']);
      if (credit > 0 || !method.contains('credit')) return credit;
    }
    if (method.contains('credit')) {
      return (total - _saleCollected(sale)).clamp(0.0, total);
    }
    return 0.0;
  }

  List<Map<String, dynamic>> _parseSaleItems(dynamic rawItems) {
    if (rawItems is List) {
      return rawItems
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    }
    if (rawItems is String && rawItems.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawItems);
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

  Future<Map<String, dynamic>> getDashboardSummary() async {
    final db = await database;
    final allSales = await db.query('sales', orderBy: 'id DESC');
    final completedSales = allSales.where(_isCompletedSale).toList();
    final storeProfile = await getStoreProfile();
    final now = DateTime.now();

    double netSales = 0.0;
    double collected = 0.0;
    double creditDue = 0.0;
    double itemsSold = 0.0;
    double todaySales = 0.0;

    final Map<String, Map<String, dynamic>> cashierMap = {};

    // Prepare last 7 calendar days chart buckets (oldest -> today)
    const dayLabels = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    final List<DateTime> last7Days = List.generate(7, (i) {
      final d = now.subtract(Duration(days: 6 - i));
      return DateTime(d.year, d.month, d.day);
    });
    final Map<String, double> dailyTotals = {
      for (final d in last7Days)
        '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}': 0.0,
    };

    for (final sale in completedSales) {
      final total = _toDouble(sale['total']);
      final saleCollected = _saleCollected(sale);
      final saleCredit = _saleCreditDue(sale);

      netSales += total;
      collected += saleCollected;
      creditDue += saleCredit;

      final items = _parseSaleItems(sale['items']);
      for (final item in items) {
        itemsSold += _toDouble(item['quantity'] ?? item['qty'] ?? 1);
      }

      final createdAt = DateTime.tryParse(sale['created_at']?.toString() ?? '');
      if (createdAt != null) {
        if (createdAt.year == now.year &&
            createdAt.month == now.month &&
            createdAt.day == now.day) {
          todaySales += total;
        }
        final key =
            '${createdAt.year}-${createdAt.month.toString().padLeft(2, '0')}-${createdAt.day.toString().padLeft(2, '0')}';
        if (dailyTotals.containsKey(key)) {
          dailyTotals[key] = (dailyTotals[key] ?? 0.0) + total;
        }
      }

      final cashier = (sale['cashier_name']?.toString().trim().isNotEmpty ?? false)
          ? sale['cashier_name'].toString().trim()
          : 'Cashier';
      cashierMap.putIfAbsent(cashier, () => {
        'cashier_name': cashier,
        'role': 'Cashier',
        'total_sales': 0.0,
        'collected': 0.0,
        'credit': 0.0,
        'sales_count': 0,
      });
      cashierMap[cashier]!['total_sales'] =
          (cashierMap[cashier]!['total_sales'] as double) + total;
      cashierMap[cashier]!['collected'] =
          (cashierMap[cashier]!['collected'] as double) + saleCollected;
      cashierMap[cashier]!['credit'] =
          (cashierMap[cashier]!['credit'] as double) + saleCredit;
      cashierMap[cashier]!['sales_count'] =
          (cashierMap[cashier]!['sales_count'] as int) + 1;
    }

    final chart = last7Days.map((d) {
      final key =
          '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
      return {
        'label': dayLabels[d.weekday - 1],
        'date': key,
        'total': dailyTotals[key] ?? 0.0,
      };
    }).toList();

    const todayTarget = 100000.0;
    final targetProgress = todayTarget > 0 ? (todaySales / todayTarget) * 100 : 0.0;

    return {
      'store_profile': storeProfile,
      'metrics': {
        'net_sales': netSales,
        'collected': collected,
        'credit_due': creditDue,
        'items_sold': itemsSold,
        'today_sales': todaySales,
        'today_target': todayTarget,
        'target_progress': targetProgress,
      },
      'chart': chart,
      'cashier_summaries': cashierMap.values.toList(),
      'recent_sales': completedSales.take(10).toList(),
    };
  }

  Future<Map<String, dynamic>> generateReport(
    String endpoint, {
    String dateFilter = 'All',
    DateTimeRange? customRange,
  }) async {
    final db = await database;
    final allSales = await db.query('sales', orderBy: 'id DESC');
    final completedSales = allSales.where(_isCompletedSale).toList();

    final List<Map<String, dynamic>> filteredSales = [];
    final now = DateTime.now();
    final filterLower = dateFilter.toLowerCase();

    for (final sale in completedSales) {
      final dateStr = sale['created_at']?.toString();
      if (dateStr == null) {
        if (filterLower == 'all') filteredSales.add(sale);
        continue;
      }
      final date = DateTime.tryParse(dateStr);
      if (date == null) {
        if (filterLower == 'all') filteredSales.add(sale);
        continue;
      }

      if (filterLower == 'today' || filterLower == 'daily') {
        if (date.year == now.year && date.month == now.month && date.day == now.day) {
          filteredSales.add(sale);
        }
      } else if (filterLower == 'this week' || filterLower == 'weekly') {
        final startOfWeekRaw = now.subtract(Duration(days: now.weekday - 1));
        final startOfWeek = DateTime(startOfWeekRaw.year, startOfWeekRaw.month, startOfWeekRaw.day);
        if (!date.isBefore(startOfWeek)) {
          filteredSales.add(sale);
        }
      } else if (filterLower == 'this month' || filterLower == 'monthly') {
        if (date.year == now.year && date.month == now.month) {
          filteredSales.add(sale);
        }
      } else if (filterLower == 'yearly' || filterLower == 'this year') {
        if (date.year == now.year) {
          filteredSales.add(sale);
        }
      } else if (filterLower == 'custom' && customRange != null) {
        final start = DateTime(customRange.start.year, customRange.start.month, customRange.start.day);
        final endExclusive = DateTime(customRange.end.year, customRange.end.month, customRange.end.day + 1);
        if (!date.isBefore(start) && date.isBefore(endExclusive)) {
          filteredSales.add(sale);
        }
      } else {
        filteredSales.add(sale);
      }
    }

    double grossSales = 0.0;
    double netSales = 0.0;
    double collectedTotal = 0.0;
    double creditDueTotal = 0.0;
    double totalTax = 0.0;
    double totalDiscount = 0.0;
    double cashSales = 0.0;
    double cardSales = 0.0;
    double walletSales = 0.0;
    double creditSales = 0.0;
    double totalItemsSold = 0.0;
    int cashCount = 0;
    int cardCount = 0;
    int walletCount = 0;
    int creditCount = 0;

    for (final sale in filteredSales) {
      final total = _toDouble(sale['total']);
      final subtotal = _toDouble(sale['subtotal']);
      final tax = _toDouble(sale['tax']);
      final discount = _toDouble(sale['discount']);
      final saleCollected = _saleCollected(sale);
      final saleCredit = _saleCreditDue(sale);
      final method = (sale['payment_method'] ?? 'cash').toString().toLowerCase();

      grossSales += subtotal > 0 ? subtotal : total;
      netSales += total;
      collectedTotal += saleCollected;
      creditDueTotal += saleCredit;
      totalTax += tax;
      totalDiscount += discount;

      for (final item in _parseSaleItems(sale['items'])) {
        totalItemsSold += _toDouble(item['quantity'] ?? item['qty'] ?? 1);
      }

      if (method.contains('credit')) {
        creditSales += saleCredit;
        creditCount += 1;
        if (saleCollected > 0) {
          cashSales += saleCollected;
        }
      } else if (method.contains('card')) {
        cardSales += total;
        cardCount += 1;
      } else if (method.contains('mobile') || method.contains('wallet') || method.contains('online')) {
        walletSales += total;
        walletCount += 1;
      } else {
        cashSales += total;
        cashCount += 1;
      }
    }

    final totalOrders = filteredSales.length;
    final cleanEndpoint = endpoint.replaceAll('/api/', '');

    if (cleanEndpoint.contains('summary')) {
      return {
        'total_sales': netSales,
        'gross_sales': grossSales,
        'net_sales': netSales,
        'collected': collectedTotal,
        'credit_due': creditDueTotal,
        'total_orders': totalOrders,
        'items_sold': totalItemsSold,
        'total_tax': totalTax,
        'total_discount': totalDiscount,
        'cash_sales': cashSales,
        'card_sales': cardSales,
        'wallet_sales': walletSales,
        'credit_sales': creditSales,
      };
    }

    if (cleanEndpoint.contains('cashiers')) {
      final Map<String, Map<String, dynamic>> cashierMap = {};
      for (final sale in filteredSales) {
        final cashier = (sale['cashier_name']?.toString().trim().isNotEmpty ?? false)
            ? sale['cashier_name'].toString().trim()
            : 'Cashier';
        final total = _toDouble(sale['total']);
        final saleCollected = _saleCollected(sale);
        final saleCredit = _saleCreditDue(sale);

        cashierMap.putIfAbsent(cashier, () => {
          'cashier_name': cashier,
          'role': 'Cashier',
          'total_sales': 0.0,
          'collected': 0.0,
          'credit': 0.0,
          'sales_count': 0,
        });

        cashierMap[cashier]!['total_sales'] =
            (cashierMap[cashier]!['total_sales'] as double) + total;
        cashierMap[cashier]!['collected'] =
            (cashierMap[cashier]!['collected'] as double) + saleCollected;
        cashierMap[cashier]!['credit'] =
            (cashierMap[cashier]!['credit'] as double) + saleCredit;
        cashierMap[cashier]!['sales_count'] =
            (cashierMap[cashier]!['sales_count'] as int) + 1;
      }

      return {
        'cashier_summaries': cashierMap.values.toList(),
        'rows': cashierMap.values.toList(),
      };
    }

    if (cleanEndpoint.contains('payments')) {
      final paymentRows = [
        {'method': 'Cash', 'orders': cashCount, 'total_amount': cashSales},
        {'method': 'Card', 'orders': cardCount, 'total_amount': cardSales},
        {'method': 'Wallet / Mobile', 'orders': walletCount, 'total_amount': walletSales},
        {'method': 'Credit', 'orders': creditCount, 'total_amount': creditSales},
      ];
      return {
        'collected': collectedTotal,
        'credit_due': creditDueTotal,
        'payments': paymentRows,
        'rows': paymentRows,
      };
    }

    if (cleanEndpoint.contains('tax')) {
      return {
        'gross_sales': grossSales,
        'total_discount': totalDiscount,
        'total_tax': totalTax,
        'net_sales': netSales,
        'total_orders': totalOrders,
        'rows': filteredSales.map((s) => {
          'invoice_number': s['invoice_number'],
          'subtotal': s['subtotal'],
          'discount': s['discount'],
          'tax': s['tax'],
          'total': s['total'],
          'created_at': s['created_at'],
        }).toList(),
      };
    }

    if (cleanEndpoint.contains('products') || cleanEndpoint.contains('items')) {
      final allProducts = await db.query('products', columns: ['id', 'name']);
      final productNameById = {
        for (final p in allProducts) p['id']?.toString() ?? '': p['name']?.toString() ?? 'Item',
      };

      final Map<String, Map<String, dynamic>> itemMap = {};
      for (final sale in filteredSales) {
        final items = _parseSaleItems(sale['items']);
        for (final item in items) {
          final productId = (item['product_id'] ?? item['id'])?.toString() ?? '';
          final name = (item['name'] ??
                  item['product_name'] ??
                  productNameById[productId] ??
                  'Item')
              .toString();
          final qty = _toDouble(item['quantity'] ?? item['qty'] ?? 1);
          final price = _toDouble(item['price'] ?? item['unit_price'] ?? item['selling_price']);
          final lineTotal = _toDouble(item['line_total']);
          final total = lineTotal > 0 ? lineTotal : qty * price;

          itemMap.putIfAbsent(name, () => {
            'product_name': name,
            'quantity_sold': 0.0,
            'total_revenue': 0.0,
          });
          itemMap[name]!['quantity_sold'] =
              (itemMap[name]!['quantity_sold'] as double) + qty;
          itemMap[name]!['total_revenue'] =
              (itemMap[name]!['total_revenue'] as double) + total;
        }
      }

      return {
        'items': itemMap.values.toList(),
        'rows': itemMap.values.toList(),
      };
    }

    if (cleanEndpoint.contains('inventory')) {
      final products = await db.query('products');
      final List<Map<String, dynamic>> invList = [];
      for (final p in products) {
        final stock = _toDouble(p['stock_quantity'] ?? p['stock']);
        final minStock = _toDouble(p['minimum_stock']);
        invList.add({
          'product_name': p['name'],
          'product_code': p['product_code'],
          'current_stock': stock,
          'minimum_stock': minStock,
          'status': stock <= 0 ? 'Out of Stock' : (stock <= minStock ? 'Low Stock' : 'In Stock'),
        });
      }
      return {
        'inventory': invList,
        'rows': invList,
      };
    }

    if (cleanEndpoint.contains('credit')) {
      final rawCustomers = await db.query('customers', where: 'balance > 0', orderBy: 'balance DESC');
      final rawTxns = await db.query('customer_credit_transactions', orderBy: 'id DESC');
      final enrichedTxns = await _enrichRows(db, 'customer_credit_transactions', rawTxns);
      final customers = rawCustomers.map((c) => {
        'customer_name': c['name'],
        'phone': c['phone'],
        'credit_limit': c['credit_limit'],
        'balance_due': c['balance'],
      }).toList();
      final transactions = enrichedTxns.map((t) => {
        'customer_name': t['customer_name'],
        'type': t['transaction_type'],
        'amount': t['amount'],
        'balance_after': t['balance_after'],
        'note': t['note'],
        'date': t['created_at'],
      }).toList();
      final totalCustomerCredit = rawCustomers.fold<double>(
        0.0,
        (sum, c) => sum + _toDouble(c['balance']),
      );
      return {
        'total_credit_due': totalCustomerCredit,
        'credit_sales_in_period': creditDueTotal,
        'customers_with_credit': customers,
        'transactions': transactions,
      };
    }

    // Default sales report list
    final salesRows = filteredSales.map((s) => {
      'invoice_number': s['invoice_number'],
      'customer_name': s['customer_name'] ?? 'Walk-in customer',
      'cashier_name': s['cashier_name'] ?? 'Cashier',
      'payment_method': s['payment_method'] ?? 'Cash',
      'total': s['total'],
      'paid_amount': _saleCollected(s),
      'credit_amount': _saleCreditDue(s),
      'date': s['created_at'],
    }).toList();
    return {
      'total_sales': netSales,
      'collected': collectedTotal,
      'credit_due': creditDueTotal,
      'total_orders': totalOrders,
      'sales': salesRows,
    };
  }

  // --- Catalog Operations ---

  Future<void> saveProducts(List<Map<String, dynamic>> products) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.delete('products');
      for (var product in products) {
        await txn.insert('products', product, conflictAlgorithm: ConflictAlgorithm.replace);
      }
    });
  }

  Future<List<Map<String, dynamic>>> getProducts() async {
    final db = await database;
    return await db.query('products', orderBy: 'id DESC');
  }

  Future<void> saveCategories(List<String> categories) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.delete('categories');
      for (var name in categories) {
        await txn.insert('categories', {'name': name, 'status': 1}, conflictAlgorithm: ConflictAlgorithm.replace);
      }
    });
  }

  Future<List<String>> getCategories() async {
    final db = await database;
    final res = await db.query('categories', orderBy: 'name ASC');
    return res.map((e) => e['name'] as String).toList();
  }

  Future<void> saveCustomers(List<Map<String, dynamic>> customers) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.delete('customers');
      for (var customer in customers) {
        await txn.insert('customers', customer, conflictAlgorithm: ConflictAlgorithm.replace);
      }
    });
  }

  Future<List<Map<String, dynamic>>> getCustomers() async {
    final db = await database;
    return await db.query('customers', orderBy: 'id DESC');
  }

  Future<void> saveStoreProfile(Map<String, dynamic> profile) async {
    final db = await database;
    await db.insert(
      'store_profile',
      {'id': 1, 'data': jsonEncode(profile)},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<Map<String, dynamic>> getStoreProfile() async {
    final db = await database;
    final res = await db.query('store_profile', where: 'id = ?', whereArgs: [1]);
    if (res.isNotEmpty && res.first['data'] != null) {
      try {
        return jsonDecode(res.first['data'] as String);
      } catch (_) {}
    }
    return {};
  }

  // --- Sync Queue Operations ---

  Future<void> addToQueue(String endpoint, Map<String, dynamic> payload) async {
    final db = await database;
    await db.insert('sync_queue', {
      'endpoint': endpoint,
      'payload': jsonEncode(payload),
      'created_at': DateTime.now().toIso8601String(),
    });
  }

  Future<List<Map<String, dynamic>>> getQueue() async {
    final db = await database;
    return await db.query('sync_queue', orderBy: 'created_at ASC');
  }

  Future<void> removeFromQueue(int id) async {
    final db = await database;
    await db.delete('sync_queue', where: 'id = ?', whereArgs: [id]);
  }

  Future<void> incrementRetryCount(int id) async {
    final db = await database;
    await db.rawUpdate(
      'UPDATE sync_queue SET retry_count = retry_count + 1 WHERE id = ?',
      [id],
    );
  }

  // --- Offline Sales Operations ---

  Future<int> insertSale(Map<String, dynamic> saleData) async {
    final db = await database;
    final now = saleData['created_at']?.toString() ?? DateTime.now().toIso8601String();
    final invoiceNumber = (saleData['invoice_number'] ?? saleData['sale_no'])?.toString() ??
        'POS-${DateTime.now().millisecondsSinceEpoch}';
    final status = saleData['status']?.toString().toLowerCase() ?? 'completed';
    final isHeld = status == 'held';

    final subtotal = _toDouble(saleData['subtotal']);
    final tax = _toDouble(saleData['tax'] ?? saleData['tax_total']);
    final discount = _toDouble(saleData['discount'] ?? saleData['discount_total']);
    final total = _toDouble(saleData['total'] ?? saleData['grand_total']);
    final paymentMethod = (saleData['payment_method'] ?? 'cash').toString();
    final methodLower = paymentMethod.toLowerCase();

    final rawPaid = _toDouble(saleData['paid_amount']);
    final rawCredit = _toDouble(saleData['credit_amount'] ?? saleData['balance_amount']);

    double paidAmount;
    double creditAmount;
    if (isHeld) {
      paidAmount = 0.0;
      creditAmount = 0.0;
    } else if (methodLower.contains('credit')) {
      creditAmount = rawCredit > 0 ? rawCredit : (total - rawPaid).clamp(0.0, total);
      paidAmount = (total - creditAmount).clamp(0.0, total);
    } else {
      paidAmount = total;
      creditAmount = 0.0;
    }

    final rawCustomerId = saleData['customer_id'];
    final customerId = rawCustomerId is int
        ? rawCustomerId
        : int.tryParse(rawCustomerId?.toString() ?? '');

    final id = await db.insert('sales', {
      'invoice_number': invoiceNumber,
      'payment_method': paymentMethod,
      'cashier_name': (saleData['cashier_name']?.toString().trim().isNotEmpty ?? false)
          ? saleData['cashier_name'].toString().trim()
          : 'Cashier',
      'customer_name': (saleData['customer_name']?.toString().trim().isNotEmpty ?? false)
          ? saleData['customer_name'].toString().trim()
          : 'Walk-in customer',
      'customer_id': customerId,
      'subtotal': subtotal,
      'tax': tax,
      'discount': discount,
      'total': total,
      'paid_amount': paidAmount,
      'credit_amount': creditAmount,
      'status': status,
      'notes': saleData['notes']?.toString(),
      'items': saleData['items'] is String
          ? saleData['items']
          : jsonEncode(saleData['items'] ?? []),
      'created_at': now,
      'sync_status': 1, // 1 = local saved offline
    });

    if (!isHeld) {
      // 1. Reduce product stocks and record stock movements
      final items = _parseSaleItems(saleData['items']);
      for (final item in items) {
        final rawProductId = item['product_id'] ?? item['id'];
        final productId = rawProductId is int
            ? rawProductId
            : int.tryParse(rawProductId?.toString() ?? '');
        final qty = _toDouble(item['quantity'] ?? item['qty'] ?? 1);
        if (productId != null && productId > 0 && qty > 0) {
          await reduceProductStock(productId, qty);
          await db.insert('stock_movements', {
            'product_id': productId,
            'type': 'sale',
            'quantity': qty,
            'note': 'Sale $invoiceNumber',
            'created_at': now,
          });
        }
      }

      // 2. Update customer credit balance & credit ledger for credit sales
      if (creditAmount > 0 && customerId != null) {
        final custRows = await db.query(
          'customers',
          where: 'id = ?',
          whereArgs: [customerId],
          limit: 1,
        );
        if (custRows.isNotEmpty) {
          final currentBalance = _toDouble(custRows.first['balance']);
          final newBalance = currentBalance + creditAmount;
          await db.update(
            'customers',
            {'balance': newBalance},
            where: 'id = ?',
            whereArgs: [customerId],
          );
          await db.insert('customer_credit_transactions', {
            'customer_id': customerId,
            'transaction_type': 'credit_sale',
            'amount': creditAmount,
            'balance_after': newBalance,
            'note': 'Credit sale $invoiceNumber',
            'created_at': now,
          });
        }
      }
    }

    return id;
  }

  Future<List<Map<String, dynamic>>> getSales() async {
    final db = await database;
    return await db.query('sales', orderBy: 'id DESC');
  }

  Future<void> reduceProductStock(int productId, double qty) async {
    final db = await database;
    await db.rawUpdate(
      'UPDATE products SET stock_quantity = MAX(0, stock_quantity - ?), stock = MAX(0, stock - ?) WHERE id = ?',
      [qty, qty, productId],
    );
  }

  Future<void> addSingleProduct(Map<String, dynamic> product) async {
    final db = await database;
    await db.insert('products', product, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> updateProduct(int id, Map<String, dynamic> product) async {
    final db = await database;
    await db.update('products', product, where: 'id = ?', whereArgs: [id]);
  }

  Future<void> deleteProduct(int id) async {
    final db = await database;
    await db.delete('products', where: 'id = ?', whereArgs: [id]);
  }

  // --- User Auth & Registration Operations ---

  Future<Map<String, dynamic>?> getUserByPhone(String phone) async {
    final db = await database;
    final trimmed = phone.trim();
    final rows = await db.query(
      'users',
      where: 'phone = ? OR username = ?',
      whereArgs: [trimmed, trimmed],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return Map<String, dynamic>.from(rows.first);
  }

  Future<Map<String, dynamic>?> getUserByEmail(String email) async {
    final db = await database;
    final trimmed = email.trim().toLowerCase();
    if (trimmed.isEmpty) return null;
    final rows = await db.query(
      'users',
      where: 'LOWER(email) = ?',
      whereArgs: [trimmed],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return Map<String, dynamic>.from(rows.first);
  }

  Future<int> insertRegisteredUser(Map<String, dynamic> userData) async {
    final db = await database;
    final data = {
      'username': userData['username'] ?? userData['phone'],
      'password': userData['password'] ?? '',
      'name': userData['name'] ?? '',
      'phone': userData['phone'] ?? '',
      'email': userData['email'] ?? '',
      'role_id': 2, // Always register as Cashier
      'branch_id': userData['branch_id'] ?? 1,
      'status': userData['status'] ?? 1,
    };
    return await db.insert('users', data, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<int> upsertUserFromCloud(Map<String, dynamic> cloudUser) async {
    final db = await database;
    final phone = cloudUser['phone']?.toString().trim() ?? '';
    final existing = phone.isNotEmpty ? await getUserByPhone(phone) : null;

    final roleId = cloudUser['role_id'] is int
        ? cloudUser['role_id'] as int
        : int.tryParse(cloudUser['role_id']?.toString() ?? '') ?? 2;
    final branchId = cloudUser['branch_id'] is int
        ? cloudUser['branch_id'] as int
        : int.tryParse(cloudUser['branch_id']?.toString() ?? '') ?? 1;
    final status = cloudUser['status'] is int
        ? cloudUser['status'] as int
        : int.tryParse(cloudUser['status']?.toString() ?? '') ?? 1;

    final data = {
      'username': cloudUser['username']?.toString() ?? phone,
      'password': cloudUser['password']?.toString() ?? '',
      'name': cloudUser['name']?.toString() ?? 'Cashier',
      'phone': phone,
      'email': cloudUser['email']?.toString() ?? '',
      'role_id': roleId,
      'branch_id': branchId,
      'status': status,
    };

    if (existing != null && existing['id'] != null) {
      final id = existing['id'] as int;
      await db.update('users', data, where: 'id = ?', whereArgs: [id]);
      return id;
    }

    return await db.insert('users', data, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  double _toDouble(dynamic value) {
    if (value is num) return value.toDouble();
    return double.tryParse(value?.toString() ?? '') ?? 0.0;
  }
}

