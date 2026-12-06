import 'package:flutter/foundation.dart';
import 'services/photo_service.dart';
import 'dart:convert';
import 'package:path_provider/path_provider.dart';
import 'domain/artwork.dart';
import 'editor.dart';
import 'screens/photo_import.dart';
import 'screens/settings.dart';
import 'screens/canvas_size_dialog.dart';
import 'screens/books.dart';
import 'screens/payments.dart';
import 'services/export_service.dart';
import 'studio_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

void main() => runApp(const CanvesoApp());
const ink = Color(0xff090e4d);
const sky = Color(0xffbfdefc);

class CanvesoApp extends StatelessWidget {
  const CanvesoApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xff168cff)),
      scaffoldBackgroundColor: sky,
      cardTheme: const CardTheme(
        color: Colors.white,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(18)),
          side: BorderSide.none,
        ),
      ),
      chipTheme: const ChipThemeData(
        side: BorderSide.none,
        showCheckmark: false,
        selectedColor: Colors.amber,
        backgroundColor: Color(0xffdfedfa),
      ),
      fontFamily: 'CanvesoRounded',
    ),
    home: const StudioHome(),
  );
}

class StudioHome extends StatefulWidget {
  const StudioHome({super.key});
  @override
  State<StudioHome> createState() => _StudioHomeState();
}

class _StudioHomeState extends State<StudioHome> {
  ArtworkStore? store;
  @override
  void initState() {
    super.initState();
    getApplicationDocumentsDirectory().then((dir) async {
      final value = ArtworkStore(dir);
      await value.load();
      if (mounted) setState(() => store = value);
    });
  }

  void openArtwork(Artwork a) {
    if (store == null) return;
    Navigator.of(context)
        .push(
          MaterialPageRoute<void>(
            builder: (_) => DrawingEditor(artwork: a, store: store!),
          ),
        )
        .then((_) {
          if (mounted) setState(() {});
        });
  }

