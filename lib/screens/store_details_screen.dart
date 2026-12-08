import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/store_info.dart';
import '../state/connection.dart';
import '../state/session.dart';
import '../theme.dart';
import '../utils/error_message.dart';

/// The shop's name, owner, type and a line about it. Used to open a new
/// store ([creating]) and to edit one later.
class StoreDetailsScreen extends StatefulWidget {
  const StoreDetailsScreen({super.key, this.creating = false});

  final bool creating;

  @override
  State<StoreDetailsScreen> createState() => _StoreDetailsScreenState();
}

class _StoreDetailsScreenState extends State<StoreDetailsScreen> {
  late final StoreInfo? _store = context.read<Session>().store;
  late final _name = TextEditingController(text: widget.creating ? '' : _store?.name);
  late final _owner = TextEditingController(text: widget.creating ? '' : _store?.ownerName);
  late final _about = TextEditingController(text: widget.creating ? '' : _store?.description);
  late String? _category = widget.creating ? null : _store?.category;
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    _owner.dispose();
    _about.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    final owner = _owner.text.trim();
    final error = name.length < 2
        ? 'Give your shop a name.'
        : owner.length < 2
            ? "Enter the owner's name."
            : _category == null
                ? 'Choose what kind of shop it is.'
                : null;
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    final session = context.read<Session>();
    final navigator = Navigator.of(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (widget.creating) {
        await session.createStore(name: name, category: _category!, ownerName: owner, description: _about.text.trim());
        navigator.popUntil((route) => route.isFirst);
      } else {
        await session.updateStore(name: name, category: _category, ownerName: owner, description: _about.text.trim());
        navigator.pop();
      }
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
    final categories = [...storeCategories, if (_category != null && !storeCategories.contains(_category)) _category!];

    return Scaffold(
      appBar: AppBar(title: Text(widget.creating ? 'Open your store' : 'Shop details')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          if (widget.creating) ...[
            Text(
              'Tell customers who you are. Next you\'ll pin your shop on the map, add a photo and put up your menu.',
              style: text.bodyLarge?.copyWith(color: AppColors.inkSoft, height: 1.4),
            ),
            const SizedBox(height: 24),
          ],
          TextField(
            key: const Key('shop-name'),
            controller: _name,
            textCapitalization: TextCapitalization.words,
            maxLength: 60,
            decoration: const InputDecoration(labelText: 'Shop name', hintText: "Auntie Ama's Kitchen", counterText: ''),
          ),
          const SizedBox(height: 16),
          TextField(
            key: const Key('owner-name'),
            controller: _owner,
            textCapitalization: TextCapitalization.words,
            maxLength: 60,
            decoration: const InputDecoration(labelText: "Owner's name", counterText: ''),
          ),
          const SizedBox(height: 24),
          Text('What do you sell?', style: text.titleMedium),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final c in categories)
                ChoiceChip(
                  label: Text(c),
                  selected: _category == c,
                  onSelected: (_) => setState(() => _category = c),
                  labelStyle: text.bodyMedium,
                ),
            ],
          ),
          const SizedBox(height: 24),
          TextField(
            controller: _about,
            maxLength: 300,
            minLines: 2,
            maxLines: 4,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'About your shop (optional)',
              hintText: 'Waakye, jollof and grilled tilapia, cooked fresh every morning.',
              alignLabelWithHint: true,
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(_error!, style: text.bodyMedium?.copyWith(color: AppColors.brandInk)),
          ],
          const SizedBox(height: 20),
          FilledButton(
            key: const Key('save-details'),
            onPressed: _busy || !online ? null : _save,
            child: Text(_busy ? 'Saving…' : (widget.creating ? 'Create my store' : 'Save')),
          ),
          if (widget.creating) ...[
            const SizedBox(height: 12),
            Text(
              'Mo Tsɔmi sets the delivery fee and minimum order for every store.',
              style: text.bodySmall,
            ),
          ],
        ],
      ),
    );
  }
}
