import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/device.dart';
import '../state/connection.dart';
import '../state/session.dart';
import '../theme.dart';
import '../utils/error_message.dart';

/// A photo slot: shows the current photo (or what it's for), and on tap
/// takes or picks one, uploads it to the store's folder and hands back the
/// URL. [onUploaded] saves it wherever it belongs.
class PhotoField extends StatefulWidget {
  const PhotoField({
    super.key,
    required this.label,
    required this.hint,
    required this.url,
    required this.onUploaded,
    this.aspectRatio = 16 / 9,
  });

  final String label;
  final String hint;
  final String? url;
  final Future<void> Function(String url) onUploaded;
  final double aspectRatio;

  @override
  State<PhotoField> createState() => _PhotoFieldState();
}

class _PhotoFieldState extends State<PhotoField> {
  bool _busy = false;

  Future<void> _pick() async {
    final session = context.read<Session>();
    final messenger = ScaffoldMessenger.of(context);
    final photo = await Device.pickPhoto(context);
    if (photo == null) return;
    setState(() => _busy = true);
    try {
      final url = await session.uploadImage(photo.bytes, photo.extension);
      await widget.onUploaded(url);
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text("Couldn't upload the photo. ${friendlyError(e)}")));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final online = context.watch<Connection>().online;
    final url = widget.url;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(widget.label, style: text.titleMedium),
        const SizedBox(height: 8),
        Semantics(
          button: true,
          label: url == null ? 'Add ${widget.label.toLowerCase()}' : 'Change ${widget.label.toLowerCase()}',
          child: Material(
            color: AppColors.raised,
            borderRadius: BorderRadius.circular(AppRadius.control),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: _busy || !online ? null : _pick,
              child: AspectRatio(
                aspectRatio: widget.aspectRatio,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (url != null)
                      Image.network(
                        url,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => const Center(child: Icon(Icons.broken_image_outlined, color: AppColors.inkSoft)),
                      )
                    else
                      Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(Icons.add_a_photo_outlined, size: 32, color: AppColors.inkSoft),
                            const SizedBox(height: 8),
                            Text(widget.hint, textAlign: TextAlign.center, style: text.bodyMedium?.copyWith(color: AppColors.inkSoft)),
                          ],
                        ),
                      ),
                    if (url != null && !_busy)
                      Positioned(
                        right: 8,
                        bottom: 8,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          decoration: BoxDecoration(color: AppColors.ink.withValues(alpha: 0.75), borderRadius: BorderRadius.circular(AppRadius.tag)),
                          child: Text('Change', style: text.bodySmall?.copyWith(color: Colors.white, fontWeight: FontWeight.w600)),
                        ),
                      ),
                    if (_busy)
                      Container(
                        color: AppColors.surface.withValues(alpha: 0.7),
                        child: const Center(child: CircularProgressIndicator()),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
