import AppKit
// Render a tall "code editor" image from a text file. args: input.txt output.png width
let args = CommandLine.arguments
let text = try! String(contentsOfFile: args[1], encoding: .utf8)
let width = CGFloat(Int(args[3])!)
let font = NSFont.monospacedSystemFont(ofSize: 13, weight: .regular)
let para = NSMutableParagraphStyle(); para.lineSpacing = 4
let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: NSColor(calibratedRed: 0.85, green: 0.87, blue: 0.9, alpha: 1), .paragraphStyle: para]
let str = NSMutableAttributedString(string: text, attributes: attrs)
// crude syntax coloring
for (kw, color) in [("const", NSColor.systemPink), ("import", NSColor.systemPink), ("return", NSColor.systemPink), ("options", NSColor.systemTeal), ("'", NSColor.systemOrange), ("args", NSColor.systemGreen)] {
  var r = (text as NSString).range(of: kw)
  while r.location != NSNotFound { str.addAttribute(.foregroundColor, value: color, range: r)
    let start = r.location + r.length; r = (text as NSString).range(of: kw, range: NSRange(location: start, length: (text as NSString).length - start)) }
}
let bound = str.boundingRect(with: NSSize(width: width - 120, height: .greatestFiniteMagnitude), options: [.usesLineFragmentOrigin])
let height = Int(ceil(bound.height)) + 200
let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(width), pixelsHigh: height & ~1, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.saveGraphicsState(); NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
NSColor(calibratedRed: 0.12, green: 0.13, blue: 0.15, alpha: 1).setFill(); NSRect(x: 0, y: 0, width: width, height: CGFloat(height)).fill()
NSColor(calibratedRed: 0.16, green: 0.17, blue: 0.2, alpha: 1).setFill(); NSRect(x: 0, y: 0, width: 220, height: CGFloat(height)).fill() // sidebar
str.draw(with: NSRect(x: 260, y: 100, width: width - 300, height: bound.height), options: [.usesLineFragmentOrigin])
NSGraphicsContext.restoreGraphicsState()
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: args[2]))
