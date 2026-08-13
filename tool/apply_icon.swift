// Fans design/icon-1024.png out into every iOS AppIcon slot.
//
//   swift tool/apply_icon.swift design/icon-1024.png \
//     ios/Runner/Assets.xcassets/AppIcon.appiconset
//
// CoreGraphics rather than sips: app icons must have NO alpha channel
// (App Store Connect rejects them outright), and Flutter's PNG encoder
// always emits RGBA. Drawing into a noneSkipLast context flattens onto
// the paper background and writes 24-bit PNGs, high-quality resampled.
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let args = CommandLine.arguments
guard args.count == 3 else {
  FileHandle.standardError.write("usage: apply_icon.swift <src.png> <appiconset dir>\n".data(using: .utf8)!)
  exit(2)
}
let srcPath = args[1]
let outDir = URL(fileURLWithPath: args[2])

guard let provider = CGDataProvider(url: URL(fileURLWithPath: srcPath) as CFURL),
      let master = CGImage(
        pngDataProviderSource: provider,
        decode: nil,
        shouldInterpolate: true,
        intent: .defaultIntent
      )
else {
  FileHandle.standardError.write("cannot read \(srcPath)\n".data(using: .utf8)!)
  exit(1)
}

// Every slot named by AppIcon.appiconset/Contents.json, in pixels.
let targets: [(String, Int)] = [
  ("Icon-App-20x20@1x.png", 20),
  ("Icon-App-20x20@2x.png", 40),
  ("Icon-App-20x20@3x.png", 60),
  ("Icon-App-29x29@1x.png", 29),
  ("Icon-App-29x29@2x.png", 58),
  ("Icon-App-29x29@3x.png", 87),
  ("Icon-App-40x40@1x.png", 40),
  ("Icon-App-40x40@2x.png", 80),
  ("Icon-App-40x40@3x.png", 120),
  ("Icon-App-60x60@2x.png", 120),
  ("Icon-App-60x60@3x.png", 180),
  ("Icon-App-76x76@1x.png", 76),
  ("Icon-App-76x76@2x.png", 152),
  ("Icon-App-83.5x83.5@2x.png", 167),
  ("Icon-App-1024x1024@1x.png", 1024),
]

let space = CGColorSpaceCreateDeviceRGB()
// H.paper — the ground the mark was drawn on.
let paper = (r: 0xFA / 255.0, g: 0xF5 / 255.0, b: 0xEF / 255.0)

for (name, size) in targets {
  guard let ctx = CGContext(
    data: nil,
    width: size,
    height: size,
    bitsPerComponent: 8,
    bytesPerRow: 0,
    space: space,
    bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
  ) else {
    FileHandle.standardError.write("context failed for \(name)\n".data(using: .utf8)!)
    exit(1)
  }
  ctx.interpolationQuality = .high
  let rect = CGRect(x: 0, y: 0, width: size, height: size)
  ctx.setFillColor(red: paper.r, green: paper.g, blue: paper.b, alpha: 1)
  ctx.fill(rect)
  ctx.draw(master, in: rect)

  guard let image = ctx.makeImage(),
        let dest = CGImageDestinationCreateWithURL(
          outDir.appendingPathComponent(name) as CFURL,
          UTType.png.identifier as CFString,
          1,
          nil
        )
  else {
    FileHandle.standardError.write("write failed for \(name)\n".data(using: .utf8)!)
    exit(1)
  }
  CGImageDestinationAddImage(dest, image, nil)
  guard CGImageDestinationFinalize(dest) else {
    FileHandle.standardError.write("finalize failed for \(name)\n".data(using: .utf8)!)
    exit(1)
  }
  print("\(name)  \(size)x\(size)")
}
