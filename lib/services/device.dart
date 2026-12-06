import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
import 'package:latlong2/latlong.dart';

typedef PickedPhoto = ({Uint8List bytes, String extension});

/// Device features behind replaceable functions, so widget tests can stand
/// in for the camera and GPS.
class Device {
  Device._();

  /// Asks camera or gallery, then returns a resized photo, or null if the
  /// vendor backed out.
  static Future<PickedPhoto?> Function(BuildContext context) pickPhoto = _pickPhoto;

  /// The phone's position, or throws with a sentence to show.
  static Future<LatLng> Function() currentPosition = _currentPosition;

  static Future<PickedPhoto?> _pickPhoto(BuildContext context) async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Take a photo'),
              onTap: () => Navigator.pop(context, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Choose from gallery'),
              onTap: () => Navigator.pop(context, ImageSource.gallery),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (source == null) return null;
    // Big enough for a phone screen, small enough to upload on mobile data.
    final file = await ImagePicker().pickImage(source: source, maxWidth: 1600, maxHeight: 1600, imageQuality: 80);
    if (file == null) return null;
    final name = file.name.toLowerCase();
    return (bytes: await file.readAsBytes(), extension: name.endsWith('.png') ? 'png' : 'jpg');
  }

  static Future<LatLng> _currentPosition() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      throw 'Turn on location in your phone settings, then try again.';
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied || permission == LocationPermission.deniedForever) {
      throw 'FoodHub Vendor needs location permission to find your shop. You can also move the map yourself.';
    }
    final p = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, timeLimit: Duration(seconds: 20)),
    );
    return LatLng(p.latitude, p.longitude);
  }
}
