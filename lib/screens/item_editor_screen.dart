import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../models/menu_item.dart';
import '../models/store_info.dart';
import '../state/connection.dart';
import '../state/menu_state.dart';
import '../theme.dart';
import '../utils/error_message.dart';
import '../widgets/photo_field.dart';

/// Add a menu item, or change one: name, price, section, a line about it,
/// a photo, dietary labels, and whether it's in stock.
class ItemEditorScreen extends StatefulWidget {
  const ItemEditorScreen({super.key, this.item});

  /// Null to add a new item.
  final MenuItem? item;

  @override
  State<ItemEditorScreen> createState() => _ItemEditorScreenState();
}

class _ItemEditorScreenState extends State<ItemEditorScreen> {
  late final _name = TextEditingController(text: widget.item?.name);
  late final _price = TextEditingController(text: widget.item?.price.toStringAsFixed(2));
  late final _section = TextEditingController(text: widget.item?.category);
  late final _about = TextEditingController(text: widget.item?.description);
  late String? _photo = widget.item?.imageUrl;
  late bool _available = widget.item?.available ?? true;
  late final Set<String> _diets = {...?widget.item?.diets};
  String? _error;
  bool _busy = false;

  /// The item as saved, once it has been: a new item whose labels failed is
  /// already on the menu, so trying again must edit it, not add another.
  late MenuItem? _saved = widget.item;

  bool get _isNew => widget.item == null;

  @override
  void dispose() {
    _name.dispose();
    _price.dispose();
    _section.dispose();
    _about.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    final price = double.tryParse(_price.text.trim());
    final section = _section.text.trim();
    final error = name.length < 2
        ? 'Give the item a name.'
        : price == null || price <= 0 || price >= 10000
            ? 'Enter a price between ₵0.01 and ₵9,999.99.'
            : section.length < 2
                ? 'Pick a section, like Rice or Drinks.'
                : null;
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    final menu = context.read<MenuState>();
    final navigator = Navigator.of(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await menu.save(
        itemId: _saved?.id,
        name: name,
        price: (price! * 100).round() / 100,
        category: section,
        description: _about.text.trim(),
        imageUrl: _photo != _saved?.imageUrl ? _photo : null,
        available: _available,
        diets: _diets,
      );
      navigator.pop(true);
    } on LabelsNotSaved catch (e) {
      if (mounted) {
        setState(() {
          _saved = e.item;
          _error = 'The item is saved, but its dietary labels aren\'t: ${friendlyError(e.cause)} Tap Save to try again.';
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _delete() async {
    final menu = context.read<MenuState>();
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Delete ${widget.item!.name}?'),
        content: const Text('It comes off your menu for good. To hide it for a while, switch it off instead.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Keep it')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Delete')),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => _busy = true);
    try {
      await menu.delete(widget.item!.id);
      navigator.pop(true);
      messenger.showSnackBar(SnackBar(content: Text('${widget.item!.name} deleted.')));
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final online = context.watch<Connection>().online;
    final used = context.select<MenuState, List<String>>((m) => m.sections);
    final suggestions = {...used, ...itemSectionSuggestions}.take(14).toList();

    return Scaffold(
      appBar: AppBar(
        title: Text(_isNew ? 'Add an item' : 'Edit item'),
        actions: [
          if (!_isNew)
            IconButton(
              tooltip: 'Delete item',
              onPressed: _busy || !online ? null : _delete,
              icon: const Icon(Icons.delete_outline),
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          TextField(
            key: const Key('item-name'),
            controller: _name,
            maxLength: 60,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'Name', hintText: 'Jollof rice with chicken', counterText: ''),
          ),
          const SizedBox(height: 16),
          TextField(
            key: const Key('item-price'),
            controller: _price,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d{0,4}(\.\d{0,2})?'))],
            decoration: const InputDecoration(labelText: 'Price', prefixText: '₵ '),
          ),
          const SizedBox(height: 16),
          TextField(
            key: const Key('item-section'),
            controller: _section,
            maxLength: 40,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'Section', hintText: 'Rice', counterText: ''),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final s in suggestions)
                ChoiceChip(
                  label: Text(s),
                  selected: _section.text.trim() == s,
                  onSelected: (_) => setState(() => _section.text = s),
                ),
            ],
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _about,
            maxLength: 300,
            minLines: 2,
            maxLines: 4,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'Description (optional)', alignLabelWithHint: true),
          ),
          const SizedBox(height: 8),
          PhotoField(
            label: 'Photo (optional)',
            hint: 'Items with a photo get ordered more',
            url: _photo,
            aspectRatio: 4 / 3,
            onUploaded: (url) async => setState(() => _photo = url),
          ),
          const SizedBox(height: 16),
          Text('Dietary labels (optional)', style: text.titleSmall),
          const SizedBox(height: 4),
          Text(
            'Customers who filter by diet only see items labelled here. Tick only what is true for every portion.',
            style: text.bodySmall,
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final (key, label) in MenuItem.dietOptions)
                FilterChip(
                  key: Key('diet-$key'),
                  label: Text(label),
                  selected: _diets.contains(key),
                  onSelected: (on) => setState(() {
                    on ? _diets.add(key) : _diets.remove(key);
                    // Vegan food is vegetarian too; the server adds it either way.
                    if (on && key == 'vegan') _diets.add('vegetarian');
                  }),
                ),
            ],
          ),
          const SizedBox(height: 12),
          SwitchListTile(
            value: _available,
            onChanged: (v) => setState(() => _available = v),
            activeTrackColor: AppColors.ready,
            contentPadding: EdgeInsets.zero,
            title: Text('In stock', style: text.bodyLarge),
            subtitle: Text(_available ? 'Customers can order it.' : "Hidden from customers until you switch it on."),
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(_error!, style: text.bodyMedium?.copyWith(color: AppColors.brandInk)),
          ],
          const SizedBox(height: 16),
          FilledButton(
            key: const Key('save-item'),
            onPressed: _busy || !online ? null : _save,
            child: Text(_busy ? 'Saving…' : (_isNew ? 'Add to menu' : 'Save')),
          ),
        ],
      ),
    );
  }
}
