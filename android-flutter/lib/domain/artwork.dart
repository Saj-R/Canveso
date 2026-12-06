import 'dart:convert';
import 'dart:io';
import 'dart:math';

/// Stable document identity follows StudioStore.swift. Viewing a template is
/// transient; conversions are retained immediately, and edited templates resume.
class SavedPalette {
  final String id, name;
  final List<int> colors;
  SavedPalette({
    required this.id,
    required this.name,
    required List<int> colors,
  }) : colors = List.unmodifiable(colors);
  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'colors': colors};
  factory SavedPalette.fromJson(Map<String, dynamic> json) => SavedPalette(
    id: json['id'] as String,
    name: json['name'] as String,
    colors: (json['colors'] as List).cast<int>(),
  );
}

class PaintLayer {
  final String id;
  String name;
  bool visible, locked;
  double opacity;
  PaintLayer({
    required this.id,
    required this.name,
    this.visible = true,
    this.locked = false,
    this.opacity = 1,
  });
  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'visible': visible,
    'locked': locked,
    'opacity': opacity,
  };
  factory PaintLayer.fromJson(Map<String, dynamic> j) => PaintLayer(
    id: j['id'] as String,
    name: j['name'] as String,
    visible: j['visible'] as bool? ?? true,
    locked: j['locked'] as bool? ?? false,
    opacity: (j['opacity'] as num? ?? 1).toDouble(),
  );
}

class Artwork {
  final String id;
  final int? templateId;
  String title;
  String? outlinePath, referencePath;
  List<int> palette;
  bool stayInside, numbers, homeTemplate;
  Map<String, int> fills;
  final List<PaintLayer> layers;
  String selectedLayerId;
  bool outlineVisible, referenceVisible;
  String paper;
  double paperStrength;
  PaintLayer get selectedLayer => layers.firstWhere(
    (l) => l.id == selectedLayerId,
    orElse: () => layers.first,
  );
  PaintLayer addLayer() {
    final l = PaintLayer(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      name: 'Layer ${layers.length + 1}',
    );
    layers.add(l);
    selectedLayerId = l.id;
    return l;
  }

  bool deleteLayer(String id) {
    if (layers.length <= 1) return false;
    layers.removeWhere((l) => l.id == id);
    strokes.removeWhere((s) => (s['layerId'] ?? 'base') == id);
    if (selectedLayerId == id) selectedLayerId = layers.last.id;
    return true;
  }

  void reorderLayer(int from, int to) {
    if (to > from) to--;
    final l = layers.removeAt(from);
    layers.insert(to, l);
  }

  bool isDraft;
  int width, height;
  final List<Map<String, dynamic>> strokes;
  Artwork({
    required this.id,
    required this.title,
    this.templateId,
    this.outlinePath,
    this.referencePath,
    this.stayInside = true,
    this.numbers = false,
    this.homeTemplate = true,
    List<int>? palette,
    Map<String, int>? fills,
    this.isDraft = true,
    this.selectedLayerId = 'base',
    this.outlineVisible = true,
    this.referenceVisible = false,
    this.paper = 'normal',
    this.paperStrength = .5,
    List<PaintLayer>? layers,
    this.width = 1600,
    this.height = 1600,
    List<Map<String, dynamic>>? strokes,
  }) : strokes = strokes ?? [],
       layers = layers ?? [PaintLayer(id: 'base', name: 'My Colors')],
       palette =
           palette ??
           [
             0xfff44336,
             0xffff9800,
             0xffffeb3b,
             0xff4caf50,
             0xff2196f3,
             0xff9c27b0,
             0xff795548,
           ],
       fills = fills ?? {};
  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'outlinePath': outlinePath,
    'referencePath': referencePath,
    'referenceVisible': referenceVisible,
    'palette': palette,
    'stayInside': stayInside,
    'numbers': numbers,
    'homeTemplate': homeTemplate,
    'fills': fills,
    'templateId': templateId,
    'isDraft': isDraft,
    'width': width,
    'height': height,
    'strokes': strokes,
    'layers': layers.map((l) => l.toJson()).toList(),
    'selectedLayerId': selectedLayerId,
    'outlineVisible': outlineVisible,
    'paper': paper,
    'paperStrength': paperStrength,
  };
  factory Artwork.fromJson(Map<String, dynamic> j) => Artwork(
    outlinePath: j['outlinePath'] as String?,
    referencePath: j['referencePath'] as String?,
    referenceVisible: j['referenceVisible'] as bool? ?? false,
    palette: (j['palette'] as List?)?.cast<int>(),
    stayInside: j['stayInside'] as bool? ?? true,
    numbers: j['numbers'] as bool? ?? false,
    homeTemplate: j['homeTemplate'] as bool? ?? true,
    fills: (j['fills'] as Map?)?.map(
      (k, v) => MapEntry(k.toString(), v as int),
    ),
    selectedLayerId: j['selectedLayerId'] as String? ?? 'base',
    outlineVisible: j['outlineVisible'] as bool? ?? true,
    paper: j['paper'] as String? ?? 'normal',
    paperStrength: (j['paperStrength'] as num? ?? .5).toDouble(),
    layers:
        (j['layers'] as List?)
            ?.map(
              (v) => PaintLayer.fromJson(Map<String, dynamic>.from(v as Map)),
            )
            .toList(),
    id: j['id'] as String,
    title: j['title'] as String,
    templateId: j['templateId'] as int?,
    isDraft: j['isDraft'] as bool? ?? false,
    width: j['width'] as int,
    height: j['height'] as int,
    strokes:
        (j['strokes'] as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList(),
  );
}

