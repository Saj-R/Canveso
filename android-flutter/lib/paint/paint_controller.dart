import 'dart:async';
import 'dart:isolate';
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;
import '../domain/artwork.dart';
import '../domain/regions.dart';
import 'raster_worker.dart';

class PaintFrame {
  final Map<String, ui.Image> layers;
  final List<int> pointCounts;
  PaintFrame(this.layers, this.pointCounts);
  void dispose() {
    for (final image in layers.values) {
      image.dispose();
    }
  }
}

class PaintController extends ChangeNotifier {
  RegionMap? _coverageSource, _coverage;
  Isolate? _worker;
  SendPort? _port;
  Future<void>? _starting;
  bool _disposed = false, _busy = false;
  Map<String, dynamic>? _pending;
  Timer? _timer;
  final Set<Timer> _timeouts = {};
  final Set<ReceivePort> _receivers = {};
  final Map<String, Float64List> _maps = {};
  final Map<String, ui.Image> tips = {};
  PaintFrame? frame;
  String? error;
  String? _configuration;
  String? _labelConfiguration;
  Int32List? _cachedLabels;
  int _revision = 0;
  Future<void> _start() async {
    if (_port != null) return;
    final ready = ReceivePort();
    _worker = await Isolate.spawn(paintWorker, ready.sendPort);
    _port = await ready.first as SendPort;
    if (_disposed) _worker?.kill(priority: Isolate.immediate);
    ready.close();
  }

  Future<Map> _send(Map<String, dynamic> message) async {
    if (_disposed) throw StateError('Paint controller closed');
    final receive = ReceivePort();
    _receivers.add(receive);
    final complete = Completer<Map>();
    final timeout = Timer(const Duration(seconds: 40), () {
      if (!complete.isCompleted) {
        complete.completeError(TimeoutException('Paint worker timeout'));
      }
    });
    _timeouts.add(timeout);
    receive.listen((message) {
      if (!complete.isCompleted) complete.complete(message as Map);
    });
    _port!.send({...message, 'reply': receive.sendPort});
    try {
      return await complete.future;
    } finally {
      timeout.cancel();
      _timeouts.remove(timeout);
      receive.close();
      _receivers.remove(receive);
    }
  }

  Future<Float64List> _map(String path) async {
    // The source catalog references this unavailable grain; native iOS uses its paper fallback too.
    if (path.endsWith('/surface_dryMud.png')) {
      return _map('assets/ArtSetBrushes/surface_paper.png');
    }
    final cached = _maps[path];
    if (cached != null) return cached;
    final bytes = await rootBundle.load(path);
    final values = await compute(decodeMask, bytes.buffer.asUint8List());
    _maps[path] = values;
    if (path.contains('/brushShape_')) {
      final rgba = Uint8List(128 * 128 * 4);
      for (var i = 0; i < values.length; i++) {
        final a = (values[i] * 255).round();
        rgba[i * 4] = a;
        rgba[i * 4 + 1] = a;
        rgba[i * 4 + 2] = a;
        rgba[i * 4 + 3] = a;
      }
      final complete = Completer<ui.Image>();
      ui.decodeImageFromPixels(
        rgba,
        128,
        128,
        ui.PixelFormat.rgba8888,
        complete.complete,
      );
      final image = await complete.future;
      if (_disposed) {
        image.dispose();
      } else {
        tips[path.split('/').last.replaceAll('.png', '')] = image;
      }
    }
    return values;
  }

  Future<void> prepareTip(String? shape) async {
    if (shape != null) {
      await _map('assets/ArtSetBrushes/$shape.png');
    }
  }

  void schedule(Artwork artwork, RegionMap? regions, {bool immediate = false}) {
    _pending = {
      'width': artwork.width,
      'height': artwork.height,
      'paper': artwork.paper,
      'strength': artwork.paperStrength,
      'regions': regions,
      'artwork': artwork,
    };
    if (immediate) {
      _timer?.cancel();
      _timer = null;
      _render();
    } else {
      _timer ??= Timer(const Duration(milliseconds: 16), () {
        _timer = null;
        _render();
      });
    }
  }

