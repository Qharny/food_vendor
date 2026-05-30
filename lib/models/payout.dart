class Payout {
  final String id;
  final double amount;
  final DateTime date;
  final String status; // 'processing', 'completed', 'failed'
  final String bankAccount;

  Payout({
    required this.id,
    required this.amount,
    required this.date,
    required this.status,
    required this.bankAccount,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'amount': amount,
      'date': date.toIso8601String(),
      'status': status,
      'bankAccount': bankAccount,
    };
  }

  factory Payout.fromMap(Map<String, dynamic> map) {
    return Payout(
      id: map['id'],
      amount: map['amount']?.toDouble() ?? 0.0,
      date: DateTime.parse(map['date']),
      status: map['status'],
      bankAccount: map['bankAccount'],
    );
  }
}