class ColoringBook {
  final String id;
  String title;
  List<String> pages;
  int? templateId;
  String? coverId;
  ColoringBook({
    required this.id,
    required this.title,
    List<String>? pages,
    this.templateId,
    this.coverId,
  }) : pages = pages ?? [];
  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'pages': pages,
    'templateId': templateId,
    'coverId': coverId,
  };
  factory ColoringBook.fromJson(Map<String, dynamic> j) => ColoringBook(
    id: j['id'] as String,
    title: j['title'] as String,
    pages: (j['pages'] as List).cast<String>(),
    templateId: j['templateId'] as int?,
    coverId: j['coverId'] as String?,
  );
}

class ArtworkStore {
  final Directory directory;
  final Map<String, Artwork> documents = {};
  final Map<String, ColoringBook> books = {};
  final List<SavedPalette> palettes = [];
  Map<String, dynamic> preferences = {
    'fingerDrawing': true,
    'stayInside': true,
    'difficulty': 2,
  };
  Future<void> _writes = Future.value();
  ArtworkStore(this.directory);
  static final _random = Random.secure();
  static String newId() =>
      '${DateTime.now().microsecondsSinceEpoch}-${_random.nextInt(0x7fffffff)}';
  List<Artwork> get gallery =>
      documents.values.where((a) => !a.isDraft).toList().reversed.toList();
  Artwork openTemplate(int id, String title, {bool detailed = false}) =>
      documents.values
          .where((a) => a.templateId == id && a.homeTemplate)
          .firstOrNull ??
      Artwork(
        id: newId(),
        title: title,
        templateId: id,
        paper:
            [0, 4, 7, 9, 11].contains(id)
                ? 'waterColourRough'
                : [1, 5, 8].contains(id)
                ? 'canvas'
                : 'normal',
        height: detailed ? 1132 : 1600,
        stayInside: preferences['stayInside'] as bool? ?? true,
      );
  Future<void> load() async {
    final file = File('${directory.path}/library.json');
    if (!await file.exists()) return;
    dynamic json;
    try {
      json = jsonDecode(await file.readAsString());
    } on FormatException {
      final backup = File('${directory.path}/library.backup.json');
      if (!await backup.exists()) rethrow;
      json = jsonDecode(await backup.readAsString());
    }
    final list = json is List ? json : (json['artworks'] as List? ?? []);
    documents.clear();
    for (final value in list) {
      final a = Artwork.fromJson(Map<String, dynamic>.from(value as Map));
      documents[a.id] = a;
    }
    if (json is Map) {
      books.clear();
      for (final value in json['books'] as List? ?? []) {
        final b = ColoringBook.fromJson(
          Map<String, dynamic>.from(value as Map),
        );
        books[b.id] = b;
      }
      palettes
        ..clear()
        ..addAll(
          (json['palettes'] as List? ?? []).map(
            (p) => SavedPalette.fromJson(Map<String, dynamic>.from(p as Map)),
          ),
        );
      preferences = {
        ...preferences,
        ...Map<String, dynamic>.from(json['preferences'] as Map? ?? {}),
      };
    }
  }

  Future<void> savePalette(String name, List<int> colors) async {
    if (colors.isEmpty) return;
    palettes.add(
      SavedPalette(
        id: newId(),
        name: name.trim().isEmpty ? 'My Colors' : name.trim(),
        colors: colors,
      ),
    );
    await save();
  }

  Future<void> deletePalette(String id) async {
    palettes.removeWhere((p) => p.id == id);
    await save();
  }

  Future<void> flush() => _writes;
  Future<void> save() {
    final snapshot = jsonEncode({
      'version': 2,
      'artworks': documents.values.map((a) => a.toJson()).toList(),
      'books': books.values.map((b) => b.toJson()).toList(),
      'preferences': preferences,
      'palettes': palettes.map((p) => p.toJson()).toList(),
    });
    final next = _writes.catchError((Object _) {}).then((_) async {
      await directory.create(recursive: true);
      final target = File('${directory.path}/library.json'),
          temp = File('${directory.path}/library.json.tmp');
      await temp.writeAsString(snapshot, flush: true);
      if (await target.exists()) {
        await target.copy('${directory.path}/library.backup.json');
      }
      await temp.rename(target.path);
    });
    _writes = next;
    return next;
  }

  Future<void> retain(Artwork a) {
    a.isDraft = false;
    documents[a.id] = a;
    return save();
  }

  Future<void> deleteArtwork(String id) {
    documents.remove(id);
    for (final b in books.values) {
      b.pages.removeWhere((p) => p == id);
      if (b.coverId == id) b.coverId = null;
    }
    return save();
  }

  Future<Artwork> duplicate(Artwork source) async {
    final j = source.toJson();
    j['id'] = newId();
    j['title'] = '${source.title} Copy';
    j['homeTemplate'] = false;
    j['isDraft'] = false;
    final a = Artwork.fromJson(
      jsonDecode(jsonEncode(j)) as Map<String, dynamic>,
    );
    await retain(a);
    return a;
  }

  Future<ColoringBook> createBook(String title) async {
    final b = ColoringBook(id: newId(), title: title);
    books[b.id] = b;
    await save();
    return b;
  }

  Future<void> deleteBook(String id) {
    books.remove(id);
    return save();
  }

  Future<ColoringBook> duplicateBook(ColoringBook source) async {
    final b = await createBook('${source.title} Copy');
    for (final id in source.pages) {
      final a = documents[id];
      if (a != null) {
        b.pages.add((await duplicate(a)).id);
      }
    }
    await save();
    return b;
  }
}
