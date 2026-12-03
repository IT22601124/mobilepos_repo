class UserModel {
  int? id;
  final String name;
  final String? phone;
  final String? email;
  final String? password;
  final int roleId;
  final String roleName;
  final int branchId;
  final int status;
  final String? createdAt;

  UserModel({
    this.id,
    required this.name,
    this.phone,
    this.email,
    this.password,
    this.roleId = 2, // 2 = Cashier
    this.roleName = 'Cashier',
    this.branchId = 1,
    this.status = 1,
    this.createdAt,
  });

  factory UserModel.fromJson(Map<String, dynamic> json) {
    final parsedRoleId = json['role_id'] is int
        ? json['role_id'] as int
        : int.tryParse(json['role_id']?.toString() ?? '') ?? 2;
    return UserModel(
      id: json['id'] is int
          ? json['id'] as int
          : int.tryParse(json['id']?.toString() ?? ''),
      name: json['name']?.toString() ?? '',
      phone: json['phone']?.toString(),
      email: json['email']?.toString(),
      password: json['password']?.toString(),
      roleId: parsedRoleId,
      roleName: json['role']?.toString() ??
          (parsedRoleId == 1 ? 'Super Admin' : 'Cashier'),
      branchId: json['branch_id'] is int
          ? json['branch_id'] as int
          : int.tryParse(json['branch_id']?.toString() ?? '') ?? 1,
      status: json['status'] is int
          ? json['status'] as int
          : int.tryParse(json['status']?.toString() ?? '') ?? 1,
      createdAt: json['created_at']?.toString(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'phone': phone,
      'email': email,
      'password': password,
      'role_id': roleId,
      'role': roleName,
      'branch_id': branchId,
      'status': status,
      'created_at': createdAt,
    };
  }

  Map<String, dynamic> toLocalDbMap() {
    return {
      'username': phone?.trim() ?? email?.trim() ?? name.trim(),
      'password': password ?? '',
      'name': name.trim(),
      'phone': phone?.trim() ?? '',
      'email': email?.trim() ?? '',
      'role_id': roleId,
      'branch_id': branchId,
      'status': status,
    };
  }
}