  Future<void> startArtwork(int mode) async {
    if (store == null) return;
    if (mode != 0) {
      final a = await showDialog<Artwork>(
        context: context,
        barrierDismissible: false,
        builder:
            (dialogContext) => Dialog(
              clipBehavior: Clip.antiAlias,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(28),
              ),
              insetPadding: const EdgeInsets.all(16),
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: 850,
                  maxHeight: 900,
                ),
                child: PhotoImportScreen(store: store!, camera: mode == 1),
              ),
            ),
      );
      if (a != null && mounted) openArtwork(a);
      return;
    }
    final selected = await chooseCanvasSize(context);
    if (selected != null && mounted) {
      openArtwork(
        Artwork(
          id: ArtworkStore.newId(),
          title: 'Untitled Artwork',
          width: selected.width,
          height: selected.height,
          stayInside: store!.preferences['stayInside'] as bool? ?? true,
        ),
      );
    }
  }

  bool openingArtwork = false;
  Future<void> openCatalogArtwork(Map item) async {
    if (store == null || openingArtwork) return;
    openingArtwork = true;
    try {
      final artwork = store!.openTemplate(
        item['id'] as int,
        item['title'] as String,
        detailed: item['detailed'] as bool,
      );
      if (artwork.isDraft) {
        final data = await rootBundle.load(
          'assets/catalog/cover_${item['id']}.png',
        );
        artwork.palette = await compute(
          extractPalette,
          data.buffer.asUint8List(),
        );
      }
      if (mounted) openArtwork(artwork);
    } finally {
      openingArtwork = false;
    }
  }

  bool templateLocked(int id) =>
      id >= 6 &&
      !(store?.documents.values.any(
            (a) => a.templateId == id && a.homeTemplate && !a.isDraft,
          ) ??
          false);
  bool testAccess = false;
  Future<void> plans({bool coins = false}) async {
    final allowed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => PaymentScreen(coins: coins)),
    );
    if (allowed == true && mounted) setState(() => testAccess = true);
  }

  Future<void> artworkActions(Artwork art) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      builder:
          (_) => SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final name in [
                  'Duplicate',
                  'Change Size',
                  'Share Image',
                  'Export PDF',
                  'Print',
                  'Delete',
                ])
                  ListTile(
                    title: Text(
                      name,
                      style: TextStyle(
                        color: name == 'Delete' ? Colors.red : null,
                      ),
                    ),
                    onTap: () => Navigator.pop(context, name),
                  ),
              ],
            ),
          ),
    );
    try {
      if (action == 'Duplicate') await store!.duplicate(art);
      if (action == 'Change Size' && mounted) {
        final size = await chooseCanvasSize(context, title: 'Change Size');
        if (size != null) {
          art.width = size.width;
          art.height = size.height;
          await store!.retain(art);
        }
      }
      if (action == 'Share Image') {
        await ExportService.share(
          await ExportService.render(art, lines: art.outlineVisible),
          name: art.title,
          isPdf: false,
        );
      }
      if (action == 'Export PDF' || action == 'Print') {
        final bytes = await ExportService.pdf(
          [art],
          title: art.title,
          outlinesOnly: false,
        );
        if (action == 'Print') {
          await ExportService.printPdf(bytes, art.title);
        } else {
          await ExportService.share(bytes, name: art.title, isPdf: true);
        }
      }
      if (action == 'Delete' && mounted) {
        final yes = await showDialog<bool>(
          context: context,
          builder:
              (_) => AlertDialog(
                title: const Text('Delete artwork?'),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(context, false),
                    child: const Text('Cancel'),
                  ),
                  TextButton(
                    onPressed: () => Navigator.pop(context, true),
                    child: const Text(
                      'Delete',
                      style: TextStyle(color: Colors.red),
                    ),
                  ),
                ],
              ),
        );
        if (yes == true) await store!.deleteArtwork(art.id);
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'This action could not finish. Your artwork is safe.',
            ),
          ),
        );
      }
    }
    if (mounted) setState(() {});
  }

  int tab = 0;
  String category = 'All';
  late final Future<List<dynamic>> catalog = rootBundle
      .loadString('assets/template_catalog.json')
      .then((s) => jsonDecode(s) as List<dynamic>);
  static const tabs = ['Home', 'My Art', 'Color Book', 'Help'];
  Widget navigation(bool wide) {
    Widget item(int i) => Expanded(
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: Material(
          color: tab == i ? Colors.amber : const Color(0xfffff7eb),
          borderRadius: BorderRadius.circular(18),
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: () => setState(() => tab = i),
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Image.asset(
                    'assets/catalog/icon_$i.png',
                    height: wide ? 48 : 32,
                  ),
                  Text(
                    tabs[i],
                    maxLines: 2,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: wide ? 17 : 12,
                      color: ink,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    if (wide) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: List.generate(
          4,
          (i) => SizedBox(
            height:
                125 +
                (MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.6) -
                        1) *
                    70,
            child: Row(children: [item(i)]),
          ),
        ),
      );
    }
    return StudioGlassSurface(child: Row(children: List.generate(4, item)));
  }

  Widget creationAction(int i, bool wide) {
    final titles = ['Blank Canvas', 'Take a Photo', 'Upload a Photo'];
    final captions = [
      'Start fresh with an empty canvas.',
      'Use your camera',
      'Choose a photo',
    ];
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.all(5),
        child: StudioButton(
          onPressed: () => startArtwork(i),
          color:
              [
                const Color(0xfffff3df),
                const Color(0xffffe5e2),
                const Color(0xffe2ffe9),
              ][i],
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 0, vertical: 3),
            child: Row(
              children: [
                Image.asset(
                  'assets/catalog/icon_${i + 4}.png',
                  width: wide ? 76 : 48,
                  height: 58,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        titles[i],
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: ink,
                          fontSize: wide ? 18 : 14,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        captions[i],
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: ink, fontSize: wide ? 13 : 11),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      final wide = bounds.maxWidth >= 900 && bounds.maxHeight >= 600;
      final short = bounds.maxHeight < 600;
      final typeScale = MediaQuery.textScalerOf(
        context,
      ).scale(1).clamp(1.0, 1.6);
      final body = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              StudioMembershipBadge(onPressed: () => plans()),
              const SizedBox(width: 8),
              StudioButton(
                onPressed: () => plans(coins: true),
                child: Row(
                  children: [
                    Image.asset("assets/PayCoin.png", height: 22),
                    const Text(" —"),
                  ],
                ),
              ),
              IconButton(
                icon: const Icon(Icons.settings, color: ink),
                onPressed:
                    store == null
                        ? null
                        : () => Navigator.push(
                          context,
                          MaterialPageRoute<void>(
                            builder: (_) => StudioSettings(store: store!),
                          ),
                        ),
              ),
            ],
          ),
          if (tab == 0) ...[
            if (wide || short)
              SizedBox(
                height: (wide ? 118 : 100) * typeScale,
                child: Row(
                  children: List.generate(3, (i) => creationAction(i, wide)),
                ),
              )
            else ...[
              SizedBox(
                height: 95 * typeScale,
                child: Row(children: [creationAction(0, false)]),
              ),
              SizedBox(
                height: 100 * typeScale,
                child: Row(
                  children: [
                    creationAction(1, false),
                    creationAction(2, false),
                  ],
                ),
              ),
            ],
            Padding(
              padding: EdgeInsets.symmetric(vertical: short ? 6 : 16),
              child: const Text(
                'Pick something to color',
                style: TextStyle(
                  fontSize: 20,
                  color: ink,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children:
                    ['All', 'Popular', 'Nature', 'Animals', 'Holidays']
                        .map(
                          (c) => Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: ChoiceChip(
                              label: Text(c),
                              selected: category == c,
                              onSelected: (_) => setState(() => category = c),
                            ),
                          ),
                        )
                        .toList(),
              ),
            ),
            Expanded(
              child: FutureBuilder<List<dynamic>>(
                future: catalog,
                builder: (context, snapshot) {
                  final items =
                      (snapshot.data ?? [])
                          .where(
                            (e) =>
                                category == 'All' ||
                                category == 'Popular' ||
                                e['category'] == category,
                          )
                          .toList();
                  return GridView.builder(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: wide ? 3 : 2,
                      mainAxisExtent: (wide ? 235 : 180) + (typeScale - 1) * 70,
                      crossAxisSpacing: 12,
                      mainAxisSpacing: 12,
                    ),
                    itemCount: items.length,
                    itemBuilder:
                        (_, i) => Card(
                          child: InkWell(
                            onTap: () async {
                              final item = items[i];
                              if (templateLocked(item['id'] as int) &&
                                  !testAccess) {
                                await plans();
                                if (!testAccess || !mounted) return;
                              }
                              await openCatalogArtwork(item as Map);
                            },
                            child: Padding(
                              padding: const EdgeInsets.all(12),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    child: Stack(
                                      fit: StackFit.expand,
                                      alignment: Alignment.center,
                                      children: [
                                        Positioned.fill(
                                          child: Image.asset(
                                            'assets/catalog/cover_${items[i]["id"]}.png',
                                            fit: BoxFit.contain,
                                          ),
                                        ),
                                        if (templateLocked(
                                          items[i]['id'] as int,
                                        ))
                                          Center(
                                            child: Container(
                                              padding: const EdgeInsets.all(10),
                                              decoration: BoxDecoration(
                                                color: Colors.white.withValues(
                                                  alpha: .85,
                                                ),
                                                borderRadius:
                                                    BorderRadius.circular(16),
                                              ),
                                              child: const Icon(
                                                Icons.lock_rounded,
                                                color: Color(0xff9439d7),
                                                size: 28,
                                              ),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                  Text(
                                    items[i]['title'],
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: ink,
                                      fontSize: 16,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  Text(
                                    {
                                          'watercolor': 'Watercolor Paper',
                                          'canvas': 'Canvas',
                                          'smooth': 'Smooth Paper',
                                        }[items[i]['paper']] ??
                                        items[i]['paper'],
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.end,
                                    children: [
                                      Image.asset(
                                        'assets/PayCoin.png',
                                        height: 18,
                                      ),
                                      const SizedBox(width: 4),
                                      const Text('0'),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                  );
                },
              ),
            ),
          ] else
            Expanded(
              child:
                  store == null
                      ? const Center(child: CircularProgressIndicator())
                      : tab == 1
                      ? GridView.extent(
                        maxCrossAxisExtent: 350,
                        childAspectRatio: 1.15,
                        children: [
                          for (final a in store!.gallery)
                            GestureDetector(
                              onLongPress: () => artworkActions(a),
                              onTap: () => openArtwork(a),
                              child: Card(
                                child: Padding(
                                  padding: const EdgeInsets.all(12),
                                  child: Column(
                                    children: [
                                      Expanded(
                                        child: ArtworkThumbnail(artwork: a),
                                      ),
                                      Text(a.title),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                        ],
                      )
                      : tab == 2
                      ? BooksLibrary(
                        store: store!,
                        onUnlock: () async {
                          await plans();
                          return testAccess;
                        },
                      )
                      : const SingleChildScrollView(
                        child: Padding(
                          padding: EdgeInsets.all(20),
                          child: Text(
                            'Make something colorful\n\nStart with a blank canvas, take a photo, or choose a coloring page.\n\nPick a brush to change the material. Smudge mixes colors already on your page. Paper changes your drawing surface.\n\nPinch to zoom. Use two fingers to move and rotate. Your work saves automatically. Open a book to arrange pages and export a printable PDF.',
                            style: TextStyle(color: ink, fontSize: 18),
                          ),
                        ),
                      ),
            ),
        ],
      );
      return Scaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child:
                wide
                    ? Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(width: 150, child: navigation(true)),
                        const SizedBox(width: 20),
                        Expanded(child: body),
                      ],
                    )
                    : Column(
                      children: [
                        Expanded(
                          child:
                              short
                                  ? SingleChildScrollView(
                                    child: SizedBox(
                                      height: 700 * typeScale,
                                      child: body,
                                    ),
                                  )
                                  : body,
                        ),
                        navigation(false),
                      ],
                    ),
          ),
        ),
      );
    },
  );
}

class ArtworkThumbnail extends StatefulWidget {
  final Artwork artwork;
  const ArtworkThumbnail({super.key, required this.artwork});
  @override
  State<ArtworkThumbnail> createState() => _ArtworkThumbnailState();
}

class _ArtworkThumbnailState extends State<ArtworkThumbnail> {
  late Future<Uint8List> image;
  late String signature;
  void refresh() {
    signature = jsonEncode(widget.artwork.toJson());
    image = ExportService.render(
      widget.artwork,
      maxSide: 350,
      lines: widget.artwork.outlineVisible,
    );
  }

  @override
  void initState() {
    super.initState();
    refresh();
  }

  @override
  void didUpdateWidget(covariant ArtworkThumbnail oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (signature != jsonEncode(widget.artwork.toJson())) refresh();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<Uint8List>(
    future: image,
    builder: (_, snapshot) {
      if (snapshot.hasData) {
        return Image.memory(
          snapshot.data!,
          fit: BoxFit.contain,
          gaplessPlayback: true,
        );
      }
      return Icon(
        snapshot.hasError ? Icons.image_not_supported_outlined : Icons.brush,
        size: 36,
        color: ink,
      );
    },
  );
}
