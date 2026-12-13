import Foundation
import ImageIO
import CoreGraphics
import CryptoKit

// Run from the project root using swift tools/Verify.swift
let fm = FileManager.default
let stamp = [0,300,360,435,540,720,900,1005,1065,1110,1155,1230]
let rgb = CGColorSpace(name:CGColorSpace.sRGB)!
let root = URL(fileURLWithPath:CommandLine.arguments.dropFirst().first ?? "wallpapers",isDirectory:true)
func check(_ ok:Bool, _ why:String) {
    if !ok {fputs("Verification failed: \(why)\n",stderr);exit(1)}
}
func verify(_ url:URL) throws {
    let src = CGImageSourceCreateWithURL(url as CFURL,nil)!
    let count = CGImageSourceGetCount(src)
    check(count==12 && CGImageSourceGetPrimaryImageIndex(src)==0, url.lastPathComponent + " count or cover")
    let meta = CGImageSourceCopyMetadataAtIndex(src,0,nil)!
    guard let tag = CGImageMetadataCopyStringValueWithPath(meta,nil,"apple_desktop:h24" as CFString) as? String,
          let data = Data(base64Encoded:tag,options:.ignoreUnknownCharacters),
          let doc = try PropertyListSerialization.propertyList(from:data,format:nil) as? [String:Any],
          let schedule = doc["ti"] as? [[String:NSNumber]],
          let themes = doc["ap"] as? [String:Int] else {fatalError("Time index missing in \(url)")}
    let ids = schedule.compactMap{$0["i"]?.intValue}
    check(schedule.count==count && schedule.allSatisfy{$0["t"] != nil}, "Incomplete schedule")
    check(ids.sorted()==Array(0..<count), "Image order")
    check(ids[5]==themes["l"] && (ids[0]==themes["d"] || ids[11]==themes["d"]), "Theme indices")
    var fingerprints=Set<SHA256.Digest>()
    var levels=[Int]()
    var size=""
    for t in 0..<count {
      autoreleasepool {
        check(abs(schedule[t]["t"]!.doubleValue*1440-Double(stamp[t]))<0.00001,"Minute mismatch")
        let idx=ids[t]
        let options = [kCGImageSourceShouldCacheImmediately:true] as CFDictionary
        guard let frame = CGImageSourceCreateImageAtIndex(src,idx,options) else {fatalError("Cannot decode \(idx)")}
        let w=frame.width, h=frame.height
        let label="\(w) × \(h)"
        check(w==3840 && h==2160 && (size.isEmpty || size==label), "Expected 3840 x 2160")
        size=label
        let context=CGContext(data:nil,width:w,height:h,bitsPerComponent:8,bytesPerRow:w*4,space:rgb,bitmapInfo:CGImageAlphaInfo.noneSkipLast.rawValue)!
        context.draw(frame,in:CGRect(x:0,y:0,width:w,height:h))
        check(CGImageSourceGetStatusAtIndex(src,idx) == .statusComplete,"Frame status")
        let bytes=context.data!.assumingMemoryBound(to:UInt8.self)
        var sample=[UInt8](), total=0, points=0
        for y in stride(from:8,to:h,by:19) {
          for x in stride(from:8,to:w,by:19) {
            let p=(y*w+x)*4
            sample.append(bytes[p]); sample.append(bytes[p+1]);sample.append(bytes[p+2])
            total += Int(bytes[p])*2+Int(bytes[p+1])*7+Int(bytes[p+2]); points+=10
          }
        }
        fingerprints.insert(SHA256.hash(data:sample))
        levels.append(total/points)
      }
    }
    check(count==fingerprints.count,url.lastPathComponent+" duplicate frames")
    check(levels[5]>levels[0]+12,url.lastPathComponent+" noon / midnight")
    print("\(url.lastPathComponent)   \(size)   12/12 frames (12 帧)   h24 ✓   Noon / 正午 \(levels[5])   Midnight / 午夜 \(levels[0])")
}
guard let entries = fm.enumerator(at:root,includingPropertiesForKeys:nil) else {fatalError("Cannot read directory")}
let urls = entries.compactMap{$0 as? URL}.filter{$0.pathExtension.lowercased()=="heic"}.sorted{$0.path < $1.path}
check(!urls.isEmpty,"No files")
for file in urls {try autoreleasepool{try verify(file)}}
print("Verified \(urls.count) files and \(urls.count*12) frames.  已通过 \(urls.count) 个文件、\(urls.count*12) 帧的校验。")
