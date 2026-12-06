class CanvasSize {
  final String name;
  final int width, height;
  const CanvasSize(this.name, this.width, this.height);
  CanvasSize get rotated => CanvasSize('$name Landscape', height, width);
}

const canvasSizes = [
  CanvasSize('A4 Portrait', 1132, 1600),
  CanvasSize('A4 Landscape', 1600, 1132),
  CanvasSize('Square', 1600, 1600),
  CanvasSize('Instagram Post', 1080, 1350),
  CanvasSize('Story', 1080, 1920),
  CanvasSize('US Letter', 1236, 1600),
  CanvasSize('US Letter Landscape', 1600, 1236),
  CanvasSize('A5', 1132, 1600),
  CanvasSize('Postcard', 1600, 1067),
];
