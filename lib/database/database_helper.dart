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
      version: 2,
      onCreate: _onCreate,
      onUpgrade: (db, oldVersion, newVersion) async {
        // Upgrade logic if needed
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
    final now = DateTime.now().toIso8601String();

    // Default Store Profile
    await db.insert('store_profile', {
      'id': 1,
      'data': jsonEncode({
        'store_name': 'Nova POS Store',
        'legal_name': 'Nova POS Solutions',
        'address_line1': 'Main Street',
        'address_line2': 'Suite 100',
        'city': 'Colombo',
        'phone': '0777123456',
        'email': 'info@novapos.com',
        'tax_number': 'TAX-12345',
        'currency_code': 'LKR',
        'receipt_footer': 'Thank you for shopping with us!',
        'status': true,
      })
    });

    // Default Categories
    await db.insert('categories', {'name': 'General', 'description': 'General items', 'status': 1});
    await db.insert('categories', {'name': 'Beverages', 'description': 'Drinks and juices', 'status': 1});
    await db.insert('categories', {'name': 'Groceries', 'description': 'Daily essentials', 'status': 1});

    // Default Brands
    await db.insert('brands', {'name': 'Generic', 'description': 'Generic Brand', 'status': 1});

    // Default Units
    await db.insert('units', {'name': 'Piece', 'short_name': 'Pcs', 'status': 1});
    await db.insert('units', {'name': 'Kilogram', 'short_name': 'Kg', 'status': 1});

    // Default Taxes
    await db.insert('taxes', {'name': 'No Tax', 'rate': 0.0, 'status': 1});
    await db.insert('taxes', {'name': 'VAT 15%', 'rate': 15.0, 'status': 1});

    // Default Discounts
    await db.insert('discounts', {'name': 'No Discount', 'type': 'percentage', 'value': 0.0, 'status': 1});
    await db.insert('discounts', {'name': 'Promo 10%', 'type': 'percentage', 'value': 10.0, 'status': 1});

    // Default Roles
    await db.insert('roles', {'id': 1, 'name': 'Super Admin', 'description': 'Full System Access'});
    await db.insert('roles', {'id': 2, 'name': 'Cashier', 'description': 'POS Terminal User'});

    // Default Branch
    await db.insert('branches', {'id': 1, 'name': 'Main Branch', 'code': 'MAIN', 'address': 'Colombo', 'phone': '0777123456', 'status': 1});

    // Default Users
    await db.insert('users', {
      'id': 1,
      'username': 'admin',
      'password': '123456',
      'name': 'Super Admin',
      'phone': '0777123456',
      'email': 'admin@novapos.com',
      'role_id': 1,
      'branch_id': 1,
      'status': 1
    });

    // Default Customers
    await db.insert('customers', {
      'id': 1,
      'name': 'Walk-in Customer',
      'phone': '0000000000',
      'email': 'walkin@novapos.com',
      'address': 'N/A',
      'credit_limit': 0.0,
      'balance': 0.0,
      'status': 1
    });

    // Default Sample Products
    await db.insert('products', {
      'id': 1,
      'name': 'Sample Product 1',
      'product_code': 'PROD001',
      'barcode': '100001',
      'description': 'Sample item for offline testing',
      'category_id': 1,
      'brand_id': 1,
      'unit_id': 1,
      'cost_price': 80.0,
      'selling_price': 100.0,
      'price': 100.0,
      'wholesale_price': 90.0,
      'stock_quantity': 100.0,
      'stock': 100.0,
      'minimum_stock': 5.0,
      'tax_rate': 0.0,
      'discount_rate': 0.0,
      'category': 'General',
      'unit_name': 'Pcs',
      'is_weighted': 0,
      'status': 1,
      'created_at': now,
      'updated_at': now
    });

    await db.insert('products', {
      'id': 2,
      'name': 'Sample Product 2',
      'product_code': 'PROD002',
      'barcode': '100002',
      'description': 'Sample beverage item',
      'category_id': 2,
      'brand_id': 1,
      'unit_id': 1,
      'cost_price': 150.0,
      'selling_price': 200.0,
      'price': 200.0,
      'wholesale_price': 180.0,
      'stock_quantity': 50.0,
      'stock': 50.0,
      'minimum_stock': 10.0,
      'tax_rate': 0.0,
      'discount_rate': 0.0,
      'category': 'Beverages',
      'unit_name': 'Pcs',
      'is_weighted': 0,
      'status': 1,
      'created_at': now,
      'updated_at': now
    });

    // Default Settings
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
        'methods': ['Cash', 'Card', 'Credit', 'Online']
      })
    });

    await db.insert('pos_settings', {
      'key': 'posSettingsReceipt',
      'value': jsonEncode({
        'show_logo': true,
        'show_footer': true,
        'header_title': 'NOVA POS',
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
      if (search != null && search.trim().isNotEmpty) {
        final queryStr = '%${search.trim()}%';
        if (table == 'products') {
          return await db.query(
            table,
            where: 'name LIKE ? OR product_code LIKE ? OR barcode LIKE ?',
            whereArgs: [queryStr, queryStr, queryStr],
            orderBy: 'id DESC',
          );
        } else if (table == 'categories' || table == 'brands' || table == 'units' || table == 'taxes' || table == 'discounts' || table == 'roles') {
          return await db.query(
            table,
            where: 'name LIKE ?',
            whereArgs: [queryStr],
            orderBy: 'id DESC',
          );
        } else if (table == 'customers' || table == 'suppliers' || table == 'users' || table == 'branches') {
          return await db.query(
            table,
            where: 'name LIKE ? OR phone LIKE ?',
            whereArgs: [queryStr, queryStr],
            orderBy: 'id DESC',
          );
        }
      }

      return await db.query(table, orderBy: 'id DESC');
    } catch (e) {
      debugPrint('Error querying table $table for endpoint $endpoint: $e');
      return [];
    }
  }

  Future<int> insertEndpoint(String endpoint, Map<String, dynamic> rawData) async {
    final table = endpointToTable(endpoint);
    final db = await database;

    final data = Map<String, dynamic>.from(rawData);
    data.remove('id'); // Auto-increment

    // Set prices/stock fallbacks for product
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
      data['created_at'] = DateTime.now().toIso8601String();
      data['updated_at'] = DateTime.now().toIso8601String();
    }

    return await db.insert(table, data, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<int> updateEndpoint(String endpoint, int id, Map<String, dynamic> rawData) async {
    final table = endpointToTable(endpoint);
    final db = await database;

    final data = Map<String, dynamic>.from(rawData);
    data.remove('id');

    if (table == 'products') {
      if (data['selling_price'] != null) data['price'] = _toDouble(data['selling_price']);
      if (data['stock_quantity'] != null) data['stock'] = _toDouble(data['stock_quantity']);
      data['updated_at'] = DateTime.now().toIso8601String();
    }

    return await db.update(table, data, where: 'id = ?', whereArgs: [id]);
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

  // --- Reports Calculation ---

  Future<Map<String, dynamic>> generateReport(
    String endpoint, {
    String dateFilter = 'All',
    DateTimeRange? customRange,
  }) async {
    final db = await database;
    final allSales = await db.query('sales', orderBy: 'id DESC');

    List<Map<String, dynamic>> filteredSales = [];

    final now = DateTime.now();
    for (var sale in allSales) {
      final dateStr = sale['created_at']?.toString();
      if (dateStr == null) {
        filteredSales.add(sale);
        continue;
      }
      final date = DateTime.tryParse(dateStr);
      if (date == null) {
        filteredSales.add(sale);
        continue;
      }

      if (dateFilter == 'Today') {
        if (date.year == now.year && date.month == now.month && date.day == now.day) {
          filteredSales.add(sale);
        }
      } else if (dateFilter == 'This Week') {
        final startOfWeek = now.subtract(Duration(days: now.weekday - 1));
        if (date.isAfter(startOfWeek.subtract(const Duration(seconds: 1)))) {
          filteredSales.add(sale);
        }
      } else if (dateFilter == 'This Month') {
        if (date.year == now.year && date.month == now.month) {
          filteredSales.add(sale);
        }
      } else if (dateFilter == 'Custom' && customRange != null) {
        if (date.isAfter(customRange.start.subtract(const Duration(seconds: 1))) &&
            date.isBefore(customRange.end.add(const Duration(days: 1)))) {
          filteredSales.add(sale);
        }
      } else {
        filteredSales.add(sale);
      }
    }

    double grossSales = 0.0;
    double netSales = 0.0;
    double totalTax = 0.0;
    double totalDiscount = 0.0;
    double cashSales = 0.0;
    double cardSales = 0.0;
    double creditSales = 0.0;

    for (var sale in filteredSales) {
      final total = _toDouble(sale['total']);
      final subtotal = _toDouble(sale['subtotal']);
      final tax = _toDouble(sale['tax']);
      final discount = _toDouble(sale['discount']);
      final method = (sale['payment_method'] ?? 'Cash').toString().toLowerCase();

      grossSales += subtotal > 0 ? subtotal : total;
      netSales += total;
      totalTax += tax;
      totalDiscount += discount;

      if (method.contains('cash')) {
        cashSales += total;
      } else if (method.contains('card')) {
        cardSales += total;
      } else if (method.contains('credit')) {
        creditSales += total;
      }
    }

    final totalOrders = filteredSales.length;

    // Report specific payload building
    final cleanEndpoint = endpoint.replaceAll('/api/', '');

    if (cleanEndpoint.contains('summary')) {
      return {
        'total_sales': netSales,
        'gross_sales': grossSales,
        'net_sales': netSales,
        'total_orders': totalOrders,
        'total_tax': totalTax,
        'total_discount': totalDiscount,
        'cash_sales': cashSales,
        'card_sales': cardSales,
        'credit_sales': creditSales,
      };
    }

    if (cleanEndpoint.contains('cashiers')) {
      Map<String, Map<String, dynamic>> cashierMap = {};
      for (var sale in filteredSales) {
        final cashier = sale['cashier_name']?.toString() ?? 'Cashier';
        final total = _toDouble(sale['total']);
        final method = sale['payment_method']?.toString().toLowerCase() ?? 'cash';

        if (!cashierMap.containsKey(cashier)) {
          cashierMap[cashier] = {
            'cashier_name': cashier,
            'role': 'Cashier',
            'total_sales': 0.0,
            'collected': 0.0,
            'credit': 0.0,
            'sales_count': 0,
          };
        }

        cashierMap[cashier]!['total_sales'] += total;
        cashierMap[cashier]!['sales_count'] += 1;
        if (method.contains('credit')) {
          cashierMap[cashier]!['credit'] += total;
        } else {
          cashierMap[cashier]!['collected'] += total;
        }
      }

      return {
        'cashier_summaries': cashierMap.values.toList(),
        'rows': cashierMap.values.toList(),
      };
    }

    if (cleanEndpoint.contains('products') || cleanEndpoint.contains('items')) {
      Map<String, Map<String, dynamic>> itemMap = {};
      for (var sale in filteredSales) {
        final rawItems = sale['items'];
        List items = [];
        if (rawItems is String) {
          try {
            items = jsonDecode(rawItems);
          } catch (_) {}
        } else if (rawItems is List) {
          items = rawItems;
        }

        for (var item in items) {
          if (item is Map) {
            final name = item['name'] ?? item['product_name'] ?? 'Item';
            final qty = _toDouble(item['quantity'] ?? item['qty'] ?? 1);
            final price = _toDouble(item['price'] ?? item['unit_price'] ?? item['selling_price']);
            final total = qty * price;

            if (!itemMap.containsKey(name.toString())) {
              itemMap[name.toString()] = {
                'product_name': name.toString(),
                'quantity_sold': 0.0,
                'total_revenue': 0.0,
              };
            }
            itemMap[name.toString()]!['quantity_sold'] += qty;
            itemMap[name.toString()]!['total_revenue'] += total;
          }
        }
      }

      return {
        'items': itemMap.values.toList(),
        'rows': itemMap.values.toList(),
      };
    }

    if (cleanEndpoint.contains('inventory')) {
      final products = await db.query('products');
      List<Map<String, dynamic>> invList = [];
      for (var p in products) {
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
      final customers = await db.query('customers', where: 'balance > 0');
      final txns = await db.query('customer_credit_transactions');
      return {
        'customers_with_credit': customers,
        'transactions': txns,
        'rows': customers,
      };
    }

    // Default sales report list
    return {
      'sales': filteredSales,
      'rows': filteredSales,
      'total_sales': netSales,
      'total_orders': totalOrders,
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
    final id = await db.insert('sales', {
      'invoice_number': saleData['invoice_number'] ?? 'INV-${DateTime.now().millisecondsSinceEpoch}',
      'payment_method': saleData['payment_method'] ?? 'Cash',
      'cashier_name': saleData['cashier_name'] ?? 'Cashier',
      'customer_name': saleData['customer_name'] ?? 'Walk-in',
      'customer_id': saleData['customer_id'],
      'subtotal': (saleData['subtotal'] as num?)?.toDouble() ?? 0.0,
      'tax': (saleData['tax'] as num?)?.toDouble() ?? 0.0,
      'discount': (saleData['discount'] as num?)?.toDouble() ?? 0.0,
      'total': (saleData['total'] as num?)?.toDouble() ?? 0.0,
      'items': jsonEncode(saleData['items'] ?? []),
      'created_at': saleData['created_at'] ?? DateTime.now().toIso8601String(),
      'sync_status': 1, // 1 = local saved offline
    });

    // Reduce product stocks
    final items = saleData['items'];
    if (items is List) {
      for (var item in items) {
        final productId = item['id'] ?? item['product_id'];
        final qty = (item['quantity'] ?? item['qty'] as num?)?.toDouble() ?? 1.0;
        if (productId != null) {
          await reduceProductStock(productId is int ? productId : int.tryParse(productId.toString()) ?? 0, qty);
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

  double _toDouble(dynamic value) {
    if (value is num) return value.toDouble();
    return double.tryParse(value?.toString() ?? '') ?? 0.0;
  }
}

