import 'package:flutter/widgets.dart';
import 'package:mpos/model/user_model.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AuthProvider extends ChangeNotifier {
  bool _isLoading = false;
  bool get isLoading => _isLoading;
  String? _currentUserName;
  String? get currentUserName => _currentUserName;
  int? _roleId;
  int? get roleId => _roleId;
  int? _userId;
  int? get userId => _userId;

  bool get isSuperAdmin => _roleId == 1;

  Future<void> createAccount(UserModel user) async {
    try {
      _isLoading = true;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('user_${user.phone}_pass', user.password ?? '');
      await prefs.setString('user_${user.phone}_name', user.name);
      await prefs.setInt('user_${user.phone}_role', 2);
      debugPrint('Local account created successfully for ${user.name}');
    } catch (e) {
      debugPrint('Error creating local account: $e');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<bool> login(String mobile, String password) async {
    try {
      _isLoading = true;
      notifyListeners();

      final prefs = await SharedPreferences.getInstance();

      // Check default admin credential or registered user credentials
      final isDemoAdmin = (mobile == '0777123456' && password == '123456') ||
                          (mobile == 'admin' && password == 'admin');
      
      final storedPass = prefs.getString('user_${mobile}_pass');
      final isMatch = storedPass != null && storedPass == password;

      if (isDemoAdmin || isMatch) {
        _currentUserName = isDemoAdmin
            ? 'Super Admin'
            : (prefs.getString('user_${mobile}_name') ?? 'Cashier');
        _roleId = isDemoAdmin ? 1 : (prefs.getInt('user_${mobile}_role') ?? 2);
        _userId = 1;

        await prefs.setString('access_token', 'offline-session-token');
        await prefs.setString('current_user_name', _currentUserName!);
        await prefs.setInt('user_role_id', _roleId!);
        await prefs.setInt('user_id', _userId!);

        return true;
      }

      throw 'Invalid phone number or password. Demo: 0777123456 / 123456';
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> restoreSession() async {
    final prefs = await SharedPreferences.getInstance();
    _currentUserName = prefs.getString('current_user_name') ?? 'Super Admin';
    _roleId = prefs.getInt('user_role_id') ?? 1;
    _userId = prefs.getInt('user_id') ?? 1;
    notifyListeners();
  }

  Future<bool> verifyStoredToken() async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('access_token');

    if (token != null && token.isNotEmpty) {
      await restoreSession();
      return true;
    }

    return false;
  }

  Future<void> logout() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('access_token');
    await prefs.remove('current_user_name');
    _currentUserName = null;
    notifyListeners();
  }
}
