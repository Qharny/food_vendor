import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../models/vendor_order.dart';
import '../theme.dart';

/// The drawings in assets/illustrations, for empty screens and missing photos.
class Illustrations {
  Illustrations._();

  static const bell = 'assets/illustrations/bell.svg';
  static const pot = 'assets/illustrations/pot.svg';
  static const bag = 'assets/illustrations/bag.svg';
  static const plate = 'assets/illustrations/plate.svg';
  static const till = 'assets/illustrations/till.svg';
  static const reviews = 'assets/illustrations/reviews.svg';
}

/// One icon per order stage, used with the stage colour so the stage can be
/// recognised without reading the word.
IconData stageIcon(OrderStage stage) => switch (stage) {
      OrderStage.incoming => Icons.notifications_active,
      OrderStage.preparing => Icons.soup_kitchen,
      OrderStage.ready => Icons.takeout_dining,
      OrderStage.done => Icons.check_circle,
      OrderStage.cancelled || OrderStage.missed => Icons.cancel,
    };

/// A dish photo. Photos are kept on the phone after the first download, so
/// the menu and board don't use data every time they open. Without a photo
/// (or offline before it was ever loaded) it shows a drawn plate.
class FoodPhoto extends StatelessWidget {
  const FoodPhoto({super.key, required this.url, this.size = 56, this.radius = AppRadius.tag, this.dimmed = false});

  final String? url;
  final double size;
  final double radius;

  /// Greys the photo, for sold-out items.
  final bool dimmed;

  @override
  Widget build(BuildContext context) {
    final placeholder = Container(
      color: AppColors.raised,
      padding: EdgeInsets.all(size * 0.16),
      child: SvgPicture.asset(Illustrations.plate, excludeFromSemantics: true),
    );
    Widget image = url == null || url!.isEmpty
        ? placeholder
        : CachedNetworkImage(
            imageUrl: url!,
            fit: BoxFit.cover,
            // Decode at the size shown, not the full upload.
            memCacheWidth: (size * MediaQuery.devicePixelRatioOf(context)).round(),
            fadeInDuration: const Duration(milliseconds: 150),
            placeholder: (_, _) => Container(color: AppColors.raised),
            errorWidget: (_, _, _) => placeholder,
          );
    if (dimmed) {
      image = ColorFiltered(
        colorFilter: const ColorFilter.matrix([
          0.2126, 0.7152, 0.0722, 0, 0, //
          0.2126, 0.7152, 0.0722, 0, 0,
          0.2126, 0.7152, 0.0722, 0, 0,
          0, 0, 0, 0.55, 0,
        ]),
        child: image,
      );
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: SizedBox.square(dimension: size, child: image),
    );
  }
}

/// Cash or already paid, as an icon and one word, coloured so the two
/// can't be mistaken: cash is what the rider must collect.
class PaymentTag extends StatelessWidget {
  const PaymentTag({super.key, required this.order});

  final VendorOrder order;

  @override
  Widget build(BuildContext context) {
    final cash = order.cashOnDelivery;
    final colour = cash ? AppColors.caution : AppColors.ready;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(cash ? Icons.payments_outlined : Icons.verified_outlined, size: 20, color: colour),
        const SizedBox(width: 4),
        Text(
          cash ? 'Cash' : 'Paid',
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: colour, fontWeight: FontWeight.w700),
        ),
      ],
    );
  }
}

/// An empty screen: a drawing that says what belongs here, a short line,
/// and what to do about it.
class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.illustration, required this.title, this.body, this.action});

  final String illustration;
  final String title;
  final String? body;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 32, 24, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SvgPicture.asset(illustration, height: 112, excludeFromSemantics: true),
          const SizedBox(height: 20),
          Text(title, style: text.titleMedium),
          if (body != null) ...[
            const SizedBox(height: 6),
            Text(body!, style: text.bodyLarge?.copyWith(color: AppColors.inkSoft, height: 1.4)),
          ],
          if (action != null) ...[const SizedBox(height: 12), action!],
        ],
      ),
    );
  }
}

/// A row of five stars for a 0-5 rating, read out as "4 out of 5 stars".
class Stars extends StatelessWidget {
  const Stars({super.key, required this.rating, this.size = 20});

  final double rating;
  final double size;

  @override
  Widget build(BuildContext context) {
    final whole = rating.round().clamp(0, 5);
    return Semantics(
      label: '$whole out of 5 stars',
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 1; i <= 5; i++)
            Icon(i <= whole ? Icons.star_rounded : Icons.star_outline_rounded, size: size, color: AppColors.star),
        ],
      ),
    );
  }
}
