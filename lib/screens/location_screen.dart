import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import '../services/device.dart';
import '../state/connection.dart';
import '../state/session.dart';
import '../theme.dart';
import '../utils/error_message.dart';

/// Where riders go to collect. The pin stays in the middle; the vendor
/// moves the map under it, which is easier than dragging a pin by thumb.
class LocationScreen extends StatefulWidget {
  const LocationScreen({super.key});

  /// Off in widget tests, which have no network.
  static bool showTiles = true;

  @override
  State<LocationScreen> createState() => _LocationScreenState();
}

class _LocationScreenState extends State<LocationScreen> {
  static const _accra = LatLng(5.6037, -0.1870);

  final _map = MapController();
  late final _landmark = TextEditingController(text: context.read<Session>().store?.location);
  late LatLng _centre;
  late bool _moved;
  bool _locating = false;
  bool _busy = false;
  String? _message;

  @override
  void initState() {
    super.initState();
    final store = context.read<Session>().store;
    _moved = store?.hasPin ?? false;
    _centre = _moved ? LatLng(store!.latitude!, store.longitude!) : _accra;
    // A new store most likely is being set up at the shop: start there.
    if (!_moved) WidgetsBinding.instance.addPostFrameCallback((_) => _useMyLocation());
  }

  @override
  void dispose() {
    _landmark.dispose();
    super.dispose();
  }

  Future<void> _useMyLocation() async {
    setState(() {
      _locating = true;
      _message = null;
    });
    try {
      final here = await Device.currentPosition();
      if (!mounted) return;
      _map.move(here, 17);
      setState(() {
        _centre = here;
        _moved = true;
      });
    } catch (e) {
      if (mounted) setState(() => _message = e is String ? e : friendlyError(e));
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  Future<void> _save() async {
    if (!_moved) {
      setState(() => _message = 'Move the map until the pin is on your shop.');
      return;
    }
    final session = context.read<Session>();
    final navigator = Navigator.of(context);
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await session.updateStore(
        latitude: _centre.latitude,
        longitude: _centre.longitude,
        location: _landmark.text.trim(),
      );
      navigator.pop();
    } catch (e) {
      if (mounted) setState(() => _message = friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  static String get _tiles {
    final url = dotenv.isInitialized ? dotenv.env['MAP_TILE_URL']?.trim() : null;
    return url == null || url.isEmpty ? 'https://tile.openstreetmap.org/{z}/{x}/{y}.png' : url;
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final online = context.watch<Connection>().online;

    return Scaffold(
      appBar: AppBar(title: const Text('Shop location')),
      body: Column(
        children: [
          Expanded(
            child: Stack(
              children: [
                FlutterMap(
                  mapController: _map,
                  options: MapOptions(
                    initialCenter: _centre,
                    initialZoom: _moved ? 17 : 13,
                    minZoom: 6,
                    maxZoom: 19,
                    interactionOptions: const InteractionOptions(flags: InteractiveFlag.all & ~InteractiveFlag.rotate),
                    onPositionChanged: (camera, hasGesture) {
                      if (!hasGesture) return;
                      setState(() {
                        _centre = camera.center;
                        _moved = true;
                      });
                    },
                  ),
                  children: [
                    if (LocationScreen.showTiles)
                      TileLayer(urlTemplate: _tiles, userAgentPackageName: 'com.foodhub.vendor'),
                    if (LocationScreen.showTiles)
                      const SimpleAttributionWidget(source: Text('OpenStreetMap contributors')),
                  ],
                ),
                // The pin's tip marks the centre of the map.
                const IgnorePointer(
                  child: Center(
                    child: Padding(
                      padding: EdgeInsets.only(bottom: 44),
                      child: Icon(Icons.location_on, size: 48, color: AppColors.brandInk),
                    ),
                  ),
                ),
                Positioned(
                  right: 16,
                  bottom: 16,
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.surface,
                      foregroundColor: AppColors.ink,
                      minimumSize: const Size(0, 48),
                      side: const BorderSide(color: AppColors.hairline),
                    ),
                    onPressed: _locating ? null : _useMyLocation,
                    icon: _locating
                        ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.my_location),
                    label: const Text("I'm at the shop"),
                  ),
                ),
              ],
            ),
          ),
          Material(
            color: AppColors.surface,
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      _moved ? 'Is the pin on your shop\'s entrance?' : 'Move the map until the pin is on your shop.',
                      style: text.titleMedium,
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      key: const Key('landmark'),
                      controller: _landmark,
                      maxLength: 120,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: const InputDecoration(
                        labelText: 'Landmark (helps the rider)',
                        hintText: 'Opposite Shell, Madina',
                        counterText: '',
                      ),
                    ),
                    if (_message != null) ...[
                      const SizedBox(height: 8),
                      Text(_message!, style: text.bodyMedium?.copyWith(color: AppColors.caution)),
                    ],
                    const SizedBox(height: 12),
                    FilledButton(
                      key: const Key('save-location'),
                      onPressed: _busy || !online ? null : _save,
                      child: Text(_busy ? 'Saving…' : 'Save location'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
