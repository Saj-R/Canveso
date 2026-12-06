import Foundation

struct ColoringRegion: Codable, Identifiable, Hashable {
    var id: Int
    var colorIndex: Int
    var anchorX: Int
    var anchorY: Int
    var area: Int
}
struct RegionMap: Codable, Hashable {
    var width: Int
    var height: Int
    var labels: [Int]
    var regions: [ColoringRegion]
    /// Rendering ownership extends into the ink barrier, never into another
    /// region's interior. The original labels remain the immutable hit-test map.
    func paintCoverage() -> RegionMap {
        guard width>0,height>0,labels.count==width*height else {return self}
        var owned=labels, queue=[Int]();queue.reserveCapacity(labels.count/4)
        for p in labels.indices where labels[p]>=0 {
            let x=p%width,y=p/width
            if (x>0 && labels[p-1]<0) || (x+1<width && labels[p+1]<0) || (y>0 && labels[p-width]<0) || (y+1<height && labels[p+width]<0) {queue.append(p)}
        }
        var head=0
        while head<queue.count {
            let p=queue[head];head+=1;let x=p%width,y=p/width
            for n in [x>0 ? p-1:-1,x+1<width ? p+1:-1,y>0 ? p-width:-1,y+1<height ? p+width:-1] where n>=0 && owned[n]<0 {
                owned[n]=owned[p];queue.append(n)
            }
        }
        return RegionMap(width:width,height:height,labels:owned,regions:regions)
    }
    func region(atX x: Int, y: Int) -> Int? {
        guard x >= 0, y >= 0, x < width, y < height, labels.count == width * height else { return nil }
        let value = labels[y * width + x]; return value >= 0 ? value : nil
    }
}
enum RegionBuilder {
    /// Seal one-pixel breaks in imported outline barriers without changing the
    /// displayed guide. Used only by photo AI region masks.
    static func closeOutlineGaps(_ colors:[Int],width:Int,height:Int)->[Int] {
        guard colors.count==width*height,width>2,height>2 else {return colors}
        var expanded=[Bool](repeating:false,count:colors.count)
        for y in 0..<height {for x in 0..<width {
            var ink=false
            for yy in max(0,y-1)...min(height-1,y+1) {for xx in max(0,x-1)...min(width-1,x+1) where colors[yy*width+xx]<0 {ink=true}}
            expanded[y*width+x]=ink
        }}
        var result=colors
        for y in 1..<(height-1) {for x in 1..<(width-1) {
            var ink=true
            for yy in y-1...y+1 {for xx in x-1...x+1 where !expanded[yy*width+xx] {ink=false}}
            if ink {result[y*width+x] = -1}
        }}
        return result
    }

    /// Four-connected components; anchors maximize distance to the component boundary.
    static func components(colors: [Int], width: Int, height: Int) -> RegionMap {
        guard width > 0, height > 0, colors.count == width * height else { return RegionMap(width: 0, height: 0, labels: [], regions: []) }
        var labels = [Int](repeating: -1, count: colors.count)
        var regions: [ColoringRegion] = []
        func neighbors(_ p: Int) -> [Int] {
            let x = p % width, y = p / width
            return [(x > 0 ? p - 1 : -1), (x + 1 < width ? p + 1 : -1), (y > 0 ? p - width : -1), (y + 1 < height ? p + width : -1)].filter { $0 >= 0 }
        }
        for seed in colors.indices where labels[seed] == -1 && colors[seed] >= 0 {
            let id = regions.count; let color = colors[seed]
            var queue = [seed]; var head = 0; labels[seed] = id
            while head < queue.count {
                let p = queue[head]; head += 1
                for n in neighbors(p) where labels[n] == -1 && colors[n] == color { labels[n] = id; queue.append(n) }
            }
            // Interior anchor (not centroid, which can lie outside concave shapes).
            var distances: [Int: Int] = [:]; var frontier: [Int] = []
            for p in queue {
                if p % width == 0 || p % width == width - 1 || p / width == 0 || p / width == height - 1 || neighbors(p).contains(where: { labels[$0] != id }) {
                    distances[p] = 0; frontier.append(p)
                }
            }
            var cursor = 0; var anchor = seed
            while cursor < frontier.count {
                let p = frontier[cursor]; cursor += 1; anchor = p
                for n in neighbors(p) where labels[n] == id && distances[n] == nil {
                    distances[n] = (distances[p] ?? 0) + 1; frontier.append(n)
                }
            }
            regions.append(ColoringRegion(id: id, colorIndex: color, anchorX: anchor % width, anchorY: anchor / width, area: queue.count))
        }
        return RegionMap(width: width, height: height, labels: labels, regions: regions)
    }
    static func simplify(_ input: [Int], width: Int, height: Int, passes: Int, minimumArea: Int) -> [Int] {
        guard input.count == width * height, width > 0, height > 0 else { return [] }
        var colors = input
        for _ in 0..<max(0, passes) {
            var next = colors
            for y in 0..<height { for x in 0..<width {
                var votes: [Int: Int] = [:]
                for yy in max(0, y-1)...min(height-1, y+1) { for xx in max(0, x-1)...min(width-1, x+1) { votes[colors[yy*width+xx], default: 0] += 1 } }
                next[y*width+x] = votes.keys.sorted().max { a,b in votes[a]! == votes[b]! ? a > b : votes[a]! < votes[b]! } ?? colors[y*width+x]
            } }
            colors = next
        }
        // Merge small components into their most adjacent color, repeating for stability.
        for _ in 0..<3 {
            let map = components(colors: colors, width: width, height: height)
            let small = Set(map.regions.filter { $0.area < minimumArea }.map(\.id))
            if small.isEmpty { break }
            var votes: [Int: [Int: Int]] = [:]
            for p in colors.indices where small.contains(map.labels[p]) {
                let x = p % width, y = p / width
                let ns = [x > 0 ? p-1 : -1, x+1 < width ? p+1 : -1, y > 0 ? p-width : -1, y+1 < height ? p+width : -1]
                for n in ns where n >= 0 && map.labels[n] != map.labels[p] { votes[map.labels[p], default: [:]][colors[n], default: 0] += 1 }
            }
            var replacements: [Int: Int] = [:]
            for id in small {
                if let v = votes[id], let winner = v.keys.sorted().max(by: { v[$0]! == v[$1]! ? $0 > $1 : v[$0]! < v[$1]! }) { replacements[id] = winner }
            }
            for p in colors.indices { if let c = replacements[map.labels[p]] { colors[p] = c } }
        }
        return colors
    }
}
