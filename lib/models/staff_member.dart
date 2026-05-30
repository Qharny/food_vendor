class StaffMember {
  final String id;
  final String name;
  final String role;
  final String email;
  final String phone;
  final String status; // 'active', 'inactive'
  final DateTime addedDate;

  StaffMember({
    required this.id,
    required this.name,
    required this.role,
    required this.email,
    required this.phone,
    required this.status,
    required this.addedDate,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'role': role,
      'email': email,
      'phone': phone,
      'status': status,
      'addedDate': addedDate.toIso8601String(),
    };
  }

  factory StaffMember.fromMap(Map<String, dynamic> map) {
    return StaffMember(
      id: map['id'],
      name: map['name'],
      role: map['role'],
      email: map['email'],
      phone: map['phone'],
      status: map['status'],
      addedDate: DateTime.parse(map['addedDate']),
    );
  }
}
