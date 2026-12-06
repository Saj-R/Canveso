import Foundation
import CoreGraphics

/// Layer-local pigment mass and relief. Two canvas pixels per simulation cell.
/// Uses explicit mass transport during a stroke; it is not the Art Set renderer.
final class NaturalMediaSurface {
    let width:Int, height:Int
    // Log reflectance mixes pigment subtractively (yellow + blue shifts green).
    // These three channels are absorption coefficients, not display RGB.
    private var red:[Float]
    private var green:[Float]
    private var blue:[Float]
    private var mass:[Float]
    private var opticalDepth:[Float]
    private var oilMass:[Float]
    private var relief:[Float]
    private var wet:[Float]
    private var absorbency:[Float]
    private var clock:[Double]
    init(size:CGSize = CGSize(width:1200,height:1600)) {
        width=max(1,Int(size.width)/2);height=max(1,Int(size.height)/2)
        let count=width*height
        red=Array(repeating:0,count:count);green=red;blue=red;mass=red;opticalDepth=red;oilMass=red;relief=red;wet=red
        absorbency=Array(repeating:0.5,count:count);clock=Array(repeating:0,count:count)
    }
    private var carried: (Float,Float,Float)?
    private var previous: CGPoint?
    private var strokeLength=0.0
    private var strokeSeed=0.0
    private var changed=CGRect.null
    private var settlingRow=0
    // This is the active coloring region, not an output-only clip. Hidden pigment
    // must never be deposited outside a region and appear on a later stroke.
    var constraint: [UInt8]?
    private func absorption(_ value:Float)->Float { -log(max(0.003,min(1,value))) }
    private func allowed(_ i:Int)->Bool { constraint == nil || constraint![i] != 0 }

