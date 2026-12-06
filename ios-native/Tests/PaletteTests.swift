import Foundation
@main struct PaletteTests {
    static func main() {
        let red = PhotoColor(red: 255, green: 0, blue: 0)
        let blue = PhotoColor(red: 0, green: 0, blue: 255)
        precondition(PhotoPalette.extract([], maximumColors: 5).isEmpty)
        precondition(PhotoPalette.extract([red], maximumColors: 0).isEmpty)
        precondition(PhotoPalette.extract(Array(repeating: red, count: 50), maximumColors: 8) == [red])
        precondition(Set(PhotoPalette.extract([red, blue], maximumColors: 8)) == Set([red, blue]))
        let weighted = PhotoPalette.extract([red, red, red, blue], maximumColors: 1)[0]
        precondition(weighted.red == 191 && weighted.blue == 63)
        let pixels = (0..<200).map { PhotoColor(red: UInt8($0), green: UInt8(255 - $0), blue: UInt8($0 / 2)) }
        let first = PhotoPalette.extract(pixels, maximumColors: 8)
        precondition(first.count == 8)
        precondition(first == PhotoPalette.extract(Array(pixels.reversed()), maximumColors: 8))
        let encoded = try! JSONEncoder().encode(first)
        precondition(try! JSONDecoder().decode([PhotoColor].self, from: encoded) == first)
        print("PASS: empty input, zero limit, solid color, distinct colors, weighted average, bounded palette, deterministic output, persistence round-trip")
    }
}
