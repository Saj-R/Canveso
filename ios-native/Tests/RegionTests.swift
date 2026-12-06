import Foundation
@main struct RegionTests {
 static func main() throws {
  func check(_ ok: Bool,_ label:String){ guard ok else { fatalError(label) }; print("PASS: \(label)") }
  let divided = RegionBuilder.components(colors:[0,0,-1,1,1,0,0,-1,1,1],width:5,height:2)
  check(divided.regions.count == 2,"Barrier separates fill regions")
  check(divided.regions.map(\.area) == [4,4],"Region area excludes outline pixels")
  check(divided.region(atX:2,y:0) == nil,"Outline cannot be filled")
  check(divided.region(atX:5,y:0) == nil && divided.region(atX:-1,y:0) == nil,"Out-of-bounds touches ignored")
  let diagonal = RegionBuilder.components(colors:[0,-1,-1,0],width:2,height:2)
  check(diagonal.regions.count == 2,"Diagonal contact does not leak fill")
  let concave = RegionBuilder.components(colors:[0,0,0,0,-1,-1,0,0,0],width:3,height:3)
  check(concave.regions.allSatisfy { concave.labels[$0.anchorY*3+$0.anchorX] == $0.id },"Number anchors stay inside concave regions")
  let noisy = [0,0,0,0,1,0,0,0,0]
  check(RegionBuilder.simplify(noisy,width:3,height:3,passes:1,minimumArea:2) == Array(repeating:0,count:9),"Easy simplification removes isolated detail")
  check(RegionBuilder.components(colors:[0],width:2,height:2).labels.isEmpty,"Malformed dimensions rejected")
  let decoded = try JSONDecoder().decode(RegionMap.self,from:JSONEncoder().encode(divided))
  check(decoded == divided,"Regions survive save and reopen")
 }
}