    /// Rehydrate flattened pigment after opening a layer or using a raster tool.
    /// The bitmap contains paint only, so paper and outline cannot contaminate mixing.
    /// Moisture and relief cannot be recovered from a PNG; imported paint starts dry.
    func seed(rgba:UnsafePointer<UInt8>,bytesPerRow:Int) {
        for y in 0..<height { for x in 0..<width {
            let p=y*2*bytesPerRow+x*8, q=p+bytesPerRow
            let a=Float(Int(rgba[p+3])+Int(rgba[p+7])+Int(rgba[q+3])+Int(rgba[q+7]))/1020
            guard a>0 else {continue}
            let i=y*width+x, scale=1020*a
            red[i]=absorption(Float(Int(rgba[p])+Int(rgba[p+4])+Int(rgba[q])+Int(rgba[q+4]))/scale)
            green[i]=absorption(Float(Int(rgba[p+1])+Int(rgba[p+5])+Int(rgba[q+1])+Int(rgba[q+5]))/scale)
            blue[i]=absorption(Float(Int(rgba[p+2])+Int(rgba[p+6])+Int(rgba[q+2])+Int(rgba[q+6]))/scale)
            opticalDepth[i] = -log(max(0.00001,1-a))
            // A fully opaque PNG has infinite optical density, not infinite paint
            // thickness. Bound the recoverable surface film independently of alpha.
            mass[i]=min(1.2,opticalDepth[i]/1.4)
        }}
    }
    func beginStroke() { carried=nil; previous=nil; strokeLength=0; strokeSeed+=17.31; changed = .null;settlingRow=0 }
    // Smooth, non-periodic variation; no sine-wave combs in the paint relief.
    private func noise(_ x:Double,_ y:Double)->Float {
        func hash(_ x:Int,_ y:Int)->Float {
            var h=UInt32(truncatingIfNeeded:x) &* 374761393 &+ UInt32(truncatingIfNeeded:y) &* 668265263
            h=(h ^ (h >> 13)) &* 1274126177
            return Float(h ^ (h >> 16))/Float(UInt32.max)
        }
        let ix=Int(floor(x)),iy=Int(floor(y))
        let fx=Float(x-Double(ix)),fy=Float(y-Double(iy))
        let a=fx*fx*(3-2*fx),b=fy*fy*(3-2*fy)
        return (hash(ix,iy)*(1-a)+hash(ix+1,iy)*a)*(1-b)+(hash(ix,iy+1)*(1-a)+hash(ix+1,iy+1)*a)*b
    }
    func dab(x:Double,y:Double,radius:Double,angle:Double,r:Float,g:Float,b:Float,load:Float,water:Float,pressure:Float,oil:Bool,knife:Bool,time:Double,grain:(Double,Double)->Float,shape:((Double,Double)->Float)? = nil) -> (CGImage,CGRect)? {
        guard load>0 else {return nil}
        let r=absorption(r),g=absorption(g),b=absorption(b)
        let reach=max(radius*1.65,radius+8)
        let x0=max(0,Int((x-reach)/2)),x1=min(width-1,Int((x+reach)/2))
        let y0=max(0,Int((y-reach)/2)),y1=min(height-1,Int((y+reach)/2))
        guard x1>x0,y1>y0 else { return nil }
        changed=changed.union(CGRect(x:x0*2,y:y0*2,width:(x1-x0+1)*2,height:(y1-y0+1)*2))
        let ca=cos(angle),sa=sin(angle)
        // A brush picks up wet pigment and carries it beyond the overlap.
        // Sample before depositing, so the new color cannot contaminate pickup.
        var pickedR:Float=0,pickedG:Float=0,pickedB:Float=0,pickedWeight:Float=0
        let sampleRadius=max(1,Int(radius/5))
        let cx=Int(x/2),cy=Int(y/2)
        for sy in stride(from:max(0,cy-sampleRadius),through:min(height-1,cy+sampleRadius),by:2) {
            for sx in stride(from:max(0,cx-sampleRadius),through:min(width-1,cx+sampleRadius),by:2) {
                let j=sy*width+sx
                guard allowed(j) else {continue}
                let moisture=max(0,wet[j]-Float(max(0,time-clock[j]))/(oil ? 180 : 35))
                let weight=mass[j]*moisture
                pickedR+=red[j]*weight;pickedG+=green[j]*weight;pickedB+=blue[j]*weight;pickedWeight+=weight
            }
        }
        if pickedWeight>0.001 {
            let picked=(pickedR/pickedWeight,pickedG/pickedWeight,pickedB/pickedWeight)
            if let old=carried { carried=(old.0*0.55+picked.0*0.45,old.1*0.55+picked.1*0.45,old.2*0.55+picked.2*0.45) }
            else { carried=picked }
        }
        let travel=previous.map { hypot(x-$0.x,y-$0.y) } ?? 0
        previous=CGPoint(x:x,y:y);strokeLength+=travel
        let carryAmount:Float=oil ? 0.28 : 0.32*water
        var inputR=r,inputG=g,inputB=b
        if let paint=carried {
            inputR=r*(1-carryAmount)+paint.0*carryAmount
            inputG=g*(1-carryAmount)+paint.1*carryAmount
            inputB=b*(1-carryAmount)+paint.2*carryAmount
            let reload=Float(1-exp(-travel/max(1,radius*3)))
            carried=(paint.0*(1-reload)+r*reload,paint.1*(1-reload)+g*reload,paint.2*(1-reload)+b*reload)
        }
        // The brush displaces existing pigment before laying down fresh paint.
        // A wet brush stirs through the overlap; viscous oil yields less and retains relief.
        if travel>0.01 {
            transport(x:x,y:y,radius:radius,dx:cos(angle)*min(travel,radius*0.3),dy:sin(angle)*min(travel,radius*0.3),strength:oil ? 0.32*pressure : 0.52*water,rewet:oil ? 0 : water*0.25,time:time)
            if !oil && water>0.25 {stir(x:x,y:y,radius:radius,strength:water*0.07,wetOnly:true)}
        }
        for yy in y0...y1 { for xx in x0...x1 {
            let dx=Double(xx*2)-x,dy=Double(yy*2)-y
            let u=(dx*ca+dy*sa)/max(1,radius), v=(-dx*sa+dy*ca)/max(1,radius)
            let distance=oil ? (knife ? max(abs(u)/0.65,abs(v)) : sqrt(u*u/0.65+v*v)) : hypot(u,v)
            guard distance < (oil ? 1 : 1.6) else { continue }
            let i=yy*width+xx
            guard allowed(i) else {continue}
            let tooth=grain(Double(xx*2),Double(yy*2))
            absorbency[i]=tooth
            let remaining=max(0,wet[i]-Float(max(0,time-clock[i]))/(oil ? 180 : 35))
            let irregular=Double(noise(Double(xx)*0.11,Double(yy)*0.11)-0.5)*0.14*Double(water)
            let edge:Float=Float(max(0,min(1,(1-distance+irregular)*(oil ? 5 : Double(11-water*4)))))
            let fringe:Float=oil ? 0 : Float(max(0,1-distance/1.5))*water*0.09
            let lateral=v*radius
            let wander=Double(noise(strokeLength*0.035,strokeSeed)-0.5)*4
            let bundles=noise((lateral+wander)*0.19,strokeLength*0.027+strokeSeed)
            let fine=noise(lateral*0.63,strokeLength*0.09+strokeSeed)
            let strands:Float=oil ? (knife ? 0.85+bundles*0.15 : 0.25+bundles*0.60+fine*0.15) : 1
            let raw=shape.map { max(0,$0(u,v)) } ?? 1
            // A loaded brush has a connected paint body; the source stamp modulates its bristles.
            let stampCoverage=oil ? 0.05+pow(raw,0.6)*0.95 : pow(raw,0.42)
            let deposit=max(0,(edge+fringe)*stampCoverage*load*(oil ? 0.26 : 0.14*(1-water*0.48))*strands*(oil ? 0.8+tooth*0.2 : 0.28+(1-tooth)*0.72))
            var rr=inputR,gg=inputG,bb=inputB
            if remaining>0.05 {
                // Transport dissolved pigment through adjacent wet cells.
                var total:Float=0,ar:Float=0,ag:Float=0,ab:Float=0
                for j in [i, yy*width+max(0,xx-1), yy*width+min(width-1,xx+1), max(0,yy-1)*width+xx, min(height-1,yy+1)*width+xx] where allowed(j) && wet[j]>0.05 && mass[j]>0 {
                    let weight=mass[j]*wet[j]; total+=weight; ar+=red[j]*weight; ag+=green[j]*weight; ab+=blue[j]*weight
                }
                if total>0 { let pickup=min(0.75,remaining*(oil ? 0.6 : water*0.35)); rr=inputR*(1-pickup)+ar/total*pickup;gg=inputG*(1-pickup)+ag/total*pickup;bb=inputB*(1-pickup)+ab/total*pickup }
            }
            let old=mass[i], ratio=deposit/max(0.0001,old+deposit)
            red[i]=old>0 ? red[i]*(1-ratio)+rr*ratio : rr
            green[i]=old>0 ? green[i]*(1-ratio)+gg*ratio : gg
            blue[i]=old>0 ? blue[i]*(1-ratio)+bb*ratio : bb
            mass[i]=old+deposit
            opticalDepth[i]+=deposit*(oil ? 3.2 : 1.4)
            if oil {oilMass[i]+=deposit}
            wet[i]=max(remaining,water);clock[i]=time
            if oil {
                let crest=0.65+bundles*0.55+fine*0.12
                // Loaded bristles push the previous film forward and leave a new crest.
                // A soft saturation avoids the old flat-topped height clamp.
                let target=relief[i]+deposit*(0.25+pressure)*load*crest/(1+relief[i]*0.22)
                // Knife pressure levels the center while leaving displaced paint at the edge.
                relief[i]=min(4,knife ? relief[i]*0.88+target*0.12+deposit*Float(pow(abs(v),4))*1.2 : target)
            }
        } }
        if !oil && water>0.1 { diffuse(x0:x0,x1:x1,y0:y0,y1:y1,time:time,steps:2) }
        return render(x0:x0,x1:x1,y0:y0,y1:y1,oil:oil)
    }

