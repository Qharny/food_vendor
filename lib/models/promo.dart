class Promo {
  final String id;
  final String code;
  final String description;
  final double discountPercentage;
  final DateTime validFrom;
  final DateTime validUntil;
  final bool isActive;

  Promo({
    required this.id,
    required this.code,
    required this.description,
    required this.discountPercentage,
    required this.validFrom,
    required this.validUntil,
    this.isActive = true,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'code': code,
      'description': description,
      'discountPercentage': discountPercentage,
      'validFrom': validFrom.toIso8601String(),
      'validUntil': validUntil.toIso8601String(),
      'isActive': isActive,
    };
  }

  factory Promo.fromMap(Map<String, dynamic> map) {
    return Promo(
      id: map['id'],
      code: map['code'],
      description: map['description'],
      discountPercentage: map['discountPercentage']?.toDouble() ?? 0.0,
      validFrom: DateTime.parse(map['validFrom']),
      validUntil: DateTime.parse(map['validUntil']),
      isActive: map['isActive'] ?? true,
    );
  }
}
