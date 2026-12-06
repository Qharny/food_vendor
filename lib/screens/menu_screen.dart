import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../models/menu_item.dart';
import '../state/connection.dart';
import '../state/menu_state.dart';
import '../theme.dart';
import '../utils/error_message.dart';
import '../utils/format.dart';
import '../widgets/visuals.dart';
import 'item_editor_screen.dart';

/// Opens the item editor with this screen's menu state.
Future<void> openItemEditor(BuildContext context, MenuItem? item) {
  final menu = context.read<MenuState>();
  return Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => ChangeNotifierProvider.value(
        value: menu,
        child: ItemEditorScreen(item: item),
      ),
    ),
  );
}

/// The store's menu: switch items off when they run out, change a price,
/// or tap an item to edit it. New items come from the Add button.
class MenuScreen extends StatefulWidget {
  const MenuScreen({super.key});

  @override
  State<MenuScreen> createState() => _MenuScreenState();
}

class _MenuScreenState extends State<MenuScreen> {
  bool _soldOutOnly = false;

  @override
  Widget build(BuildContext context) {
    final menu = context.watch<MenuState>();
    final text = Theme.of(context).textTheme;
    final groups = [
      for (final g in menu.byCategory)
        MapEntry(g.key, _soldOutOnly ? g.value.where((i) => !i.available).toList() : g.value),
    ].where((g) => g.value.isNotEmpty).toList();

    Widget body;
    if (menu.loading) {
      body = const Center(child: CircularProgressIndicator());
    } else if (menu.loadError != null && menu.items.isEmpty) {
      // Scrollable so the retry stays reachable on a short landscape screen.
      body = ListView(
        children: [
          EmptyState(
            illustration: Illustrations.plate,
            title: "Couldn't load your menu",
            body: menu.loadError,
            action: OutlinedButton.icon(
              onPressed: menu.load,
              icon: const Icon(Icons.refresh),
              label: const Text('Try again'),
            ),
          ),
        ],
      );
    } else if (menu.items.isEmpty) {
      body = ListView(
        children: const [
          EmptyState(
            illustration: Illustrations.plate,
            title: 'Your menu is empty',
            body: 'Tap "Add item" to put up your first dish. A photo helps customers choose it.',
          ),
        ],
      );
    } else if (groups.isEmpty) {
      body = ListView(
        children: const [EmptyState(illustration: Illustrations.bag, title: 'Everything is in stock')],
      );
    } else {
      body = RefreshIndicator(
        onRefresh: menu.load,
        child: ListView(
          padding: const EdgeInsets.only(bottom: 96),
          children: [
            for (final g in groups) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 6),
                child: Text(g.key, style: text.titleMedium?.copyWith(color: AppColors.inkSoft)),
              ),
              for (final item in g.value) _ItemRow(key: ValueKey(item.id), item: item),
            ],
          ],
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Menu'),
        actions: [
          if (menu.items.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: FilterChip(
                label: Text(menu.soldOutCount == 0 ? 'Sold out' : 'Sold out  ${menu.soldOutCount}'),
                selected: _soldOutOnly,
                onSelected: (v) => setState(() => _soldOutOnly = v),
              ),
            ),
        ],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // A saved menu is on screen but the latest couldn't be fetched.
          if (!menu.loading && menu.loadError != null && menu.items.isNotEmpty)
            Container(
              color: AppColors.preparingTint,
              padding: const EdgeInsets.fromLTRB(16, 10, 4, 10),
              child: Row(
                children: [
                  Expanded(
                    child: Text("Showing your saved menu. Couldn't refresh: ${menu.loadError}", style: text.bodyMedium),
                  ),
                  TextButton(onPressed: menu.load, child: const Text('Retry')),
                ],
              ),
            ),
          Expanded(child: body),
        ],
      ),
      floatingActionButton: menu.loading
          ? null
          : FloatingActionButton.extended(
              key: const Key('add-item'),
              onPressed: () => openItemEditor(context, null),
              backgroundColor: AppColors.brandInk,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.add),
              label: const Text('Add item'),
            ),
    );
  }
}

