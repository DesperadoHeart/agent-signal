import AppKit
import CoreGraphics

let outputDirectory = CommandLine.arguments[1]
let fm = FileManager.default
try fm.createDirectory(atPath: outputDirectory, withIntermediateDirectories: true)

let masterPath = URL(fileURLWithPath: fm.currentDirectoryPath)
  .appendingPathComponent("Resources/AppIcon-1024.png")
let masterImage = NSImage(contentsOf: masterPath)

/// Generates a macOS HIG compliant squircle path matching native Apple Dock icons (824x824 in 1024x1024).
func makeSquirclePath(rect: CGRect, radius: CGFloat) -> CGPath {
  let path = CGMutablePath()
  // Smooth continuous-style rounded rect using standard macOS corner proportion
  path.addRoundedRect(in: rect, cornerWidth: radius, cornerHeight: radius)
  return path
}

/// CoreGraphics optical prism fallback if Resources/AppIcon-1024.png is missing.
func drawFallbackOpticalPrism(in ctx: CGContext, rect: CGRect) {
  let unit = rect.width / 824.0
  let cx = rect.midX
  let cy = rect.midY

  ctx.saveGState()
  // Deep obsidian-midnight background gradient
  let colors = [
    CGColor(red: 0.08, green: 0.11, blue: 0.22, alpha: 1.0),
    CGColor(red: 0.03, green: 0.04, blue: 0.09, alpha: 1.0),
  ]
  let space = CGColorSpaceCreateDeviceRGB()
  if let grad = CGGradient(colorsSpace: space, colors: colors as CFArray, locations: [0.0, 1.0]) {
    ctx.drawRadialGradient(
      grad,
      startCenter: CGPoint(x: cx, y: cy + 60 * unit),
      startRadius: 20 * unit,
      endCenter: CGPoint(x: cx, y: cy),
      endRadius: 520 * unit,
      options: [.drawsAfterEndLocation]
    )
  }

  // Three luminous refraction bands (crimson, amber, emerald) fanning right
  let bands: [(CGFloat, CGColor)] = [
    (95 * unit, CGColor(red: 1.0, green: 0.24, blue: 0.34, alpha: 0.72)),
    (0, CGColor(red: 1.0, green: 0.76, blue: 0.22, alpha: 0.80)),
    (-95 * unit, CGColor(red: 0.18, green: 0.90, blue: 0.62, alpha: 0.74)),
  ]
  for (offsetY, col) in bands {
    ctx.saveGState()
    ctx.setStrokeColor(col)
    ctx.setLineWidth(44 * unit)
    ctx.setLineCap(.round)
    ctx.setShadow(offset: .zero, blur: 32 * unit, color: col)
    ctx.move(to: CGPoint(x: cx + 20 * unit, y: cy))
    ctx.addLine(to: CGPoint(x: rect.maxX - 95 * unit, y: cy + offsetY))
    ctx.strokePath()
    ctx.restoreGState()
  }

  // Translucent triangular optical prism
  let tri = CGMutablePath()
  tri.move(to: CGPoint(x: cx, y: cy + 235 * unit))
  tri.addLine(to: CGPoint(x: cx + 230 * unit, y: cy - 165 * unit))
  tri.addLine(to: CGPoint(x: cx - 230 * unit, y: cy - 165 * unit))
  tri.closeSubpath()

  ctx.saveGState()
  ctx.addPath(tri)
  ctx.setFillColor(CGColor(red: 0.92, green: 0.96, blue: 1.0, alpha: 0.16))
  ctx.fillPath()
  ctx.addPath(tri)
  ctx.setStrokeColor(CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.78))
  ctx.setLineWidth(10 * unit)
  ctx.setLineJoin(.round)
  ctx.strokePath()
  ctx.restoreGState()

  // Crisp glowing pulse ECG waveform through the prism
  let ecg = CGMutablePath()
  let pts: [(CGFloat, CGFloat)] = [
    (-280, 0), (-110, 0), (-68, 46), (-28, -42), (10, 118), (56, -110), (96, 36), (132, 0), (280, 0),
  ]
  for (i, pt) in pts.enumerated() {
    let p = CGPoint(x: cx + pt.0 * unit, y: cy + pt.1 * unit)
    if i == 0 { ecg.move(to: p) } else { ecg.addLine(to: p) }
  }
  ctx.setStrokeColor(CGColor(red: 1.0, green: 0.98, blue: 0.92, alpha: 0.96))
  ctx.setLineWidth(18 * unit)
  ctx.setLineCap(.round)
  ctx.setLineJoin(.round)
  ctx.setShadow(offset: .zero, blur: 20 * unit, color: CGColor(red: 1.0, green: 0.85, blue: 0.55, alpha: 0.9))
  ctx.addPath(ecg)
  ctx.strokePath()

  ctx.restoreGState()
}

