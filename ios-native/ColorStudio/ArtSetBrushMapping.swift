import Foundation

/// Resource references from original preset declarations. Mapping the current UI
/// to a named source preset is inferred; selecting its first Contact renderer
/// does not reproduce the original multi-renderer brush or physical simulation.
enum ArtSetBrushMapping {
    struct Entry { let preset: String; let shape: String; let surface: String }
    static func entry(_ material: PaintMaterial, variant: Int) -> Entry {
        let entries: [Entry]
        switch material {
        case .pencil: entries = [
            Entry(preset:"Graphite Pencil", shape:"brushShape_mediumSoft", surface:"surface_paper"),
            Entry(preset:"Mech Pencil", shape:"brushShape_11", surface:"surface_paper"),
            Entry(preset:"Sketching Pencil", shape:"brushShape_maskSoft", surface:"surface_paper"),
            Entry(preset:"Colour Pencil", shape:"brushShape_mediumSoft", surface:"surface_paper"),
            Entry(preset:"Colour Pencil Sharp", shape:"brushShape_longGrad", surface:"surface_paper"),
        ]
        case .crayon: entries = [
            Entry(preset:"Wax Crayon", shape:"brushShape_ellipse", surface:"surface_paper"),
            Entry(preset:"Wax Crayon", shape:"brushShape_ellipse", surface:"surface_paper"),
            Entry(preset:"Wax Crayon", shape:"brushShape_ellipse", surface:"surface_paper"),
        ]
        case .pastel: entries = [
            Entry(preset:"Soft Pastel", shape:"brushShape_bristles", surface:"surface_paper"),
            Entry(preset:"Chalk", shape:"brushShape_bristles4", surface:"surface_paper"),
            Entry(preset:"Big Pastel", shape:"brushShape_bristles", surface:"surface_rough"),
            Entry(preset:"Oil Pastel", shape:"brushShape_maskSoft", surface:"surface_paper"),
            Entry(preset:"Square Pastel", shape:"brushShape_39", surface:"surface_none"),
        ]
        case .watercolor: entries = [
            Entry(preset:"Watercolor Wash", shape:"brushShape_stipple", surface:"surface_none"),
            Entry(preset:"Watercolor", shape:"brushShape_bristles", surface:"surface_paper"),
            Entry(preset:"Watercolor Finer", shape:"brushShape_mediumHard", surface:"surface_none"),
            Entry(preset:"Watercolor High Pigment", shape:"brushShape_mediumHard", surface:"surface_none"),
            Entry(preset:"Watercolor Calligrapher", shape:"brushShape_bristles", surface:"surface_paper"),
            Entry(preset:"Watercolor Wetter", shape:"brushShape_maskSoft", surface:"surface_paper"),
            Entry(preset:"Watercolor Speckled", shape:"brushShape_tearSoft", surface:"surface_none"),
        ]
        case .oil: entries = [
            Entry(preset:"Oil Paint", shape:"brushShape_bristles3", surface:"surface_paper"),
            Entry(preset:"Palette Knife", shape:"brushShape_chisel_soft", surface:"surface_rough"),
            Entry(preset:"Oil Paint Flat", shape:"brushShape_bristles5", surface:"surface_paper"),
            Entry(preset:"Thick Oil", shape:"brushShape_bristles3", surface:"surface_paper"),
            Entry(preset:"Thin Oil", shape:"brushShape_28", surface:"surface_waterColourRough"),
            Entry(preset:"Rich Oil", shape:"brushShape_bristles", surface:"surface_rough"),
            Entry(preset:"Palette Knife Rough", shape:"brushShape_chisel_soft", surface:"surface_rough"),
        ]
        case .acrylic: entries = [
            Entry(preset:"Poster Paint", shape:"brushShape_bristles", surface:"surface_rough"),
            Entry(preset:"Poster Paint", shape:"brushShape_bristles", surface:"surface_rough"),
            Entry(preset:"Poster Paint", shape:"brushShape_bristles", surface:"surface_rough"),
        ]
        case .charcoal: entries = [
            Entry(preset:"Charcoal", shape:"brushShape_10", surface:"surface_paper"),
            Entry(preset:"Soft Charcoal", shape:"brushShape_14", surface:"surface_paper"),
            Entry(preset:"Charcoal Smooth", shape:"brushShape_10", surface:"surface_paper"),
        ]
        case .chalk: entries = [
            Entry(preset:"Chalk Softer", shape:"brushShape_bristles4", surface:"surface_paper"),
            Entry(preset:"Chalk Stick", shape:"brushShape_bristles", surface:"surface_paper"),
            Entry(preset:"Chalk", shape:"brushShape_bristles4", surface:"surface_paper"),
        ]
        case .gouache: entries = [
            Entry(preset:"Gouache", shape:"brushShape_mediumHard", surface:"surface_none"),
            Entry(preset:"Poster Paint", shape:"brushShape_bristles", surface:"surface_rough"),
            Entry(preset:"Gouache", shape:"brushShape_mediumHard", surface:"surface_none"),
        ]
        case .marker: entries = [
            Entry(preset:"Marker Pen Round", shape:"brushShape_maskSoft", surface:"surface_paper"),
            Entry(preset:"Felt Marker", shape:"brushShape_chisel_soft", surface:"surface_tree"),
            Entry(preset:"Brush Marker", shape:"brushShape_stipple", surface:"surface_tree"),
        ]
        case .ink: entries = [
            Entry(preset:"Fountain Pen", shape:"brushShape_maskSoft", surface:"surface_paper"),
            Entry(preset:"India Ink", shape:"brushShape_flower", surface:"surface_none"),
            Entry(preset:"Sumi-e", shape:"brushShape_11", surface:"surface_none"),
        ]
        case .spray: entries = [
            Entry(preset:"Spray", shape:"brushShape_soft", surface:"surface_none"),
            Entry(preset:"Spray", shape:"brushShape_soft", surface:"surface_none"),
            Entry(preset:"Dot Spray", shape:"brushShape_bristles5", surface:"surface_none"),
        ]
        case .sponge: entries = [
            Entry(preset:"Sponge", shape:"brushShape_stipple", surface:"surface_paper"),
            Entry(preset:"Sponge Paint", shape:"brushShape_stipple", surface:"surface_none"),
            Entry(preset:"Stamp Sponge", shape:"brushShape_bristles", surface:"surface_none"),
        ]
        }
        return entries[max(0,min(entries.count-1,variant))]
    }
}
