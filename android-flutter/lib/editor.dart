import 'widgets/studio_color_picker.dart';
import 'screens/payments.dart';
import 'widgets/brush_preset_card.dart';
import 'paint/canvas_viewport.dart';
import 'dart:ui' as ui;
import 'dart:math' as math;
import 'dart:io';
import 'services/export_service.dart';
import 'screens/canvas_size_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart';
import 'domain/regions.dart';
import 'dart:convert';
import 'paint/paint_controller.dart';
import 'studio_theme.dart';
import 'domain/artwork.dart';

const curatedBrushNames = <String>{
  'Colour Pencil',
  'Graphite Pencil',
  'Mech Pencil',
  'Sketching Pencil',
  'Colour Pencil Sharp',
  'Wax Crayon',
  'Big Wash',
  'Water Colour Round',
  'Watercolor Fine',
  'Watercolor Speckled',
  'Watercolor High Pigment',
  'Oil Paint',
  'Oil Paint Flat',
  'Oil Paint Lumpy',
  'Big Oil',
  'Palette Knife',
  'Soft Pastel',
  'Square Pastel',
  'Oil Pastel',
  'Pastel Patterned',
  'Big Pastel',
  'Spray',
  'Dot Spray',
  'Air Brush Heavy',
  'Spikey Splatter',
};

/// Pointer updates repaint only the drawing surface, avoiding a widget rebuild
/// for every sample. Stroke history stays in document coordinates.
class DrawingRepaint extends ChangeNotifier {
  void markDirty() => notifyListeners();
}

class DrawingEditor extends StatefulWidget {
  final Artwork artwork;
  final ArtworkStore store;
  const DrawingEditor({super.key, required this.artwork, required this.store});
  @override
  State<DrawingEditor> createState() => _DrawingEditorState();
}