  Future<void> _render() async {
    if (_busy || _pending == null || _disposed) return;
    _busy = true;
    final work = _pending!;
    final revision = _revision;
    // Snapshot only when a worker job actually starts, never on every touch event.
    work['strokes'] = [
      for (final stroke in (work['artwork'] as Artwork).strokes)
        {
          ...stroke,
          'points': [
            for (final point in (stroke['points'] as List? ?? []))
              point is List ? List.of(point) : point,
          ],
        },
    ];
    _pending = null;
    try {
      _starting ??= _start();
      await _starting;
      if (_disposed) return;
      final documentW = work['width'] as int, documentH = work['height'] as int;
      // Resolution is bounded independently of print dimensions to keep touch work bounded.
      final width =
              documentW > documentH
                  ? 512
                  : (512 * documentW / documentH).round(),
          height =
              documentH >= documentW
                  ? 512
                  : (512 * documentH / documentW).round();
      final strokes = (work['strokes'] as List).cast<Map<String, dynamic>>();
      final masks = <String, Float64List>{};
      for (final s in strokes) {
        for (final name in [s['sourceShape'], s['sourceSurface']]) {
          if (name is String && name != 'surface_none') {
            masks[name] = await _map('assets/ArtSetBrushes/$name.png');
          }
        }
        s['documentWidth'] = documentW;
      }
      final paper = await _map(
        'assets/ArtSetPapers/paper_${work['paper']}.png',
      );
      Int32List? labels;
      final labelConfiguration = '$width:$height:${identityHashCode(work['regions'])}';
      final source = work['regions'] as RegionMap?;
      if (!identical(source, _coverageSource)) {
        _coverageSource = source;
        _coverage = source?.paintCoverage();
      }
      final regions = _coverage;
      if (regions != null && labelConfiguration != _labelConfiguration) {
        labels = Int32List(width * height);
        for (var y = 0; y < height; y++) {
          for (var x = 0; x < width; x++) {
            labels[y * width + x] =
                regions.labels[(y * regions.height ~/ height) * regions.width +
                    x * regions.width ~/ width];
          }
        }
      }
      if (labelConfiguration != _labelConfiguration) {
        _cachedLabels = labels;
        _labelConfiguration = labelConfiguration;
      }
      labels = _cachedLabels;
      final configuration =
          '$width:$height:${work['paper']}:${work['strength']}:${identityHashCode(work['regions'])}';
      final reset = configuration != _configuration;
      final initialized = await _send({
        'reset': reset,
        'type': 'init',
        'width': width,
        'height': height,
        'paper': paper,
        'strength': work['strength'],
        'masks': masks,
        'labels': labels,
      });
      if (initialized['error'] != null) {
        throw StateError('Paint initialization failed');
      }
      _configuration = configuration;
      final result = await _send({'type': 'replay', 'strokes': strokes});
      if (result['error'] != null) throw StateError('Paint replay failed');
      if (_disposed) return;
      final images = <String, ui.Image>{};
      for (final entry in (result['layers'] as Map).entries) {
        final data =
            (entry.value as TransferableTypedData).materialize().asUint8List();
        final complete = Completer<ui.Image>();
        ui.decodeImageFromPixels(
          data,
          width,
          height,
          ui.PixelFormat.rgba8888,
          complete.complete,
        );
        images[entry.key as String] = await complete.future;
      }
      if (_disposed || revision != _revision) {
        for (final i in images.values) {
          i.dispose();
        }
        return;
      }
      final old = frame;
      frame = PaintFrame(
        images,
        strokes.map((s) => (s['points'] as List).length).toList(),
      );
      error = null;
      notifyListeners();
      // Old frames may still be referenced by the preceding display frame.
      Timer(const Duration(milliseconds: 100), () => old?.dispose());
    } catch (_) {
      if (!_disposed) {
        error = 'Material preview is unavailable. Drawing data remains saved.';
        notifyListeners();
      }
    } finally {
      _busy = false;
      if (_pending != null && !_disposed) _render();
    }
  }

  void invalidate() {
    // Discard any in-flight frame computed before undo or another reset.
    _revision++;
    final old = frame;
    frame = null;
    notifyListeners();
    Timer(const Duration(milliseconds: 100), () => old?.dispose());
  }

  Future<PaintFrame> renderOnce(Artwork artwork, RegionMap? regions) async {
    final done = Completer<PaintFrame>();
    void changed() {
      if (done.isCompleted) return;
      if (error != null) {
        done.completeError(StateError(error!));
      } else if (frame != null) {
        done.complete(frame!);
      }
    }

    addListener(changed);
    schedule(artwork, regions, immediate: true);
    try {
      return await done.future.timeout(const Duration(seconds: 60));
    } finally {
      removeListener(changed);
    }
  }

  @override
  void dispose() {
    _disposed = true;
    for (final tip in tips.values) {
      tip.dispose();
    }
    tips.clear();
    _timer?.cancel();
    _worker?.kill(priority: Isolate.immediate);
    for (final timer in _timeouts) {
      timer.cancel();
    }
    for (final receive in _receivers) {
      receive.close();
    }
    frame?.dispose();
    super.dispose();
  }
}

Float64List decodeMask(Uint8List bytes) {
  final decoded = img.decodeImage(bytes);
  if (decoded == null) throw StateError('Unreadable brush resource');
  final image = img.copyResize(
    decoded,
    width: 128,
    height: 128,
    interpolation: img.Interpolation.linear,
  );
  final values = Float64List(16384);
  for (final p in image) {
    values[p.y * 128 + p.x] = (p.r + p.g + p.b) / 765;
  }
  return values;
}