    /// Conservative forward transport of pigment, optical density and paint height.
    /// Every outgoing portion is subtracted from its donor, including at region edges.
    /// This makes smudging move a film of paint instead of blurring a screenshot.
    @discardableResult
    private func transport(x:Double,y:Double,radius:Double,dx:Double,dy:Double,strength:Float,rewet:Float,time:Double)->CGRect {
        let reach=max(3,radius), padding=max(abs(dx),abs(dy))+4
        let x0=max(0,Int((x-reach-padding)/2)),x1=min(width-1,Int((x+reach+padding)/2))
        let y0=max(0,Int((y-reach-padding)/2)),y1=min(height-1,Int((y+reach+padding)/2))
        guard x1>x0,y1>y0,strength>0 else {return .null}
        let tw=x1-x0+1,n=tw*(y1-y0+1)
        var dm=[Float](repeating:0,count:n),dr=dm,dg=dm,db=dm,dd=dm,dh=dm,dw=dm,doil=dm
        for yy in y0...y1 {for xx in x0...x1 {
            let i=yy*width+xx
            guard allowed(i),mass[i]>0.000001 else {continue}
            let ux=(Double(xx*2)-x)/reach,uy=(Double(yy*2)-y)/reach,d2=ux*ux+uy*uy
            guard d2<1 else {continue}
            let falloff=Float((1-d2)*(1-d2)),fraction=min(0.7,strength*falloff)
            // Continuous velocity (not a repeated circular stamp); the slight shear
            // fans mixed pigment out across the wet brush footprint.
            let shear=Double(noise(Double(xx)*0.08,Double(yy)*0.08)-0.5)*0.22
            let tx=Double(xx)+(dx-dy*shear)*0.5,ty=Double(yy)+(dy+dx*shear)*0.5
            let ix=Int(floor(tx)),iy=Int(floor(ty)),fx=Float(tx-Double(ix)),fy=Float(ty-Double(iy))
            let a=(yy-y0)*tw+xx-x0
            for oy in 0...1 {for ox in 0...1 {
                let nx=ix+ox,ny=iy+oy
                guard nx>=x0,nx<=x1,ny>=y0,ny<=y1 else {continue}
                let j=ny*width+nx;guard j != i,allowed(j) else {continue}
                let f=fraction*(ox==0 ? 1-fx : fx)*(oy==0 ? 1-fy : fy),b=(ny-y0)*tw+nx-x0
                let m=mass[i]*f,r=red[i]*m,g=green[i]*m,bl=blue[i]*m
                dm[a]-=m;dm[b]+=m;dr[a]-=r;dr[b]+=r;dg[a]-=g;dg[b]+=g;db[a]-=bl;db[b]+=bl
                let d=opticalDepth[i]*f,h=relief[i]*f,o=oilMass[i]*f,w=wet[i]*f
                dd[a]-=d;dd[b]+=d;dh[a]-=h;dh[b]+=h;doil[a]-=o;doil[b]+=o;dw[a]-=w;dw[b]+=w
            }}
            if rewet>0 {wet[i]=max(wet[i],rewet*falloff);clock[i]=time}
        }}
        for yy in y0...y1 {for xx in x0...x1 {
            let i=yy*width+xx,k=(yy-y0)*tw+xx-x0,old=mass[i],next=max(0,old+dm[k])
            if next>0.000001 {
                red[i]=max(0,(red[i]*old+dr[k])/next)
                green[i]=max(0,(green[i]*old+dg[k])/next)
                blue[i]=max(0,(blue[i]*old+db[k])/next)
            }
            mass[i]=next;opticalDepth[i]=max(0,opticalDepth[i]+dd[k]);relief[i]=max(0,relief[i]+dh[k])
            oilMass[i]=max(0,min(next,oilMass[i]+doil[k]));wet[i]=max(0,min(1,wet[i]+dw[k]))
        }}
        let rect=CGRect(x:x0*2,y:y0*2,width:tw*2,height:(y1-y0+1)*2)
        changed=changed.union(rect);return rect
    }

