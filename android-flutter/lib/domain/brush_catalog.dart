// Ported from the authoritative iOS PaintModels.swift.
class BrushFamily {
  final String id;
  final List<String> variants;
  const BrushFamily(this.id, this.variants);
}

const brushFamilies = <BrushFamily>[
  BrushFamily("pencil", [
    "Soft Graphite",
    "Fine Point",
    "Broad Shade",
    "Colour Pencil",
    "Sharp Colour Pencil",
  ]),
  BrushFamily("crayon", ["Wax Stick", "Soft Wax", "Wide Crayon"]),
  BrushFamily("pastel", [
    "Soft Pastel",
    "Chalk",
    "Broad Pastel",
    "Oil Pastel",
    "Square Pastel",
  ]),
  BrushFamily("watercolor", [
    "Round Wash",
    "Dry Brush",
    "Fine Detail",
    "High Pigment",
    "Calligraphy Wash",
    "Flowing Wash",
    "Speckled Wash",
  ]),
  BrushFamily("oil", [
    "Round Bristle",
    "Palette Knife",
    "Fine Bristle",
    "Thick Oil",
    "Thin Oil",
    "Rich Oil",
    "Rough Knife",
  ]),
  BrushFamily("acrylic", ["Flat Brush", "Dry Acrylic", "Detail Brush"]),
  BrushFamily("charcoal", [
    "Vine Charcoal",
    "Compressed Charcoal",
    "Charcoal Edge",
  ]),
  BrushFamily("chalk", ["Soft Chalk", "Chalk Edge", "Broad Chalk"]),
  BrushFamily("gouache", ["Opaque Round", "Flat Gouache", "Dry Gouache"]),
  BrushFamily("marker", ["Round Marker", "Chisel Marker", "Fine Marker"]),
  BrushFamily("ink", ["Dip Pen", "Calligraphy Pen", "Ink Brush"]),
  BrushFamily("spray", ["Soft Airbrush", "Fine Mist", "Speckled Spray"]),
  BrushFamily("sponge", ["Soft Sponge", "Stipple Sponge", "Coarse Sponge"]),
];
