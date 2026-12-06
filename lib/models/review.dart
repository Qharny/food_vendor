/// A customer's review of the store or one of its dishes.
class Review {
  final String id;

  /// Null when it's about the store as a whole.
  final String? foodItemId;
  final double rating;
  final String? comment;
  final List<String> images;
  final String reviewerName;
  final DateTime createdAt;

  const Review({
    required this.id,
    required this.rating,
    required this.reviewerName,
    required this.createdAt,
    this.foodItemId,
    this.comment,
    this.images = const [],
  });

  factory Review.fromRow(Map<String, dynamic> row) {
    final comment = (row['comment'] as String?)?.trim();
    final images = row['images'];
    return Review(
      id: row['id'] as String,
      foodItemId: row['target_type'] == 'food_item' ? row['target_id'] as String? : null,
      rating: ((row['rating'] as num?)?.toDouble() ?? 0).clamp(0, 5).toDouble(),
      comment: comment == null || comment.isEmpty ? null : comment,
      images: images is List
          ? [
              for (final i in images)
                if (i is String && i.isNotEmpty) i,
            ]
          : const [],
      reviewerName: (row['reviewer_name'] as String?)?.trim().isNotEmpty == true
          ? (row['reviewer_name'] as String).trim()
          : 'A customer',
      createdAt: row['created_at'] == null ? DateTime.now() : DateTime.parse(row['created_at'] as String).toLocal(),
    );
  }

  Map<String, dynamic> toRow(String storeId) => {
    'id': id,
    'target_type': foodItemId == null ? 'store' : 'food_item',
    'target_id': foodItemId ?? storeId,
    'rating': rating,
    'comment': comment,
    'images': images,
    'reviewer_name': reviewerName,
    'created_at': createdAt.toUtc().toIso8601String(),
  };

  /// Whole stars for display, rounding half up (4.5 shows five).
  int get stars => rating.round().clamp(0, 5);
}
