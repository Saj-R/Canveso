import UIKit

enum StudioTemplates {
    static func garden() -> Data {
        let f = UIGraphicsImageRendererFormat(); f.scale = 1
        return UIGraphicsImageRenderer(size:ArtworkRenderer.size,format:f).image { out in
            UIColor.white.setFill(); out.fill(ArtworkRenderer.rect)
            UIColor.black.setStroke()
            func ellipse(_ rect:CGRect) { let path = UIBezierPath(ovalIn:rect); path.lineWidth = 6; path.stroke() }
            func line(_ a:CGPoint,_ b:CGPoint) { let p = UIBezierPath(); p.move(to:a);p.addLine(to:b);p.lineWidth=6;p.stroke() }
            ellipse(CGRect(x:880,y:90,width:180,height:180))
            for (x,y,r) in [(340.0,540.0,90.0),(830,760,100),(510,1090,70)] {
                line(CGPoint(x:x,y:y+r),CGPoint(x:x,y:1460))
                for i in 0..<6 { let angle=Double(i)*Double.pi/3; ellipse(CGRect(x:x+cos(angle)*r-r*0.65,y:y+sin(angle)*r-r*0.65,width:r*1.3,height:r*1.3)) }
                UIColor.white.setFill(); let center=UIBezierPath(ovalIn:CGRect(x:x-r*0.5,y:y-r*0.5,width:r,height:r));center.fill();center.lineWidth=6;center.stroke()
                ellipse(CGRect(x:x,y:y+r*2,width:140,height:65))
            }
            let ground = UIBezierPath(); ground.move(to:CGPoint(x:80,y:1460));ground.addCurve(to:CGPoint(x:1120,y:1460),controlPoint1:CGPoint(x:450,y:1400),controlPoint2:CGPoint(x:750,y:1510));ground.lineWidth=6;ground.stroke()
        }.pngData()!
    }
}
