#!/usr/bin/env swift
import AppKit
import Foundation

guard CommandLine.arguments.count == 2 else {
    fputs("Usage: make-icon.swift OUTPUT.iconset\n", stderr)
    exit(1)
}

let destination = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)

func rounded(_ rect: NSRect, radius: CGFloat, fill: NSColor, stroke: NSColor? = nil, width: CGFloat = 0) {
    let path = NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius)
    fill.setFill()
    path.fill()
    if let stroke {
        stroke.setStroke()
        path.lineWidth = width
        path.stroke()
    }
}

func render(size: Int) throws -> Data {
    guard let bitmap = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
        isPlanar: false, colorSpaceName: .deviceRGB,
        bytesPerRow: 0, bitsPerPixel: 0
    ), let context = NSGraphicsContext(bitmapImageRep: bitmap) else {
        throw NSError(domain: "ScreenShift.Icon", code: 1)
    }

    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = context
    defer { NSGraphicsContext.restoreGraphicsState() }
    context.imageInterpolation = .high
    context.cgContext.setShouldAntialias(true)
    context.cgContext.scaleBy(x: CGFloat(size) / 1024, y: CGFloat(size) / 1024)

    let card = NSBezierPath(roundedRect: NSRect(x: 80, y: 80, width: 864, height: 864), xRadius: 194, yRadius: 194)
    let gradient = NSGradient(starting: NSColor(calibratedRed: 0.06, green: 0.28, blue: 0.85, alpha: 1), ending: NSColor(calibratedRed: 0.12, green: 0.63, blue: 1, alpha: 1))!
    gradient.draw(in: card, angle: 62)

    let white = NSColor.white
    let glass = NSColor(calibratedRed: 0.07, green: 0.27, blue: 0.61, alpha: 1)
    rounded(NSRect(x: 290, y: 402, width: 544, height: 358), radius: 34, fill: glass, stroke: white, width: 28)
    rounded(NSRect(x: 536, y: 325, width: 56, height: 68), radius: 9, fill: white)
    rounded(NSRect(x: 466, y: 304, width: 196, height: 30), radius: 15, fill: white)

    // The notebook overlaps the external display, making both recognizable at small sizes.
    rounded(NSRect(x: 164, y: 248, width: 372, height: 246), radius: 25, fill: glass, stroke: white, width: 26)
    let base = NSBezierPath()
    base.move(to: NSPoint(x: 144, y: 228))
    base.line(to: NSPoint(x: 556, y: 228))
    base.line(to: NSPoint(x: 584, y: 194))
    base.line(to: NSPoint(x: 116, y: 194))
    base.close()
    white.setFill()
    base.fill()

    guard let data = bitmap.representation(using: .png, properties: [:]) else {
        throw NSError(domain: "ScreenShift.Icon", code: 2)
    }
    return data
}

for points in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let suffix = scale == 2 ? "@2x" : ""
        let filename = "icon_\(points)x\(points)\(suffix).png"
        try render(size: points * scale).write(to: destination.appendingPathComponent(filename))
    }
}
