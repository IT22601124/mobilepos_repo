import 'package:flutter/widgets.dart';
import 'package:mpos/database/database_helper.dart';
import 'package:mpos/firebase/firebase_sync_service.dart';
import 'package:mpos/model/user_model.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AuthProvider extends ChangeNotifier {
  static const int cashierRoleId = 2;
  static const Set<String> _reviewPhones = {
    '0770000000',
    '+94770000000',
    '94770000000',
  };
  static const String _reviewPassword = 'NovaPos@2026';

  final DatabaseHelper _db = DatabaseHelper();
  final FirebaseSyncService _firebaseSync = FirebaseSyncService();

  bool _isLoading = false;
  bool get isLoading => _isLoading;

  String? _currentUserName;
  String? get currentUserName => _currentUserName;

  String? _currentUserPhone;
  String? get currentUserPhone => _currentUserPhone;

  String? _currentUserEmail;
  String? get currentUserEmail => _currentUserEmail;

  int? _roleId;
  int? get roleId => _roleId;

  int? _userId;
  int? get userId => _userId;

  bool get isSuperAdmin => _roleId == 1;
  bool get isCashier => _roleId == cashierRoleId;
  String get roleName => isSuperAdmin ? 'Super Admin' : 'Cashier';

  /// Registers a new user strictly as a Cashier (`role_id = 2`).
  /// Uses internet ONLY here to store user details in Firebase Cloud Firestore
  /// for future use, and saves the user to the local SQLite database for
  /// fully offline login and app usage.
  Future<void> createAccount(UserModel user) async {
    _isLoading = true;
    notifyListeners();

    try {
      final name = user.name.trim();
      final phone = user.phone?.trim() ?? '';
      final email = user.email?.trim() ?? '';
      final password = user.password?.trim() ?? '';

      if (name.isEmpty || phone.isEmpty || password.isEmpty) {
        throw 'Please fill in all required fields.';
      }

      // 1. Prevent duplicates in local SQLite database
      final existingLocalPhone = await _db.getUserByPhone(phone);
      if (existingLocalPhone != null) {
        throw 'An account with this mobile number already exists.';
      }

      if (email.isNotEmpty) {
        final existingLocalEmail = await _db.getUserByEmail(email);
        if (existingLocalEmail != null) {
          throw 'An account with this email address already exists.';
        }
      }

      // 2. Require internet connection for registration to store in Firebase Cloud
      final isOnline = await _firebaseSync.hasInternetConnection();
      if (!isOnline) {
        throw 'Internet connection is required to register. Please connect to the internet and try again.';
      }

      // 3. Prevent duplicates in Cloud Firestore
      try {
        final existsInCloud = await _firebaseSync.userExistsInCloud(
          phone: phone,
          email: email,
        );
        if (existsInCloud) {
          throw 'An account with this mobile number or email already exists.';
        }
      } catch (e) {
        if (e is String) rethrow;
        final errStr = e.toString();
        if (errStr.contains('permission-denied')) {
          throw 'Firebase Firestore permission denied. Please update Firestore rules for the "users" collection.';
        }
        throw 'Unable to verify registration with Firebase Cloud. Please check your internet connection and try again.';
      }

      // 4. Store in Firebase Cloud Firestore first (for future use)
      final userData = <String, dynamic>{
        'username': phone,
        'password': password,
        'name': name,
        'phone': phone,
        'email': email,
        'role_id': cashierRoleId,
        'role': 'Cashier',
        'branch_id': user.branchId,
        'status': 1,
      };

      await _firebaseSync.registerUserInCloud(userData);

      // 5. Store in local SQLite database (always Cashier role) for offline use
      final localId = await _db.insertRegisteredUser(userData);
      debugPrint(
        'Cashier account registered in Firebase Cloud & local SQLite (id=$localId)',
      );
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Authenticates strictly offline against the local SQLite database.
  /// Only Cashier (`role_id == 2`) accounts are allowed to log in.
  Future<bool> login(String mobile, String password) async {
    _isLoading = true;
    notifyListeners();

    try {
      final trimmedPhone = mobile.trim();
      final trimmedPassword = password.trim();

      // Strictly offline: query local SQLite database only
      var user = await _db.getUserByPhone(trimmedPhone);

      // Built-in Google Play / App Store reviewer cashier account for fresh installs
      if (user == null &&
          _reviewPhones.contains(trimmedPhone) &&
          trimmedPassword == _reviewPassword) {
        user = await _db.getUserByPhone('0770000000');
        if (user == null) {
          await _db.insertRegisteredUser({
            'username': '0770000000',
            'password': _reviewPassword,
            'name': 'Review Cashier',
            'phone': '0770000000',
            'email': 'therath2426@gmail.com',
            'role_id': cashierRoleId,
            'branch_id': 1,
            'status': 1,
          });
          user = await _db.getUserByPhone('0770000000');
        }
      }

      if (user == null) {
        throw 'Invalid mobile number or password.';
      }

      final storedPassword = user['password']?.toString() ?? '';
      if (storedPassword != trimmedPassword) {
        throw 'Invalid mobile number or password.';
      }

      final status = user['status'] is int
          ? user['status'] as int
          : int.tryParse(user['status']?.toString() ?? '') ?? 1;
      if (status != 1) {
        throw 'This account is inactive. Please contact your administrator.';
      }

      final userRoleId = user['role_id'] is int
          ? user['role_id'] as int
          : int.tryParse(user['role_id']?.toString() ?? '') ?? 0;

      // Enforce cashier-only login
      if (userRoleId != cashierRoleId) {
        throw 'Only cashier accounts are allowed to log in.';
      }

      final prefs = await SharedPreferences.getInstance();
      _currentUserName = user['name']?.toString() ?? 'Cashier';
      _currentUserPhone = user['phone']?.toString() ?? trimmedPhone;
      _currentUserEmail = user['email']?.toString() ?? '';
      _roleId = cashierRoleId;
      _userId = user['id'] is int
          ? user['id'] as int
          : int.tryParse(user['id']?.toString() ?? '') ?? 0;

      await prefs.setString('access_token', 'cashier-session-token');
      await prefs.setString('current_user_name', _currentUserName!);
      await prefs.setString('current_user_phone', _currentUserPhone!);
      await prefs.setString('current_user_email', _currentUserEmail!);
      await prefs.setInt('user_role_id', _roleId!);
      await prefs.setInt('user_id', _userId!);

      return true;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> restoreSession() async {
    final prefs = await SharedPreferences.getInstance();
    _currentUserName = prefs.getString('current_user_name') ?? 'Cashier';
    _currentUserPhone = prefs.getString('current_user_phone');
    _currentUserEmail = prefs.getString('current_user_email');
    _roleId = prefs.getInt('user_role_id') ?? cashierRoleId;
    _userId = prefs.getInt('user_id') ?? 0;
    notifyListeners();
  }

  Future<bool> verifyStoredToken() async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('access_token');
    final storedRoleId = prefs.getInt('user_role_id');

    if (token != null && token.isNotEmpty && storedRoleId == cashierRoleId) {
      await restoreSession();
      return true;
    }

    if (token != null && token.isNotEmpty && storedRoleId != cashierRoleId) {
      await logout();
    }

    return false;
  }

  Future<void> logout() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('access_token');
    await prefs.remove('current_user_name');
    await prefs.remove('current_user_phone');
    await prefs.remove('current_user_email');
    await prefs.remove('user_role_id');
    await prefs.remove('user_id');
    _currentUserName = null;
    _currentUserPhone = null;
    _currentUserEmail = null;
    _roleId = null;
    _userId = null;
    notifyListeners();
  }
}