class _ItemRow extends StatelessWidget {
  const _ItemRow({super.key, required this.item});

  final MenuItem item;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final menu = context.watch<MenuState>();
    final online = context.watch<Connection>().online;
    final enabled = online && !menu.isBusy(item.id);

    return Container(
      color: AppColors.surface,
      margin: const EdgeInsets.only(bottom: 1),
      padding: const EdgeInsets.fromLTRB(16, 8, 12, 8),
      constraints: const BoxConstraints(minHeight: 80),
      child: Row(
        children: [
          Expanded(
            child: InkWell(
              onTap: () => openItemEditor(context, item),
              child: Row(
                children: [
                  FoodPhoto(url: item.imageUrl, size: 64, dimmed: !item.available),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.name,
                          style: text.bodyLarge?.copyWith(
                            fontWeight: FontWeight.w600,
                            color: item.available ? AppColors.ink : AppColors.inkSoft,
                          ),
                        ),
                        if (!item.available)
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Row(
                              children: [
                                const Icon(Icons.block, size: 16, color: AppColors.closed),
                                const SizedBox(width: 4),
                                Flexible(child: Text('Sold out. Customers can\'t order it.', style: text.bodySmall)),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          Tooltip(
            message: 'Change price',
            child: TextButton(
              onPressed: enabled ? () => _editPrice(context) : null,
              style: TextButton.styleFrom(foregroundColor: AppColors.ink, minimumSize: const Size(72, 48)),
              child: Text(
                cedis(item.price),
                style: const TextStyle(
                  decoration: TextDecoration.underline,
                  decorationStyle: TextDecorationStyle.dotted,
                ),
              ),
            ),
          ),
          const SizedBox(width: 4),
          Semantics(
            label: item.available ? '${item.name} in stock' : '${item.name} sold out',
            child: Switch(
              value: item.available,
              activeTrackColor: AppColors.ready,
              onChanged: enabled ? (v) => _setAvailable(context, v) : null,
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _setAvailable(BuildContext context, bool available) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await context.read<MenuState>().setAvailable(item.id, available);
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(friendlyError(e))));
    }
  }

  Future<void> _editPrice(BuildContext context) async {
    final menu = context.read<MenuState>();
    final messenger = ScaffoldMessenger.of(context);
    final price = await showDialog<double>(
      context: context,
      builder: (_) => _PriceDialog(item: item),
    );
    if (price == null || price == item.price) return;
    try {
      await menu.setPrice(item.id, price);
      messenger.showSnackBar(SnackBar(content: Text('${item.name} is now ${cedis(price)}.')));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(friendlyError(e))));
    }
  }
}

class _PriceDialog extends StatefulWidget {
  const _PriceDialog({required this.item});

  final MenuItem item;

  @override
  State<_PriceDialog> createState() => _PriceDialogState();
}

class _PriceDialogState extends State<_PriceDialog> {
  late final _field = TextEditingController(text: widget.item.price.toStringAsFixed(2));
  String? _error;

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  void _save() {
    final value = double.tryParse(_field.text.trim());
    if (value == null || value <= 0 || value >= 10000) {
      setState(() => _error = 'Enter a price between ₵0.01 and ₵9,999.99.');
      return;
    }
    Navigator.of(context).pop((value * 100).round() / 100);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.item.name),
      content: TextField(
        controller: _field,
        autofocus: true,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d{0,4}(\.\d{0,2})?'))],
        style: Theme.of(context).textTheme.titleLarge,
        decoration: InputDecoration(labelText: 'Price', prefixText: '₵ ', errorText: _error),
        onSubmitted: (_) => _save(),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
        FilledButton(onPressed: _save, child: const Text('Save price')),
      ],
    );
  }
}