    func blend(x:Double,y:Double,from:CGPoint,radius:Double,strength:Float,water:Float,time:Double)->(CGImage,CGRect)? {
        let dx=x-from.x,dy=y-from.y,length=hypot(dx,dy)
        guard length>0.01 else {return nil}
        let scale=min(1,radius*0.35/length)
        let rect=transport(x:x,y:y,radius:radius*1.35,dx:dx*scale,dy:dy*scale,strength:strength*0.85,rewet:water*0.5,time:time)
        guard !rect.isNull else {return nil}
        stir(x:x,y:y,radius:radius*1.2,strength:strength*0.10,wetOnly:false)
        let x0=Int(rect.minX/2),y0=Int(rect.minY/2),x1=min(width-1,Int(rect.maxX/2)-1),y1=min(height-1,Int(rect.maxY/2)-1)
        if water>0.1 {diffuse(x0:x0,x1:x1,y0:y0,y1:y1,time:time,steps:1)}
        return render(x0:x0,x1:x1,y0:y0,y1:y1,oil:true)
    }

    // Sub-brush circulation exchanges equal pigment mass between neighboring
    // paint parcels. Alpha and height are retained: soft mixing does not erase paint.
    private func stir(x:Double,y:Double,radius:Double,strength:Float,wetOnly:Bool) {
        let x0=max(0,Int((x-radius)/2)),x1=min(width-1,Int((x+radius)/2))
        let y0=max(0,Int((y-radius)/2)),y1=min(height-1,Int((y+radius)/2))
        guard x1>x0,y1>y0 else {return}
        let tw=x1-x0+1,n=tw*(y1-y0+1),offset=max(1,min(8,Int(radius*0.09)))
        var dr=[Float](repeating:0,count:n),dg=dr,db=dr
        let offsets=[(offset,0),(0,offset),(offset,offset),(offset,-offset)]
        for yy in y0...y1 {for xx in x0...x1 {
            let i=yy*width+xx,a=(yy-y0)*tw+xx-x0
            guard allowed(i),mass[i]>0.00001,!wetOnly || (wet[i]>0.1 && oilMass[i]<0.001) else {continue}
            let distance=hypot(Double(xx*2)-x,Double(yy*2)-y)/radius
            guard distance<1 else {continue}
            for (dx,dy) in offsets {
                let nx=xx+dx,ny=yy+dy
                guard nx>=x0,nx<=x1,ny>=y0,ny<=y1 else {continue}
                let j=ny*width+nx,b=(ny-y0)*tw+nx-x0
                guard allowed(j),mass[j]>0.00001,!wetOnly || (wet[j]>0.1 && oilMass[j]<0.001) else {continue}
                // Do not exchange across an excluded thin line/neighboring region.
                var inside=true
                if constraint != nil {for step in 1..<offset {
                    if !allowed((yy+dy*step/offset)*width+xx+dx*step/offset) {inside=false;break}
                }}
                guard inside else {continue}
                let parcel=min(mass[i],mass[j])*min(0.10,strength)*Float(1-distance*distance)
                let r=(red[j]-red[i])*parcel,g=(green[j]-green[i])*parcel,bFlux=(blue[j]-blue[i])*parcel
                dr[a]+=r;dr[b]-=r;dg[a]+=g;dg[b]-=g;db[a]+=bFlux;db[b]-=bFlux
            }
        }}
        for yy in y0...y1 {for xx in x0...x1 {
            let i=yy*width+xx,k=(yy-y0)*tw+xx-x0
            guard mass[i]>0.00001 else {continue}
            red[i]=max(0,red[i]+dr[k]/mass[i]);green[i]=max(0,green[i]+dg[k]/mass[i]);blue[i]=max(0,blue[i]+db[k]/mass[i])
        }}
    }
    // Pairwise conservative exchange of pigment and solvent. Moisture can wick into
    // dry neighbors; pigment follows the wetted front instead of a fixed circular blur.
    private func diffuse(x0:Int,x1:Int,y0:Int,y1:Int,time:Double,steps:Int) {
        let tw=x1-x0+1,th=y1-y0+1
        for _ in 0..<steps {
            var dm=[Float](repeating:0,count:tw*th)
            var dr=dm,dg=dm,db=dm,dw=dm,dd=dm
            for yy in y0...y1 { for xx in x0...x1 {
                let i=yy*width+xx,a=(yy-y0)*tw+xx-x0
                guard allowed(i) else {continue}
                let wi=max(0,wet[i]-Float(max(0,time-clock[i]))/35)
                for (nx,ny) in [(xx+1,yy),(xx,yy+1)] where nx<=x1 && ny<=y1 {
                    let j=ny*width+nx,b=(ny-y0)*tw+nx-x0
                    guard allowed(j) else {continue}
                    let wj=max(0,wet[j]-Float(max(0,time-clock[j]))/35)
                    let wick=(wj-wi)*0.16
                    dw[a]+=wick;dw[b]-=wick
                    let permeability=0.65+noise(Double(xx)*0.15,Double(yy)*0.15)*0.35
                    let rate=(min(wi,wj)*0.17+max(wi,wj)*0.025)*permeability
                    guard rate>0.0001 else { continue }
                    // Pigment lodges in the paper valleys. Only the mobile portion
                    // exchanges, retaining granulation while the water front spreads.
                    // Solvent carries pigment toward a drying edge. As that edge
                    // loses water its pigment becomes stationary, leaving a tide mark.
                    let mi=max(0,mass[i]-oilMass[i])*(0.25+absorbency[i]*0.75)*wi
                    let mj=max(0,mass[j]-oilMass[j])*(0.25+absorbency[j]*0.75)*wj
                    let m=(mj-mi)*rate
                    let r=(red[j]*mj-red[i]*mi)*rate
                    let g=(green[j]*mj-green[i]*mi)*rate
                    let bFlux=(blue[j]*mj-blue[i]*mi)*rate
                    let depth=(opticalDepth[j]*mj/max(0.00001,mass[j])-opticalDepth[i]*mi/max(0.00001,mass[i]))*rate
                    dm[a]+=m;dm[b]-=m;dr[a]+=r;dr[b]-=r;dg[a]+=g;dg[b]-=g;db[a]+=bFlux;db[b]-=bFlux
                    dd[a]+=depth;dd[b]-=depth
                }
            } }
            for yy in y0...y1 { for xx in x0...x1 {
                let i=yy*width+xx,k=(yy-y0)*tw+xx-x0,old=mass[i],next=max(0,old+dm[k])
                if next>0.000001 {
                    red[i]=max(0,(red[i]*old+dr[k])/next)
                    green[i]=max(0,(green[i]*old+dg[k])/next)
                    blue[i]=max(0,(blue[i]*old+db[k])/next)
                }
                mass[i]=next
                opticalDepth[i]=max(0,opticalDepth[i]+dd[k])
                wet[i]=max(0,wet[i]-Float(max(0,time-clock[i]))/35+dw[k]);clock[i]=time
            } }
        }
    }
    // Bound work per display tick on large scribbles so menus and new input
    // are not held behind a full-page diffusion pass. Typical strokes are unchanged.
    func settleInteractive(time:Double)->(CGImage,CGRect)? {
        guard !changed.isNull else { return nil }
        let x0=max(0,Int(changed.minX/2)),x1=min(width-1,Int(changed.maxX/2))
        let first=max(0,Int(changed.minY/2)),last=min(height-1,Int(changed.maxY/2))
        let rows=max(1,48000/max(1,x1-x0+1))
        if (x1-x0+1)*(last-first+1)<=48000 { return settle(time:time,steps:2) }
        let y0=first+settlingRow,y1=min(last,y0+rows-1)
        diffuse(x0:x0,x1:x1,y0:max(first,y0-1),y1:y1,time:time,steps:2)
        settlingRow=y1>=last ? 0 : y1-first
        return render(x0:x0,x1:x1,y0:max(first,y0-1),y1:y1,oil:false)
    }
    func settle(time:Double,steps:Int=3)->(CGImage,CGRect)? {
        guard !changed.isNull else { return nil }
        changed=changed.insetBy(dx:-2,dy:-2).intersection(CGRect(x:0,y:0,width:width*2,height:height*2))
        let x0=Int(changed.minX/2),x1=min(width-1,Int(changed.maxX/2))
        let y0=Int(changed.minY/2),y1=min(height-1,Int(changed.maxY/2))
        diffuse(x0:x0,x1:x1,y0:y0,y1:y1,time:time,steps:steps)
        return render(x0:x0,x1:x1,y0:y0,y1:y1,oil:false)
    }
    #if DEBUG
    func verificationCell(x:Int,y:Int)->(r:Float,g:Float,b:Float,mass:Float,depth:Float,relief:Float) {
        let i=(y/2)*width+x/2
        return (exp(-red[i]),exp(-green[i]),exp(-blue[i]),mass[i],opticalDepth[i],relief[i])
    }
    func verificationTotals()->(mass:Double,depth:Double,relief:Double) {
        (mass.reduce(0){$0+Double($1)},opticalDepth.reduce(0){$0+Double($1)},relief.reduce(0){$0+Double($1)})
    }
    func verificationMassAndSpread()->(Double,Double) {
        var total=0.0,moment=0.0
        for y in 0..<height { for x in 0..<width {
            let m=Double(mass[y*width+x]);total+=m
            moment+=m*(pow(Double(x*2)-200,2)+pow(Double(y*2)-200,2))
        } }
        return (total,moment/max(0.000001,total))
    }
    #endif
    private func render(x0:Int,x1:Int,y0:Int,y1:Int,oil:Bool)->(CGImage,CGRect)? {
        let tw=x1-x0+1,th=y1-y0+1
        var pixels=[UInt8](repeating:0,count:tw*th*4)
        for yy in y0...y1 { for xx in x0...x1 {
            let i=yy*width+xx, a=1-exp(-opticalDepth[i]); guard a>0 else { continue }
            var shade:Float=1,shine:Float=0
            if relief[i]>0 {
                let nx=relief[yy*width+max(0,xx-1)]-relief[yy*width+min(width-1,xx+1)]
                let ny=relief[max(0,yy-1)*width+xx]-relief[min(height-1,yy+1)*width+xx]
                shade=max(0.80,min(1.10,1+nx*0.35-ny*0.50))
                shine=max(0,min(0.06,(nx-ny)*0.12))
            }
            let o=((yy-y0)*tw+xx-x0)*4
            let reflectedR:Float=max(0,min(1,exp(-red[i])*shade+shine))
            let reflectedG:Float=max(0,min(1,exp(-green[i])*shade+shine))
            let reflectedB:Float=max(0,min(1,exp(-blue[i])*shade+shine))
            let alphaScale:Float=a*255
            pixels[o]=UInt8((reflectedR*alphaScale).rounded())
            pixels[o+1]=UInt8((reflectedG*alphaScale).rounded())
            pixels[o+2]=UInt8((reflectedB*alphaScale).rounded())
            pixels[o+3]=UInt8((a*255).rounded())
        } }
        guard let provider=CGDataProvider(data:Data(pixels) as CFData),let image=CGImage(width:tw,height:th,bitsPerComponent:8,bitsPerPixel:32,bytesPerRow:tw*4,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGBitmapInfo(rawValue:CGImageAlphaInfo.premultipliedLast.rawValue),provider:provider,decode:nil,shouldInterpolate:true,intent:.defaultIntent) else { return nil }
        return (image,CGRect(x:x0*2,y:y0*2,width:tw*2,height:th*2))
    }
}
