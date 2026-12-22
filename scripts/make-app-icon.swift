#!/usr/bin/env swift
// Draws the 1024 x 1024 app icon (a pulse line over a teal gradient) with CoreGraphics.
//   swift scripts/make-app-icon.swift App/Resources/Assets.xcassets/AppIcon.appiconset/icon-1024.png
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let size = 1024
let outputPath = CommandLine.arguments.dropFirst().first ?? "icon-1024.png"
let space = CGColorSpace(name: CGColorSpace.sRGB)!
guard let context = CGContext(
    data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0, space: space,
    bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
) else { fatalError("no context") }

let top = CGColor(red: 0.0, green: 0.46, blue: 0.62, alpha: 1)
let bottom = CGColor(red: 0.0, green: 0.19, blue: 0.33, alpha: 1)
let gradient = CGGradient(colorsSpace: space, colors: [top, bottom] as CFArray, locations: [0, 1])!
context.drawLinearGradient(gradient, start: CGPoint(x: 0, y: CGFloat(size)), end: CGPoint(x: 0, y: 0), options: [])

// The safe band: a translucent horizontal stripe, like the chart's 2 to 8 degree band.
context.setFillColor(CGColor(red: 0.45, green: 0.93, blue: 0.62, alpha: 0.22))
context.fill(CGRect(x: 0, y: 330, width: size, height: 300))

// The pulse.
let points: [CGPoint] = [
    (110, 470), (330, 470), (410, 600), (500, 250), (600, 760), (690, 430), (760, 470), (914, 470),
].map { CGPoint(x: $0.0, y: $0.1) }
context.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
context.setLineWidth(58)
context.setLineCap(.round)
context.setLineJoin(.round)
context.move(to: points[0])
for point in points.dropFirst() { context.addLine(to: point) }
context.strokePath()

guard let image = context.makeImage(),
      let destination = CGImageDestinationCreateWithURL(URL(fileURLWithPath: outputPath) as CFURL, UTType.png.identifier as CFString, 1, nil)
else { fatalError("cannot write") }
CGImageDestinationAddImage(destination, image, nil)
guard CGImageDestinationFinalize(destination) else { fatalError("finalize failed") }
print("wrote \(outputPath)")
