import 'photo_preview.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import '../domain/artwork.dart';
import '../domain/page_sizes.dart';
import '../services/photo_service.dart';
import '../studio_theme.dart';

class PhotoImportScreen extends StatefulWidget {
  final ArtworkStore store;
  final bool camera;
  const PhotoImportScreen({
    super.key,
    required this.store,
    this.camera = false,
  });
  @override
  State<PhotoImportScreen> createState() => _PhotoImportScreenState();
}

class _PhotoImportScreenState extends State<PhotoImportScreen> {
  Uint8List? original, preview;
  int turns = 0, difficulty = 2;
  bool background = true, numbers = false, busy = false;
  String? error;
  CanvasSize page = canvasSizes.first;
  double left = 0, top = 0, right = 1, bottom = 1;
  bool cropping = false, adjusting = false;
  @override
  void initState() {
    super.initState();
    pick();
  }

  Future<void> pick() async {
    try {
      final file = await ImagePicker().pickImage(
        source: widget.camera ? ImageSource.camera : ImageSource.gallery,
        maxWidth: 2400,
        imageQuality: 95,
      );
      if (file == null) {
        if (mounted) Navigator.pop(context);
        return;
      }
      final bytes = await file.readAsBytes();
      if (mounted) {
        setState(() {
          original = bytes;
          preview = bytes;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => error = 'Photo access is unavailable. You can try again.',
        );
      }
    }
  }

  Future<void> rotate() async {
    if (original == null || adjusting || busy) return;
    setState(() => adjusting = true);
    try {
      final next = (turns + 1) % 4;
      final bytes = await compute(rotatePhoto, {
        'bytes': original!,
        'turns': next,
      });
      if (mounted) {
        setState(() {
          turns = next;
          preview = bytes;
          left = top = 0;
          right = bottom = 1;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(
          () =>
              error =
                  'This photo could not be rotated. Your original is unchanged.',
        );
      }
    } finally {
      if (mounted) setState(() => adjusting = false);
    }
  }

  Future<void> applyCrop() async {
    if (preview == null || adjusting || busy) return;
    setState(() => adjusting = true);
    try {
      final bytes = await compute(cropPhoto, {
        'bytes': preview!,
        'left': left,
        'top': top,
        'right': right,
        'bottom': bottom,
      });
      if (mounted) {
        setState(() {
          original = preview = bytes;
          turns = 0;
          cropping = false;
          left = top = 0;
          right = bottom = 1;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(
          () =>
              error =
                  'This crop could not be applied. Your photo is unchanged.',
        );
      }
    } finally {
      if (mounted) setState(() => adjusting = false);
    }
  }

  Future<void> useReference() async {
    if (preview == null || busy || adjusting) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final artwork = await PhotoService(
        widget.store,
      ).retainReference(preview!, width: page.width, height: page.height);
      if (mounted) Navigator.pop(context, artwork);
    } catch (_) {
      if (mounted) {
        setState(
          () =>
              error = 'Unable to save the reference. Your photo is still here.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> convert() async {
    if (preview == null || busy || adjusting) return;
    final allowed = await showDialog<bool>(
      context: context,
      builder:
          (_) => AlertDialog(
            title: const Text('Convert your photo?'),
            content: const Text(
              'This sends this photo to OpenAI using your saved API key. API usage is charged to your OpenAI account.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Convert Photo'),
              ),
            ],
          ),
    );
    if (allowed != true || !mounted) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final output = await PrivateAI().convert(
        preview!,
        difficulty: difficulty,
        background: background,
        aspect: page.width / page.height,
      );
      final a = await PhotoService(widget.store).retainPhoto(
        preview!,
        output,
        width: page.width,
        height: page.height,
        numbers: numbers,
      );
      if (mounted) Navigator.pop(context, a);
    } catch (e) {
      if (mounted) {
        setState(
          () =>
              error =
                  e is PhotoConversionException
                      ? e.message
                      : 'Unable to save the conversion. Your original photo is still here.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !busy,
    child: Scaffold(
      backgroundColor: studioBlue,
      appBar: AppBar(
        automaticallyImplyLeading: false,
        leadingWidth: 80,
        leading: TextButton(
          onPressed: busy ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        title: const Text('New Artwork', style: TextStyle(fontSize: 18)),
        centerTitle: true,
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 850),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              StudioPanel(
                child: Row(
                  children: [
                    Image.asset(
                      'assets/catalog/icon_5.png',
                      width: 64,
                      height: 64,
                    ),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Your photo, your colors',
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            'Choose the details, then bring your picture to life.',
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              if (preview != null)
                StudioPanel(
                  child: Column(
                    children: [
                      SizedBox(
                        height: MediaQuery.sizeOf(context).height * .36,
                        child: PhotoPreview(
                          bytes: preview!,
                          crop: Rect.fromLTRB(left, top, right, bottom),
                          cropping: cropping,
                          onCrop:
                              (rect) => setState(() {
                                left = rect.left;
                                top = rect.top;
                                right = rect.right;
                                bottom = rect.bottom;
                              }),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          TextButton.icon(
                            onPressed: busy || adjusting ? null : rotate,
                            icon: const Icon(Icons.rotate_right),
                            label: const Text('Rotate 90°'),
                          ),
                          TextButton.icon(
                            onPressed:
                                busy
                                    ? null
                                    : () =>
                                        setState(() => cropping = !cropping),
                            icon: const Icon(Icons.crop),
                            label: const Text('Crop'),
                          ),
                        ],
                      ),
                      if (cropping) ...[
                        const Text(
                          'Crop edges — rotation does not crop the photo',
                        ),
                        const Text('Left / Right'),
                        RangeSlider(
                          values: RangeValues(left, right),
                          onChanged: (v) {
                            if (v.end - v.start < .1) return;
                            setState(() {
                              left = v.start;
                              right =
                                  (v.end - v.start) < .1
                                      ? (v.start + .1).clamp(0, 1)
                                      : v.end;
                            });
                          },
                        ),
                        const Text('Top / Bottom'),
                        RangeSlider(
                          values: RangeValues(top, bottom),
                          onChanged: (v) {
                            if (v.end - v.start < .1) return;
                            setState(() {
                              top = v.start;
                              bottom =
                                  (v.end - v.start) < .1
                                      ? (v.start + .1).clamp(0, 1)
                                      : v.end;
                            });
                          },
                        ),
                        TextButton(
                          onPressed: adjusting ? null : applyCrop,
                          child: const Text('Apply Crop'),
                        ),
                      ],
                    ],
                  ),
                ),
              const SizedBox(height: 16),
              StudioPanel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Coloring page'),
                    DropdownButton<CanvasSize>(
                      isExpanded: true,
                      value: page,
                      items:
                          canvasSizes
                              .map(
                                (p) => DropdownMenuItem(
                                  value: p,
                                  child: Text(
                                    '${p.name} · ${p.width} × ${p.height}',
                                  ),
                                ),
                              )
                              .toList(),
                      onChanged: busy ? null : (v) => setState(() => page = v!),
                    ),
                    Text('Detail level $difficulty'),
                    Slider(
                      value: difficulty.toDouble(),
                      min: 1,
                      max: 5,
                      divisions: 4,
                      label: '$difficulty',
                      onChanged:
                          busy
                              ? null
                              : (v) => setState(() => difficulty = v.round()),
                    ),
                    SwitchListTile(
                      title: const Text('Keep background'),
                      value: background,
                      onChanged:
                          busy ? null : (v) => setState(() => background = v),
                    ),
                    SwitchListTile(
                      title: const Text('Color by numbers'),
                      value: numbers,
                      onChanged:
                          busy ? null : (v) => setState(() => numbers = v),
                    ),
                  ],
                ),
              ),
              if (error != null)
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(
                    error!,
                    style: const TextStyle(color: Colors.red),
                  ),
                ),
              const SizedBox(height: 16),
              if (preview != null && !busy)
                OutlinedButton.icon(
                  onPressed: useReference,
                  icon: const Icon(Icons.photo_outlined),
                  label: const Text('Use as Drawing Reference'),
                ),
              if (busy)
                const Center(
                  child: Column(
                    children: [
                      CircularProgressIndicator(),
                      Text('Creating your coloring page…'),
                    ],
                  ),
                )
              else
                StudioButton(
                  selected: true,
                  onPressed: preview == null || adjusting ? null : convert,
                  child: const Center(child: Text('Create Coloring Page')),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}

Uint8List rotatePhoto(Map<String, dynamic> args) {
  final image = img.decodeImage(args['bytes'] as Uint8List);
  if (image == null) {
    throw const PhotoConversionException('Photo could not be opened.');
  }
  return Uint8List.fromList(
    img.encodeJpg(
      img.copyRotate(
        img.bakeOrientation(image),
        angle: (args['turns'] as int) * 90,
      ),
      quality: 95,
    ),
  );
}

Uint8List cropPhoto(Map<String, dynamic> args) {
  final image = img.decodeImage(args['bytes'] as Uint8List)!;
  final l = ((args['left'] as double) * image.width).floor().clamp(
        0,
        image.width - 1,
      ),
      t = ((args['top'] as double) * image.height).floor().clamp(
        0,
        image.height - 1,
      );
  final r = ((args['right'] as double) * image.width).ceil().clamp(
        l + 1,
        image.width,
      ),
      b = ((args['bottom'] as double) * image.height).ceil().clamp(
        t + 1,
        image.height,
      );
  return Uint8List.fromList(
    img.encodeJpg(
      img.copyCrop(image, x: l, y: t, width: r - l, height: b - t),
      quality: 95,
    ),
  );
}
