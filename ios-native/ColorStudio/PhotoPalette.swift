import Foundation

struct PhotoColor: Codable, Hashable {
    var red: UInt8
    var green: UInt8
    var blue: UInt8
    var hex: String { String(format: "#%02X%02X%02X", Int(red), Int(green), Int(blue)) }
}
/// Deterministic, frequency-weighted median-cut palette. Inputs are straight sRGB RGB samples.
enum PhotoPalette {
    static func extract(_ pixels: [PhotoColor], maximumColors: Int) -> [PhotoColor] {
        guard !pixels.isEmpty, maximumColors > 0 else { return [] }
        struct Sample { var color: PhotoColor; var weight: Int }
        let histogram = pixels.reduce(into: [PhotoColor: Int]()) { $0[$1, default: 0] += 1 }
        func channel(_ s: Sample, _ axis: Int) -> Int {
            switch axis { case 0: Int(s.color.red); case 1: Int(s.color.green); default: Int(s.color.blue) }
        }
        func extent(_ box: [Sample]) -> (Int, Int) {
            var best = (axis: 0, range: -1)
            for axis in 0..<3 {
                let values = box.map { channel($0, axis) }
                let range = (values.max() ?? 0) - (values.min() ?? 0)
                if range > best.range { best = (axis, range) }
            }
            return (best.axis, best.range)
        }
        var boxes = [histogram.map { Sample(color: $0.key, weight: $0.value) }.sorted { $0.color.hex < $1.color.hex }]
        while boxes.count < min(maximumColors, 32) {
            let candidates = boxes.indices.filter { boxes[$0].count > 1 }
            guard let index = candidates.max(by: {
                extent(boxes[$0]).1 * boxes[$0].reduce(0) { $0 + $1.weight } < extent(boxes[$1]).1 * boxes[$1].reduce(0) { $0 + $1.weight }
            }) else { break }
            let box = boxes.remove(at: index); let axis = extent(box).0
            let sorted = box.sorted { channel($0, axis) == channel($1, axis) ? $0.color.hex < $1.color.hex : channel($0, axis) < channel($1, axis) }
            let half = sorted.reduce(0) { $0 + $1.weight } / 2
            var sum = 0; var split = 1
            for i in 0..<(sorted.count - 1) {
                sum += sorted[i].weight; split = i + 1
                if sum >= half { break }
            }
            boxes.append(Array(sorted[..<split])); boxes.append(Array(sorted[split...]))
        }
        return boxes.sorted { $0.reduce(0) { $0 + $1.weight } > $1.reduce(0) { $0 + $1.weight } }.map { box in
            let total = box.reduce(0) { $0 + $1.weight }
            func average(_ axis: Int) -> UInt8 { UInt8(box.reduce(0) { $0 + channel($1, axis) * $1.weight } / total) }
            return PhotoColor(red: average(0), green: average(1), blue: average(2))
        }
    }
}
#if canImport(UIKit)
import UIKit
import SwiftUI
extension PhotoColor {
    var color: Color { Color(red: Double(red) / 255, green: Double(green) / 255, blue: Double(blue) / 255) }
}
extension PhotoPalette {
    static func fromImageData(_ data: Data, maximumColors: Int = 8) -> [PhotoColor] {
        guard let source = UIImage(data: data)?.cgImage else { return [] }
        let longest = 96.0
        let ratio = min(longest / Double(source.width), longest / Double(source.height), 1)
        let width = max(1, Int(Double(source.width) * ratio)), height = max(1, Int(Double(source.height) * ratio))
        var rgba = [UInt8](repeating: 0, count: width * height * 4)
        let rendered = rgba.withUnsafeMutableBytes { buffer -> Bool in
            guard let space = CGColorSpace(name: CGColorSpace.sRGB), let context = CGContext(data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue) else { return false }
            context.interpolationQuality = .medium
            context.draw(source, in: CGRect(x: 0, y: 0, width: width, height: height)); return true
        }
        guard rendered else { return [] }
        var pixels: [PhotoColor] = []
        for i in stride(from: 0, to: rgba.count, by: 4) {
            let alpha = Int(rgba[i + 3]); guard alpha >= 128 else { continue }
            func straight(_ offset: Int) -> UInt8 { UInt8(min(255, Int(rgba[i + offset]) * 255 / alpha)) }
            pixels.append(PhotoColor(red: straight(0), green: straight(1), blue: straight(2)))
        }
        return extract(pixels, maximumColors: maximumColors)
    }
}
#endif