class _DrawingEditorState extends State<DrawingEditor>
    with WidgetsBindingObserver {
  final repaint = DrawingRepaint();
  final paintController = PaintController();
  List<Map<String, dynamic>> sourceCatalog = [];
  Map<String, dynamic>? sourcePreset;
  void repaintAndRender({bool immediate = false}) {
    repaint.markDirty();
    paintController.schedule(widget.artwork, regions, immediate: immediate);
  }

  Future<void> loadCatalog() async {
    final data =
        jsonDecode(
              await rootBundle.loadString(
                'assets/ArtSetBrushes/CompleteCatalog.json',
              ),
            )
            as List;
    if (!mounted) return;
    sourceCatalog =
        data.map((v) => Map<String, dynamic>.from(v as Map)).toList();
    sourcePreset = preferredPreset('pencil');
    variant = sourcePreset?['name'] as String? ?? variant;
    prepareSelectedTip();
    panelChanges.value++;
  }

  Map<String, dynamic>? preferredPreset(String id) {
    const names = {
      'pencil': 'Graphite Pencil',
      'crayon': 'Wax Crayon',
      'watercolor': 'Big Wash',
      'oil': 'Oil Paint',
      'pastel': 'Soft Pastel',
      'spray': 'Air Brush Heavy',
    };
    return sourceCatalog.where((p) => p['name'] == names[id]).firstOrNull ??
        sourceCatalog
            .where((p) => (p['material'] as String).toLowerCase() == id)
            .firstOrNull;
  }

  void prepareSelectedTip() {
    final renderers = sourcePreset?['renderers'] as List?;
    paintController.prepareTip(renderers?.firstOrNull?['shape'] as String?);
  }

  final redo = <Map<String, dynamic>>[];
  final transform = TransformationController();
  Color color = Colors.pink;
  double size = 8;
  double opacity = 1;
  double wetness = .7, paintLoad = .7;
  String variant = 'Soft Graphite';
  String search = '';
  final panelChanges = ValueNotifier<int>(0);
  void updatePanel(VoidCallback change) {
    setState(change);
    panelChanges.value++;
  }

  String material = 'pencil';
  String panelMode = 'Brush';
  String tool = 'Brush';
  bool panel = true;
  bool layersPanel = false;
  final pointers = <int>{};
  Map<String, dynamic>? current;
  RegionMap? regions;
  final Map<int, Path> regionPaths = {};
  bool stayInside = true;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    stayInside = widget.artwork.stayInside;
    color = Color(widget.artwork.palette.first);
    paintController.addListener(repaint.markDirty);
    loadCatalog();
    loadRegions();
    paintController.schedule(widget.artwork, null, immediate: true);
  }

  Future<void> loadRegions() async {
    final id = widget.artwork.templateId;
    if (id == null && widget.artwork.outlinePath == null) return;
    final bytes =
        widget.artwork.outlinePath != null
            ? ByteData.sublistView(
              await File(widget.artwork.outlinePath!).readAsBytes(),
            )
            : await rootBundle.load('assets/catalog/outline_$id.png');
    final codec = await ui.instantiateImageCodec(
      bytes.buffer.asUint8List(),
      targetWidth: 400,
    );
    final frame = await codec.getNextFrame();
    final image = frame.image;
    final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    if (data == null) {
      image.dispose();
      codec.dispose();
      return;
    }
    final rgba = data.buffer.asUint8List();
    final colors = List<int>.generate(
      image.width * image.height,
      (i) => rgba[i * 4 + 3] > 32 ? -1 : 0,
    );
    final width = image.width, height = image.height;
    image.dispose();
    codec.dispose();
    final map = await compute(buildRegions, <String, dynamic>{
      'colors': colors,
      'width': width,
      'height': height,
    });
    if (!mounted) return;
    regions = await ExportService.photoColors(widget.artwork, map);
    if (!mounted) return;
    repaintAndRender(immediate: true);
  }

  Future<void> save() {
    repaintAndRender(immediate: true);
    return widget.store.retain(widget.artwork);
  }

  void undo() {
    if (widget.artwork.strokes.isEmpty) return;
    redo.add(widget.artwork.strokes.removeLast());
    paintController.invalidate();
    repaint.markDirty();
    save();
  }

  Future<void> renameArtwork() async {
    final field = TextEditingController(text: widget.artwork.title);
    final name = await showDialog<String>(
      context: context,
      builder:
          (context) => AlertDialog(
            title: const Text('Artwork name'),
            content: TextField(
              controller: field,
              autofocus: true,
              maxLength: 80,
              onSubmitted: (name) => Navigator.pop(context, name),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context, field.text),
                child: const Text('Save'),
              ),
            ],
          ),
    );
    field.dispose();
    if (name != null && name.trim().isNotEmpty && mounted) {
      updatePanel(() => widget.artwork.title = name.trim());
      await save();
    }
  }

  Future<void> showPalettes() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      constraints: const BoxConstraints(maxWidth: 580),
      backgroundColor: const Color(0xfff2f2f7),
      showDragHandle: true,
      builder:
          (sheetContext) => StatefulBuilder(
            builder:
                (context, refresh) => SafeArea(
                  child: SizedBox(
                    height: MediaQuery.sizeOf(context).height * .78,
                    child: ListView(
                      padding: const EdgeInsets.all(20),
                      children: [
                        Align(alignment: Alignment.centerRight, child: TextButton(onPressed: () => Navigator.pop(sheetContext), child: const Text('Done'))),
                        const Text(
                          'Palettes',
                          style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 12),
                        const Text('Photo Colors'),
                        paletteSwatches(widget.artwork.palette),
                        TextButton.icon(
                          icon: const Icon(Icons.add),
                          label: const Text('Save Photo Colors'),
                          onPressed: () async {
                            await widget.store.savePalette(
                              widget.artwork.title,
                              List<int>.of(widget.artwork.palette),
                            );
                            if (context.mounted) refresh(() {});
                          },
                        ),
                        const Text('Studio Colors'),
                        paletteSwatches(const [
                          0xfff79938,
                          0xff5ca45b,
                          0xff61a7d3,
                          0xfff4cf50,
                          0xffcd6892,
                          0xff8f6db1,
                          0xff855d41,
                          0xffefe5cc,
                          0xff000000,
                          0xffffffff,
                        ]),
                        const SizedBox(height: 16),
                        for (final palette in widget.store.palettes) ...[
                          Row(
                            children: [
                              Expanded(child: Text(palette.name)),
                              IconButton(
                                tooltip: 'Delete palette',
                                icon: const Icon(
                                  Icons.delete_outline,
                                  color: Colors.red,
                                ),
                                onPressed: () async {
                                  await widget.store.deletePalette(palette.id);
                                  if (context.mounted) refresh(() {});
                                },
                              ),
                            ],
                          ),
                          paletteSwatches(palette.colors),
                        ],
                      ],
                    ),
                  ),
                ),
          ),
    );
  }

  void selectColor(Color selected) {
    HapticFeedback.selectionClick();
    updatePanel(() => color = selected);
  }

  Widget paletteSwatches(List<int> colors) => Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      for (final value in colors)
        IconButton(
          tooltip: 'Use color',
          onPressed: () => selectColor(Color(value)),
          icon: Icon(Icons.circle, size: 36, color: Color(value)),
        ),
    ],
  );

  Future<void> pickColor() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      constraints: const BoxConstraints(maxWidth: 420),
      backgroundColor: const Color(0xfff2f2f7),
      builder:
          (_) => SafeArea(
            child: SingleChildScrollView(
              child: StudioColorPicker(color: color, onChanged: selectColor),
            ),
          ),
    );
  }

  Future<void> exportArtwork() async {
    final action = await showModalBottomSheet<String>(
      context: context,
      builder:
          (_) => SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final name in [
                  'Share Image',
                  'Outline Image',
                  'PDF',
                  'Print',
                  'Change Size',
                  'Show / Hide Outline',
                  'Color by Numbers',
                  if (widget.artwork.referencePath != null)
                    'Show / Hide Reference',
                ])
                  ListTile(
                    title: Text(name),
                    onTap: () => Navigator.pop(context, name),
                  ),
              ],
            ),
          ),
    );
    try {
      if (action == 'Share Image' || action == 'Outline Image') {
        await ExportService.share(
          await ExportService.render(
            widget.artwork,
            outlinesOnly: action == 'Outline Image',
            lines: widget.artwork.outlineVisible,
          ),
          name: widget.artwork.title,
          isPdf: false,
        );
      }
      if (action == 'PDF' || action == 'Print') {
        final bytes = await ExportService.pdf(
          [widget.artwork],
          title: widget.artwork.title,
          outlinesOnly: false,
        );
        if (action == 'Print') {
          await ExportService.printPdf(bytes, widget.artwork.title);
        } else {
          await ExportService.share(
            bytes,
            name: widget.artwork.title,
            isPdf: true,
          );
        }
      }
      if (action == 'Show / Hide Reference') {
        updatePanel(
          () =>
              widget.artwork.referenceVisible =
                  !widget.artwork.referenceVisible,
        );
        save();
      }
      if (action == 'Show / Hide Outline') {
        updatePanel(
          () => widget.artwork.outlineVisible = !widget.artwork.outlineVisible,
        );
        save();
      }
      if (action == 'Color by Numbers') {
        updatePanel(() => widget.artwork.numbers = !widget.artwork.numbers);
        save();
      }
      if (action == 'Change Size' && mounted) {
        final size = await chooseCanvasSize(context, title: 'Change Size');
        if (size != null) {
          updatePanel(() {
            widget.artwork.width = size.width;
            widget.artwork.height = size.height;
          });
          save();
        }
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not export. Your drawing is safe.'),
          ),
        );
      }
    }
  }

  Widget layerControls() => SizedBox(
    width: 260,
    child: Column(
      children: [
        Row(
          children: [
            const Expanded(child: Text('Layers')),
            IconButton(
              icon: const Icon(Icons.add),
              onPressed: () {
                updatePanel(() => widget.artwork.addLayer());
                save();
              },
            ),
          ],
        ),
        Expanded(
          child: ReorderableListView(
            onReorder: (from, to) {
              updatePanel(() => widget.artwork.reorderLayer(from, to));
              repaint.markDirty();
              save();
            },
            children:
                widget.artwork.layers
                    .map(
                      (layer) => Dismissible(
                        key: ValueKey(layer.id),
                        direction: DismissDirection.endToStart,
                        confirmDismiss:
                            (_) async => widget.artwork.layers.length > 1,
                        background: const ColoredBox(
                          color: Colors.red,
                          child: Icon(Icons.delete, color: Colors.white),
                        ),
                        onDismissed: (_) {
                          updatePanel(
                            () => widget.artwork.deleteLayer(layer.id),
                          );
                          repaint.markDirty();
                          save();
                        },
                        child: Column(
                          children: [
                            ListTile(
                              selected:
                                  widget.artwork.selectedLayerId == layer.id,
                              title: Text(layer.name),
                              onTap:
                                  () => updatePanel(
                                    () =>
                                        widget.artwork.selectedLayerId =
                                            layer.id,
                                  ),
                              leading: Checkbox(
                                value: layer.visible,
                                onChanged: (v) {
                                  updatePanel(() => layer.visible = v!);
                                  repaint.markDirty();
                                  save();
                                },
                              ),
                              trailing: IconButton(
                                icon: Icon(
                                  layer.locked ? Icons.lock : Icons.lock_open,
                                ),
                                onPressed: () {
                                  updatePanel(
                                    () => layer.locked = !layer.locked,
                                  );
                                  save();
                                },
                              ),
                            ),
                            Slider(
                              value: layer.opacity,
                              onChanged: (v) {
                                updatePanel(() => layer.opacity = v);
                                repaint.markDirty();
                              },
                              onChangeEnd: (_) => save(),
                            ),
                          ],
                        ),
                      ),
                    )
                    .toList(),
          ),
        ),
      ],
    ),
  );
  void showLayers() {
    setState(() => panelMode = 'Layers');
    if (MediaQuery.sizeOf(context).width > 700 &&
        MediaQuery.sizeOf(context).height > 500) {
      setState(() {
        panel = true;
        layersPanel = true;
        panelMode = 'Layers';
      });
    } else {
      showModalBottomSheet(
        context: context,
        builder:
            (_) => ValueListenableBuilder<int>(
              valueListenable: panelChanges,
              builder: (context, value, child) => layerControls(),
            ),
      );
    }
  }

  Widget paperControls() => SizedBox(
    width: 280,
    child: ValueListenableBuilder<int>(
      valueListenable: panelChanges,
      builder:
          (context, value, child) => StudioPanel(
            glass: true,
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Paper',
                    style: TextStyle(
                      fontSize: 22,
                      color: studioInk,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const Text('Texture Strength'),
                  Slider(
                    value: widget.artwork.paperStrength,
                    onChanged: (v) {
                      updatePanel(() => widget.artwork.paperStrength = v);
                    },
                    onChangeEnd: (_) => save(),
                  ),
                  for (final entry
                      in {
                        'normal': 'Smooth',
                        'waterColourRough': 'Watercolor',
                        'canvas': 'Canvas',
                        'brown': 'Kraft',
                        'board': 'Board',
                        'seigaiha': 'Wave Paper',
                        'graph': 'Graph Paper',
                        'rawCanvas': 'Raw Canvas',
                        'weave': 'Woven Paper',
                        'asanoha': 'Hemp Pattern',
                        'circles': 'Circle Pattern',
                        'shippo': 'Overlapping Circles',
                        'sugar': 'Sugar Paper',
                        'dotted': 'Dot Grid',
                        'squared': 'Square Grid',
                        'canvasHeavy': 'Heavy Canvas',
                        'roughCanvas': 'Rough Canvas',
                        'lined': 'Lined Paper',
                        'light_brown': 'Light Brown',
                        'isometric': 'Isometric Grid',
                      }.entries)
                    ListTile(
                      selected: widget.artwork.paper == entry.key,
                      leading: ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: Image.asset(
                          'assets/ArtSetPapers/paper_${entry.key}.png',
                          width: 54,
                          height: 54,
                          fit: BoxFit.cover,
                        ),
                      ),
                      title: Text(entry.value),
                      onTap: () {
                        updatePanel(() => widget.artwork.paper = entry.key);
                        save();
                      },
                    ),
                ],
              ),
            ),
          ),
    ),
  );
  Widget controls() =>
      panelMode == 'Paper'
          ? paperControls()
          : SizedBox(
            width:
                MediaQuery.sizeOf(context).width < 700 ? double.infinity : 280,
            child: ValueListenableBuilder<int>(
              valueListenable: panelChanges,
              builder:
                  (context, value, child) => StudioPanel(
                    glass: true,
                    child: SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            tool == 'Brush' ? 'Brushes' : tool,
                            style: const TextStyle(
                              color: studioInk,
                              fontSize: 22,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          if (tool == 'Brush') ...[
                            const SizedBox(height: 12),
                            TextField(
                              onChanged: (v) => updatePanel(() => search = v),
                              decoration: const InputDecoration(
                                hintText: 'Find a brush',
                                prefixIcon: Icon(Icons.search),
                                filled: true,
                                fillColor: Colors.white,
                                border: OutlineInputBorder(
                                  borderSide: BorderSide.none,
                                  borderRadius: BorderRadius.all(
                                    Radius.circular(14),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 12),
                            GridView.count(
                              crossAxisCount:
                                  MediaQuery.sizeOf(context).width < 700
                                      ? 3
                                      : 2,
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              childAspectRatio: 1.3,
                              mainAxisSpacing: 8,
                              crossAxisSpacing: 8,
                              children: [
                                for (final id in [
                                  'pencil',
                                  'crayon',
                                  'watercolor',
                                  'oil',
                                  'pastel',
                                  'spray',
                                ])
                                  GestureDetector(
                                    onTap:
                                        () => updatePanel(() {
                                          material = id;
                                          sourcePreset = preferredPreset(id);
                                          prepareSelectedTip();
                                          variant =
                                              sourcePreset?['name']
                                                  as String? ??
                                              id;
                                        }),
                                    child: Container(
                                      padding: const EdgeInsets.all(6),
                                      decoration: BoxDecoration(
                                        color:
                                            material == id
                                                ? const Color(0xfff2d2eb)
                                                : Colors.white,
                                        borderRadius: BorderRadius.circular(14),
                                      ),
                                      child: Column(
                                        children: [
                                          Expanded(
                                            child: Image.asset(
                                              'assets/catalog/brush_$id.png',
                                              fit: BoxFit.contain,
                                            ),
                                          ),
                                          Text(
                                            '${id[0].toUpperCase()}${id.substring(1)}',
                                            style: const TextStyle(
                                              color: studioInk,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ],
                          const SizedBox(height: 12),
                          const Text('Size'),
                          Slider(
                            value: size,
                            min: 2,
                            max: 140,
                            onChanged: (v) => updatePanel(() => size = v),
                          ),
                          if (tool == 'Brush')
                            SwitchListTile(
                              title: const Text('Stay inside boundaries'),
                              value: stayInside,
                              onChanged: (v) {
                                updatePanel(() {
                                  stayInside = v;
                                  widget.artwork.stayInside = v;
                                });
                                save();
                              },
                            ),
                          if (tool == 'Brush')
                            ListTile(
                              leading: const Icon(Icons.format_color_fill),
                              title: const Text('Fill an area'),
                              selected: tool == 'Fill',
                              onTap:
                                  () => updatePanel(
                                    () =>
                                        tool =
                                            tool == 'Fill' ? 'Brush' : 'Fill',
                                  ),
                            ),
                          const Text('Opacity'),
                          Slider(
                            value: opacity,
                            min: .05,
                            onChanged: (v) => updatePanel(() => opacity = v),
                          ),
                          if (tool == 'Brush' && material == 'watercolor') ...[
                            const Text('Water'),
                            Slider(
                              value: wetness,
                              onChanged: (v) => updatePanel(() => wetness = v),
                            ),
                          ],
                          if (tool == 'Brush' && material == 'oil') ...[
                            const Text('Paint load'),
                            Slider(
                              value: paintLoad,
                              onChanged:
                                  (v) => updatePanel(() => paintLoad = v),
                            ),
                          ],
                          if (tool == 'Brush')
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              child: Text(
                                '${material[0].toUpperCase()}${material.substring(1)} brushes — choose a tip',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          if (tool == 'Brush')
                            for (final preset in sourceCatalog
                                .where(
                                  (p) => curatedBrushNames.contains(p['name']),
                                )
                                .where(
                                  (p) =>
                                      (p['material'] as String).toLowerCase() ==
                                          material &&
                                      (p['name'] as String)
                                          .toLowerCase()
                                          .contains(search.toLowerCase()),
                                ))
                              BrushPresetCard(
                                selected: sourcePreset?['id'] == preset['id'],
                                name: preset['name'] as String,
                                material: material,
                                previewColor: color,
                                compact: MediaQuery.sizeOf(context).width < 700,
                                catalogIndex: sourceCatalog.indexOf(preset),
                                onTap:
                                    () => updatePanel(() {
                                      sourcePreset = preset;
                                      prepareSelectedTip();
                                      variant = preset['name'] as String;
                                    }),
                              ),
                        ],
                      ),
                    ),
                  ),
            ),
          );
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused) {
      if (current != null) {
        current = null;
        save();
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    paintController.removeListener(repaint.markDirty);
    paintController.dispose();
    panelChanges.dispose();
    repaint.dispose();
    transform.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final wide =
        MediaQuery.sizeOf(context).width > 700 &&
        MediaQuery.sizeOf(context).height > 500;
    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: const Color(0xffbfdefc),
        appBar: PreferredSize(
          preferredSize: const Size.fromHeight(74),
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Row(
                children: [
                  StudioButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Icon(
                      Icons.arrow_back,
                      color: studioInk,
                      size: 22,
                    ),
                  ),
                  if (wide) ...[
                    const SizedBox(width: 10),
                    StudioButton(
                      onPressed: () => setState(() => panel = !panel),
                      child: const Icon(
                        Icons.view_sidebar_outlined,
                        color: studioInk,
                        size: 22,
                      ),
                    ),
                  ],
                  const Spacer(),
                  StudioMembershipBadge(
                    onPressed:
                        () => Navigator.push(
                          context,
                          MaterialPageRoute<void>(
                            builder: (_) => const PaymentScreen(),
                          ),
                        ),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    flex: 3,
                    child: StudioButton(
                      onPressed: renameArtwork,
                      child: Text(
                        widget.artwork.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: wide ? 20 : 14),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  StudioButton(
                    onPressed: () {
                      showDialog<void>(
                        context: context,
                        builder:
                            (_) => const AlertDialog(
                              title: Text('Drawing help'),
                              content: Text(
                                'Choose a brush and color. Pinch to zoom. Your work saves automatically.',
                              ),
                            ),
                      );
                    },
                    child: const Text('?', style: TextStyle(fontSize: 20)),
                  ),
                  const SizedBox(width: 8),
                  StudioButton(
                    selected: true,
                    onPressed: exportArtwork,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.ios_share, size: 20, color: studioInk),
                        if (wide) const Text(' Export'),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        body: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  children: [
                    StudioPanel(
                      glass: true,
                      child: Row(
                        children: [
                          for (final entry in <(String, int)>[
                            ('Brush', 7),
                            ('Smudge', 8),
                            ('Eraser', 9),
                            ('Undo', -1),
                            ('Redo', -2),
                            ('Layers', 10),
                            ('Paper', 11),
                          ])
                            Expanded(
                              child: GestureDetector(
                                onTap: () {
                                  if (entry.$1 == 'Undo') {
                                    undo();
                                    return;
                                  }
                                  if (entry.$1 == 'Redo') {
                                    if (redo.isNotEmpty) {
                                      widget.artwork.strokes.add(
                                        redo.removeLast(),
                                      );
                                      repaint.markDirty();
                                      save();
                                    }
                                    return;
                                  }
                                  if (entry.$1 == 'Layers') {
                                    showLayers();
                                    return;
                                  }
                                  setState(() {
                                    panelMode = entry.$1;
                                    if (entry.$1 != 'Paper') tool = entry.$1;
                                    panel = true;
                                    layersPanel = false;
                                  });
                                  if (!wide) {
                                    showModalBottomSheet(
                                      context: context,
                                      isScrollControlled: true,
                                      useSafeArea: true,
                                      showDragHandle: true,
                                      builder:
                                          (_) => SizedBox(
                                            height:
                                                MediaQuery.sizeOf(
                                                  context,
                                                ).height *
                                                .90,
                                            width: double.infinity,
                                            child: controls(),
                                          ),
                                    );
                                  }
                                },
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 5,
                                  ),
                                  decoration: BoxDecoration(
                                    color:
                                        panelMode == entry.$1
                                            ? const Color(0xfff2d2eb)
                                            : Colors.transparent,
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  child: Column(
                                    children: [
                                      if (entry.$2 >= 0)
                                        Image.asset(
                                          'assets/catalog/icon_${entry.$2}.png',
                                          height: wide ? 40 : 28,
                                        )
                                      else
                                        Icon(
                                          entry.$2 == -1
                                              ? Icons.undo
                                              : Icons.redo,
                                          color: studioInk,
                                          size: wide ? 36 : 26,
                                        ),
                                      Text(
                                        entry.$1,
                                        style: TextStyle(
                                          color: studioInk,
                                          fontSize: wide ? 13 : 10,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    Expanded(
                      child: Row(
                        children: [
                          Expanded(
                            child: LayoutBuilder(
                              builder: (context, bounds) {
                                final aspect =
                                    widget.artwork.width /
                                    widget.artwork.height;
                                final w =
                                    bounds.maxWidth / bounds.maxHeight > aspect
                                        ? bounds.maxHeight * aspect
                                        : bounds.maxWidth;
                                final h = w / aspect;
                                return Center(
                                  child: CanvasViewport(
                                    controller: transform,
                                    onUndo: undo,
                                    onMultitouch: () {
                                      if (current != null) {
                                        widget.artwork.strokes.remove(current);
                                        current = null;
                                        paintController.invalidate();
                                        repaintAndRender(immediate: true);
                                      }
                                    },
                                    child: SizedBox(
                                      width: w,
                                      height: h,
                                      child: Listener(
                                        onPointerDown: (e) {
                                          if (e.kind ==
                                                  ui.PointerDeviceKind.touch &&
                                              widget
                                                      .store
                                                      .preferences['fingerDrawing'] ==
                                                  false) {
                                            return;
                                          }
                                          if (widget
                                              .artwork
                                              .selectedLayer
                                              .locked) {
                                            return;
                                          }
                                          if (stayInside &&
                                              widget.artwork.templateId !=
                                                  null &&
                                              regions == null) {
                                            return;
                                          }
                                          pointers.add(e.pointer);
                                          if (stayInside &&
                                              regions != null &&
                                              regions!.regionAt(
                                                    (e.localPosition.dx /
                                                            w *
                                                            regions!.width)
                                                        .floor(),
                                                    (e.localPosition.dy /
                                                            h *
                                                            regions!.height)
                                                        .floor(),
                                                  ) ==
                                                  null) {
                                            return;
                                          }
                                          if (pointers.length > 1) {
                                            if (current != null) {
                                              widget.artwork.strokes.remove(
                                                current,
                                              );
                                              current = null;
                                              repaint.markDirty();
                                            }
                                            return;
                                          }
                                          current = {
                                            'region':
                                                stayInside
                                                    ? regions?.regionAt(
                                                      (e.localPosition.dx /
                                                              w *
                                                              (regions?.width ??
                                                                  0))
                                                          .floor(),
                                                      (e.localPosition.dy /
                                                              h *
                                                              (regions?.height ??
                                                                  0))
                                                          .floor(),
                                                    )
                                                    : null,
                                            'layerId':
                                                widget.artwork.selectedLayerId,
                                            'sourceShape':
                                                (sourcePreset?['renderers']
                                                        as List?)
                                                    ?.firstOrNull?['shape'],
                                            'sourceSurface':
                                                (sourcePreset?['renderers']
                                                        as List?)
                                                    ?.firstOrNull?['surface'],
                                            'time':
                                                DateTime.now()
                                                    .millisecondsSinceEpoch /
                                                1000,
                                            'tool': tool,
                                            'opacity': opacity,
                                            'water': wetness,
                                            'load': paintLoad,
                                            'variant': variant,
                                            'color': color.toARGB32(),
                                            'size': size,
                                            'material': material,
                                            'points': <List<double>>[
                                              [
                                                e.localPosition.dx / w,
                                                e.localPosition.dy / h,
                                                e.pressureMax > 1
                                                    ? e.pressure / e.pressureMax
                                                    : .65,
                                              ],
                                            ],
                                          };
                                          widget.artwork.strokes.add(current!);
                                          if (tool == 'Fill') {
                                            current = null;
                                            repaintAndRender(immediate: true);
                                            save();
                                          }
                                          redo.clear();
                                          repaint.markDirty();
                                        },
                                        onPointerMove: (e) {
                                          if (current == null ||
                                              pointers.length != 1) {
                                            return;
                                          }
                                          (current!['points'] as List).add([
                                            e.localPosition.dx / w,
                                            e.localPosition.dy / h,
                                            e.pressureMax > 1
                                                ? e.pressure / e.pressureMax
                                                : .65,
                                          ]);
                                          repaintAndRender();
                                        },
                                        onPointerUp: (e) {
                                          pointers.remove(e.pointer);
                                          if (current != null) {
                                            current = null;
                                            repaintAndRender(immediate: true);
                                            save();
                                          }
                                        },
                                        onPointerCancel: (e) {
                                          pointers.remove(e.pointer);
                                          current = null;
                                        },
                                        child: RepaintBoundary(
                                          child: Stack(
                                            fit: StackFit.expand,
                                            children: [
                                              const ColoredBox(
                                                color: Colors.white,
                                              ),
                                              IgnorePointer(
                                                child: Opacity(
                                                  opacity:
                                                      widget
                                                          .artwork
                                                          .paperStrength,
                                                  child: Image.asset(
                                                    'assets/ArtSetPapers/paper_${widget.artwork.paper}.png',
                                                    fit: BoxFit.fill,
                                                  ),
                                                ),
                                              ),
                                              CustomPaint(
                                                painter: StrokePainter(
                                                  widget.artwork,
                                                  repaint,
                                                  regions: regions,
                                                  controller: paintController,
                                                ),
                                                size: Size(w, h),
                                              ),
                                              if ((widget.artwork.templateId !=
                                                          null ||
                                                      widget
                                                              .artwork
                                                              .outlinePath !=
                                                          null) &&
                                                  widget.artwork.outlineVisible)
                                                IgnorePointer(
                                                  child:
                                                      widget
                                                                  .artwork
                                                                  .outlinePath !=
                                                              null
                                                          ? Image.file(
                                                            File(
                                                              widget
                                                                  .artwork
                                                                  .outlinePath!,
                                                            ),
                                                            fit: BoxFit.fill,
                                                          )
                                                          : Image.asset(
                                                            'assets/catalog/outline_${widget.artwork.templateId}.png',
                                                            fit: BoxFit.fill,
                                                          ),
                                                ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                        ],
                      ),
                    ),
                    SizedBox(
                      height: 64,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        children: [
                          IconButton(
                            tooltip: 'Saved palettes',
                            onPressed: showPalettes,
                            icon: const Icon(Icons.palette),
                          ),
                          IconButton(
                            tooltip: 'Choose color',
                            onPressed: pickColor,
                            icon: const Icon(Icons.color_lens_outlined),
                          ),
                          for (final entry
                              in widget.artwork.palette.asMap().entries)
                            AnimatedScale(
                              scale: color.toARGB32() == entry.value ? 1.12 : 1,
                              duration: const Duration(milliseconds: 120),
                              child: IconButton(
                                tooltip: 'Use color',
                                isSelected: color.toARGB32() == entry.value,
                                onPressed:
                                    () => selectColor(Color(entry.value)),
                                icon: Stack(
                                  alignment: Alignment.center,
                                  children: [
                                    Icon(
                                      Icons.circle,
                                      color: Color(entry.value),
                                      size: 36,
                                    ),
                                    if (widget.artwork.numbers)
                                      Text(
                                        '${entry.key + 1}',
                                        style: TextStyle(
                                          color:
                                              Color(
                                                        entry.value,
                                                      ).computeLuminance() >
                                                      .45
                                                  ? Colors.black
                                                  : Colors.white,
                                          fontSize: 12,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              if (wide && panel) ...[
                const SizedBox(width: 14),
                StudioGlassSurface(
                  child: layersPanel ? layerControls() : controls(),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class StrokePainter extends CustomPainter {
  final Artwork artwork;
  final RegionMap? regions;
  final Map<int, Path> paths = {};
  late final RegionMap? coverage = regions?.paintCoverage();
  final PaintFrame? _frame;
  final PaintController? controller;
  PaintFrame? get frame => controller?.frame ?? _frame;
  StrokePainter(
    this.artwork,
    Listenable repaint, {
    this.regions,
    PaintFrame? frame,
    this.controller,
  }) : _frame = frame,
       super(repaint: repaint);
  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRect(Offset.zero & size);

    for (final layer in artwork.layers) {
      if (!layer.visible) continue;
      canvas.saveLayer(
        Offset.zero & size,
        Paint()..color = Colors.white.withValues(alpha: layer.opacity),
      );
      final image = frame?.layers[layer.id];
      if (image != null) {
        canvas.drawImageRect(
          image,
          Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
          Offset.zero & size,
          Paint()..filterQuality = FilterQuality.none,
        );
      }
      for (var index = 0; index < artwork.strokes.length; index++) {
        final stroke = artwork.strokes[index];
        if ((stroke['layerId'] ?? 'base') != layer.id) continue;
        final rendered =
            frame != null && index < frame!.pointCounts.length
                ? frame!.pointCounts[index]
                : 0;
        if (rendered >= (stroke['points'] as List).length) continue;
        canvas.save();
        final region = stroke['region'] as int?;
        if (region != null && regions != null) {
          final path = paths.putIfAbsent(region, () {
            final path = Path();
            final m = coverage!;
            for (var y = 0; y < m.height; y++) {
              var x = 0;
              while (x < m.width) {
                if (m.labels[y * m.width + x] != region) {
                  x++;
                  continue;
                }
                final start = x;
                while (x < m.width && m.labels[y * m.width + x] == region) {
                  x++;
                }
                path.addRect(
                  Rect.fromLTRB(
                    start / m.width * size.width,
                    y / m.height * size.height,
                    x / m.width * size.width,
                    (y + 1) / m.height * size.height,
                  ),
                );
              }
            }
            return path;
          });
          canvas.clipPath(path);
        }
        if (stroke['tool'] == 'Fill' && region != null && regions != null) {
          canvas.drawRect(
            Offset.zero & size,
            Paint()
              ..color = Color(
                stroke['color'] as int,
              ).withValues(alpha: (stroke['opacity'] as num? ?? 1).toDouble()),
          );
          canvas.restore();
          continue;
        }
        // Brush pigment is displayed only by the material renderer.
        // A second flat touch preview changes its color and leaves a blob.
        if (stroke['tool'] != 'Eraser' && stroke['tool'] != 'Smudge') {
          canvas.restore();
          continue;
        }
        final allPoints = stroke['points'] as List;
        final pts = allPoints.sublist(rendered > 0 ? rendered - 1 : 0);
        final p =
            Paint()
              ..color = Color(
                stroke['color'] as int,
              ).withValues(alpha: (stroke['opacity'] as num? ?? 1).toDouble())
              ..blendMode =
                  stroke['tool'] == 'Eraser'
                      ? BlendMode.clear
                      : BlendMode.srcOver
              ..strokeWidth =
                  (stroke['size'] as num).toDouble() *
                  size.width /
                  artwork.width
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round
              ..style = PaintingStyle.stroke;
        final path = Path();
        for (var i = 0; i < pts.length; i++) {
          final xy = pts[i] as List;
          final x = (xy[0] as num).toDouble() * size.width,
              y = (xy[1] as num).toDouble() * size.height;
          if (i == 0) {
            path.moveTo(x, y);
          } else {
            path.lineTo(x, y);
          }
        }
        final tip = controller?.tips[stroke['sourceShape']];
        if (tip != null &&
            stroke['tool'] != 'Eraser' &&
            stroke['tool'] != 'Smudge') {
          final diameter = p.strokeWidth;
          final tipPaint =
              Paint()..colorFilter = ColorFilter.mode(p.color, BlendMode.srcIn);
          final family = stroke['material'];
          tipPaint.color = Colors.white.withValues(
            alpha:
                family == 'watercolor'
                    ? .24
                    : family == 'spray'
                    ? .16
                    : .65,
          );
          void stamp(double x, double y, double angle) {
            canvas.save();
            canvas.translate(x, y);
            canvas.rotate(angle);
            canvas.drawImageRect(
              tip,
              Rect.fromLTWH(0, 0, tip.width.toDouble(), tip.height.toDouble()),
              Rect.fromCenter(
                center: Offset.zero,
                width: diameter,
                height: diameter,
              ),
              tipPaint,
            );
            canvas.restore();
          }

          var last = Offset(
            (pts.first[0] as num) * size.width,
            (pts.first[1] as num) * size.height,
          );
          stamp(last.dx, last.dy, 0);
          for (final xy in pts.skip(1)) {
            final next = Offset(
              (xy[0] as num) * size.width,
              (xy[1] as num) * size.height,
            );
            final delta = next - last;
            final steps = math.max(
              1,
              (delta.distance / math.max(1, diameter * .16)).ceil(),
            );
            for (var n = 1; n <= steps; n++) {
              final q = Offset.lerp(last, next, n / steps)!;
              stamp(q.dx, q.dy, math.atan2(delta.dy, delta.dx));
            }
            last = next;
          }
        } else if (pts.length == 1) {
          final xy = pts.first as List;
          canvas.drawCircle(
            Offset(
              (xy[0] as num).toDouble() * size.width,
              (xy[1] as num).toDouble() * size.height,
            ),
            p.strokeWidth / 2,
            p..style = PaintingStyle.fill,
          );
        } else {
          canvas.drawPath(path, p);
        }
        canvas.restore();
      }
      canvas.restore();
    }
    if (artwork.numbers && regions != null) {
      for (final r in regions!.regions) {
        if (r.area < 12) continue;
        final text = TextPainter(
          text: TextSpan(
            text: '${r.colorIndex % artwork.palette.length + 1}',
            style: const TextStyle(color: Color(0xff555555), fontSize: 9),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        text.paint(
          canvas,
          Offset(
            r.anchorX / regions!.width * size.width - text.width / 2,
            r.anchorY / regions!.height * size.height - text.height / 2,
          ),
        );
      }
    }
  }

  @override
  bool shouldRepaint(StrokePainter oldDelegate) => true;
}

RegionMap buildRegions(Map<String, dynamic> data) {
  final width = data['width'] as int, height = data['height'] as int;
  return RegionMap.components(
    RegionMap.closeOutlineGaps(data['colors'] as List<int>, width, height),
    width,
    height,
  );
}