for size in [16, 32, 128, 256, 512] {
  for scale in [1, 2] {
    let pixels = size * scale
    guard let rep = NSBitmapImageRep(
      bitmapDataPlanes: nil,
      pixelsWide: pixels,
      pixelsHigh: pixels,
      bitsPerSample: 8,
      samplesPerPixel: 4,
      hasAlpha: true,
      isPlanar: false,
      colorSpaceName: .deviceRGB,
      bytesPerRow: 0,
      bitsPerPixel: 0
    ) else {
      fatalError("Failed to allocate bitmap for \(pixels)px")
    }
    rep.size = NSSize(width: pixels, height: pixels)

    NSGraphicsContext.saveGraphicsState()
    guard let nsCtx = NSGraphicsContext(bitmapImageRep: rep) else {
      fatalError("Failed to create graphics context for \(pixels)px")
    }
    nsCtx.imageInterpolation = .high
    NSGraphicsContext.current = nsCtx
    let ctx = nsCtx.cgContext

    ctx.clear(CGRect(x: 0, y: 0, width: pixels, height: pixels))
    let unit = CGFloat(pixels) / 1024.0
    // Standard macOS HIG icon canvas: 824x824 centered in 1024x1024 with 185px corner radius
    let iconRect = CGRect(x: 100 * unit, y: 100 * unit, width: 824 * unit, height: 824 * unit)
    let squircle = makeSquirclePath(rect: iconRect, radius: 185 * unit)

    // Soft macOS Dock drop shadow
    ctx.saveGState()
    ctx.setShadow(
      offset: CGSize(width: 0, height: -14 * unit),
      blur: 24 * unit,
      color: CGColor(red: 0, green: 0, blue: 0, alpha: 0.34)
    )
    ctx.addPath(squircle)
    ctx.setFillColor(CGColor(red: 0.03, green: 0.04, blue: 0.08, alpha: 1.0))
    ctx.fillPath()
    ctx.restoreGState()

    // Clip artwork cleanly to the squircle
    ctx.saveGState()
    ctx.addPath(squircle)
    ctx.clip()
    if let master = masterImage, let cgMaster = master.cgImage(forProposedRect: nil, context: nil, hints: nil) {
      ctx.interpolationQuality = .high
      ctx.draw(cgMaster, in: iconRect)
    } else {
      drawFallbackOpticalPrism(in: ctx, rect: iconRect)
    }
    ctx.restoreGState()

    // Delicate top-left Liquid Glass specular rim stroke
    ctx.saveGState()
    ctx.addPath(squircle)
    ctx.replacePathWithStrokedPath()
    ctx.clip()
    let rimSpace = CGColorSpaceCreateDeviceRGB()
    let rimColors = [
      CGColor(red: 1, green: 1, blue: 1, alpha: 0.44),
      CGColor(red: 1, green: 1, blue: 1, alpha: 0.14),
      CGColor(red: 1, green: 1, blue: 1, alpha: 0.04),
    ]
    if let rimGrad = CGGradient(colorsSpace: rimSpace, colors: rimColors as CFArray, locations: [0.0, 0.45, 1.0]) {
      ctx.drawLinearGradient(
        rimGrad,
        start: CGPoint(x: iconRect.minX, y: iconRect.maxY),
        end: CGPoint(x: iconRect.maxX, y: iconRect.minY),
        options: []
      )
    }
    ctx.restoreGState()

    NSGraphicsContext.restoreGraphicsState()

    guard let png = rep.representation(using: .png, properties: [:]) else {
      fatalError("Failed to encode PNG for \(pixels)px")
    }
    let suffix = scale == 2 ? "@2x" : ""
    let outURL = URL(fileURLWithPath: outputDirectory).appendingPathComponent("icon_\(size)x\(size)\(suffix).png")
    try png.write(to: outURL)
  }
}
