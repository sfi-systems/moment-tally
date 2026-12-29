import SwiftUI

/// The in-house glyphs a tally can wear in place of an SF Symbol: the brand
/// mark (#201), and the Street Fortress fort and estate marks (#431). Each is
/// a reserved `symbolName` — dashes keep the names clear of Apple's
/// dot-separated namespace, so no future SF Symbol can claim one (see
/// `TagSet.markSymbol`, the core's copy of the mark's name) — and a `Path`
/// drawn in a 64-point box, filled with the view's foreground style so it
/// tints and scales like the symbols it sits beside.
///
/// The geometry is the brand SVGs', scaled uniformly into the box and
/// centred: the mark is the Resources/AppIcon.svg motif's silhouette (its
/// four staggered bars and the -27.04° strike, the outline rects that give
/// the icon its edge), the fort is `fort-icons/forts-pennants.svg` and the
/// estate is `fort-icons/estate-logo.svg` from sfi/brand-assets, its dashed
/// edges drawn solid and heavier, which is what still reads as a pyramid
/// at 15 points. Every subpath that is a hole (a door, a window) winds
/// against its outer, so the plain nonzero fill leaves it open and the
/// mark's crossings stay solid.
///
/// It lives here rather than in the kit because the widget extension draws
/// the glyphs too (a tally whose icon is one, #374), and the extension links
/// this module alone. The one file of the module not gated to iOS: the kit
/// imports it on both platforms, and the Mac's `Brand.tallyMark` NSImage
/// (BrandMac.swift) draws the same path for the AppKit spots that need a
/// template image rather than a view.
public enum BrandGlyph: String, CaseIterable, Codable, Hashable, Sendable {
    case mark = "moment-tally.mark"
    case fort = "moment-tally.fort"
    case estate = "moment-tally.estate"

    /// The side of the box the paths below are drawn in.
    public static let box: CGFloat = 64

    /// The glyph scaled to `rect` (square; the width sets the scale, as the
    /// mark always did) and offset to its origin.
    public func path(in rect: CGRect) -> Path {
        let scale = rect.width / Self.box
        return unitPath.applying(
            CGAffineTransform(scaleX: scale, y: scale)
                .concatenating(CGAffineTransform(translationX: rect.minX, y: rect.minY)))
    }

    private var unitPath: Path {
        switch self {
        case .mark: return Self.markPath
        case .fort: return Self.fortPath
        case .estate: return Self.estatePath
        }
    }

    /// Four capsule bars, each a little higher than the one before, and the
    /// strike through them — AppIcon.svg's outline rects, in the box.
    private static let markPath: Path = {
        var p = Path()
        for (x, y) in [(11.97, 3.04), (23.63, 2.06), (36.14, 2.06), (47.66, 0.51)] as [(CGFloat, CGFloat)] {
            p.addRoundedRect(in: CGRect(x: x, y: y, width: 4.25, height: 60.44),
                             cornerSize: CGSize(width: 2.125, height: 2.125))
        }
        // The SVG's rotate(-27.04°) about the strike's centre.
        let centre = CGPoint(x: 32, y: 35.1)
        let rotate = CGAffineTransform(translationX: centre.x, y: centre.y)
            .rotated(by: -27.04 * .pi / 180)
            .translatedBy(x: -centre.x, y: -centre.y)
        p.addPath(Path(roundedRect: CGRect(x: centre.x - 69.68 / 2, y: centre.y - 4.25 / 2,
                                           width: 69.68, height: 4.25),
                       cornerSize: CGSize(width: 2.125, height: 2.125))
                    .applying(rotate))
        return p
    }()

    /// forts-pennants.svg: the keep with its door and windows, two poles and
    /// their pennants.
    private static let fortPath: Path = {
        var p = Path()
        p.move(to: CGPoint(x: 10.32, y: 0.0))
        p.addLine(to: CGPoint(x: 11.35, y: 0.0))
        p.addLine(to: CGPoint(x: 11.35, y: 19.61))
        p.addLine(to: CGPoint(x: 10.32, y: 19.61))
        p.closeSubpath()
        p.move(to: CGPoint(x: 50.58, y: 0.0))
        p.addLine(to: CGPoint(x: 51.61, y: 0.0))
        p.addLine(to: CGPoint(x: 51.61, y: 19.61))
        p.addLine(to: CGPoint(x: 50.58, y: 19.61))
        p.closeSubpath()
        p.move(to: CGPoint(x: 11.35, y: 0.0))
        p.addLine(to: CGPoint(x: 19.61, y: 2.84))
        p.addLine(to: CGPoint(x: 11.35, y: 5.68))
        p.closeSubpath()
        p.move(to: CGPoint(x: 51.61, y: 0.0))
        p.addLine(to: CGPoint(x: 59.87, y: 2.84))
        p.addLine(to: CGPoint(x: 51.61, y: 5.68))
        p.closeSubpath()
        p.move(to: CGPoint(x: 4.13, y: 64.0))
        p.addLine(to: CGPoint(x: 4.13, y: 18.58))
        p.addLine(to: CGPoint(x: 7.23, y: 18.58))
        p.addLine(to: CGPoint(x: 7.23, y: 22.71))
        p.addLine(to: CGPoint(x: 9.29, y: 22.71))
        p.addLine(to: CGPoint(x: 9.29, y: 18.58))
        p.addLine(to: CGPoint(x: 12.39, y: 18.58))
        p.addLine(to: CGPoint(x: 12.39, y: 22.71))
        p.addLine(to: CGPoint(x: 14.45, y: 22.71))
        p.addLine(to: CGPoint(x: 14.45, y: 18.58))
        p.addLine(to: CGPoint(x: 17.55, y: 18.58))
        p.addLine(to: CGPoint(x: 17.55, y: 36.13))
        p.addLine(to: CGPoint(x: 21.68, y: 36.13))
        p.addLine(to: CGPoint(x: 21.68, y: 12.39))
        p.addLine(to: CGPoint(x: 25.81, y: 12.39))
        p.addLine(to: CGPoint(x: 25.81, y: 16.52))
        p.addLine(to: CGPoint(x: 28.9, y: 16.52))
        p.addLine(to: CGPoint(x: 28.9, y: 12.39))
        p.addLine(to: CGPoint(x: 33.03, y: 12.39))
        p.addLine(to: CGPoint(x: 33.03, y: 16.52))
        p.addLine(to: CGPoint(x: 36.13, y: 16.52))
        p.addLine(to: CGPoint(x: 36.13, y: 12.39))
        p.addLine(to: CGPoint(x: 40.26, y: 12.39))
        p.addLine(to: CGPoint(x: 40.26, y: 36.13))
        p.addLine(to: CGPoint(x: 44.39, y: 36.13))
        p.addLine(to: CGPoint(x: 44.39, y: 18.58))
        p.addLine(to: CGPoint(x: 47.48, y: 18.58))
        p.addLine(to: CGPoint(x: 47.48, y: 22.71))
        p.addLine(to: CGPoint(x: 49.55, y: 22.71))
        p.addLine(to: CGPoint(x: 49.55, y: 18.58))
        p.addLine(to: CGPoint(x: 52.65, y: 18.58))
        p.addLine(to: CGPoint(x: 52.65, y: 22.71))
        p.addLine(to: CGPoint(x: 54.71, y: 22.71))
        p.addLine(to: CGPoint(x: 54.71, y: 18.58))
        p.addLine(to: CGPoint(x: 57.81, y: 18.58))
        p.addLine(to: CGPoint(x: 57.81, y: 64.0))
        p.closeSubpath()
        p.move(to: CGPoint(x: 25.81, y: 64.0))
        p.addLine(to: CGPoint(x: 25.81, y: 54.71))
        p.addCurve(to: CGPoint(x: 30.97, y: 49.55), control1: CGPoint(x: 25.81, y: 51.86), control2: CGPoint(x: 28.12, y: 49.55))
        p.addCurve(to: CGPoint(x: 36.13, y: 54.71), control1: CGPoint(x: 33.82, y: 49.55), control2: CGPoint(x: 36.13, y: 51.86))
        p.addLine(to: CGPoint(x: 36.13, y: 64.0))
        p.closeSubpath()
        p.move(to: CGPoint(x: 29.42, y: 29.94))
        p.addLine(to: CGPoint(x: 32.52, y: 29.94))
        p.addLine(to: CGPoint(x: 32.52, y: 22.71))
        p.addLine(to: CGPoint(x: 29.42, y: 22.71))
        p.closeSubpath()
        p.move(to: CGPoint(x: 9.81, y: 37.16))
        p.addLine(to: CGPoint(x: 11.87, y: 37.16))
        p.addLine(to: CGPoint(x: 11.87, y: 30.97))
        p.addLine(to: CGPoint(x: 9.81, y: 30.97))
        p.closeSubpath()
        p.move(to: CGPoint(x: 50.06, y: 37.16))
        p.addLine(to: CGPoint(x: 52.13, y: 37.16))
        p.addLine(to: CGPoint(x: 52.13, y: 30.97))
        p.addLine(to: CGPoint(x: 50.06, y: 30.97))
        p.closeSubpath()
        return p
    }()

    /// estate-logo.svg: three keeps at the corners of a pyramid, its edges
    /// drawn solid.
    private static let estatePath: Path = {
        var p = Path()
        p.move(to: CGPoint(x: 13.34, y: 44.01))
        p.addLine(to: CGPoint(x: 26.63, y: 19.99))
        p.closeSubpath()
        p.move(to: CGPoint(x: 50.66, y: 44.01))
        p.addLine(to: CGPoint(x: 37.37, y: 19.99))
        p.closeSubpath()
        p.move(to: CGPoint(x: 46.01, y: 53.73))
        p.addLine(to: CGPoint(x: 17.99, y: 53.73))
        p.closeSubpath()
        p.move(to: CGPoint(x: 24.03, y: 17.94))
        p.addLine(to: CGPoint(x: 24.03, y: 4.45))
        p.addLine(to: CGPoint(x: 24.95, y: 4.45))
        p.addLine(to: CGPoint(x: 24.95, y: 5.67))
        p.addLine(to: CGPoint(x: 25.56, y: 5.67))
        p.addLine(to: CGPoint(x: 25.56, y: 4.45))
        p.addLine(to: CGPoint(x: 26.48, y: 4.45))
        p.addLine(to: CGPoint(x: 26.48, y: 5.67))
        p.addLine(to: CGPoint(x: 27.09, y: 5.67))
        p.addLine(to: CGPoint(x: 27.09, y: 4.45))
        p.addLine(to: CGPoint(x: 28.01, y: 4.45))
        p.addLine(to: CGPoint(x: 28.01, y: 9.66))
        p.addLine(to: CGPoint(x: 29.24, y: 9.66))
        p.addLine(to: CGPoint(x: 29.24, y: 2.61))
        p.addLine(to: CGPoint(x: 30.47, y: 2.61))
        p.addLine(to: CGPoint(x: 30.47, y: 3.83))
        p.addLine(to: CGPoint(x: 31.39, y: 3.83))
        p.addLine(to: CGPoint(x: 31.39, y: 2.61))
        p.addLine(to: CGPoint(x: 32.61, y: 2.61))
        p.addLine(to: CGPoint(x: 32.61, y: 3.83))
        p.addLine(to: CGPoint(x: 33.53, y: 3.83))
        p.addLine(to: CGPoint(x: 33.53, y: 2.61))
        p.addLine(to: CGPoint(x: 34.76, y: 2.61))
        p.addLine(to: CGPoint(x: 34.76, y: 9.66))
        p.addLine(to: CGPoint(x: 35.99, y: 9.66))
        p.addLine(to: CGPoint(x: 35.99, y: 4.45))
        p.addLine(to: CGPoint(x: 36.91, y: 4.45))
        p.addLine(to: CGPoint(x: 36.91, y: 5.67))
        p.addLine(to: CGPoint(x: 37.52, y: 5.67))
        p.addLine(to: CGPoint(x: 37.52, y: 4.45))
        p.addLine(to: CGPoint(x: 38.44, y: 4.45))
        p.addLine(to: CGPoint(x: 38.44, y: 5.67))
        p.addLine(to: CGPoint(x: 39.05, y: 5.67))
        p.addLine(to: CGPoint(x: 39.05, y: 4.45))
        p.addLine(to: CGPoint(x: 39.97, y: 4.45))
        p.addLine(to: CGPoint(x: 39.97, y: 17.94))
        p.closeSubpath()
        p.move(to: CGPoint(x: 30.47, y: 17.94))
        p.addLine(to: CGPoint(x: 30.47, y: 15.18))
        p.addCurve(to: CGPoint(x: 32.0, y: 13.65), control1: CGPoint(x: 30.47, y: 14.34), control2: CGPoint(x: 31.15, y: 13.65))
        p.addCurve(to: CGPoint(x: 33.53, y: 15.18), control1: CGPoint(x: 32.85, y: 13.65), control2: CGPoint(x: 33.53, y: 14.34))
        p.addLine(to: CGPoint(x: 33.53, y: 17.94))
        p.closeSubpath()
        p.move(to: CGPoint(x: 31.54, y: 7.82))
        p.addLine(to: CGPoint(x: 32.46, y: 7.82))
        p.addLine(to: CGPoint(x: 32.46, y: 5.67))
        p.addLine(to: CGPoint(x: 31.54, y: 5.67))
        p.closeSubpath()
        p.move(to: CGPoint(x: 25.71, y: 9.97))
        p.addLine(to: CGPoint(x: 26.33, y: 9.97))
        p.addLine(to: CGPoint(x: 26.33, y: 8.13))
        p.addLine(to: CGPoint(x: 25.71, y: 8.13))
        p.closeSubpath()
        p.move(to: CGPoint(x: 37.67, y: 9.97))
        p.addLine(to: CGPoint(x: 38.29, y: 9.97))
        p.addLine(to: CGPoint(x: 38.29, y: 8.13))
        p.addLine(to: CGPoint(x: 37.67, y: 8.13))
        p.closeSubpath()
        p.move(to: CGPoint(x: 0.0, y: 61.39))
        p.addLine(to: CGPoint(x: 0.0, y: 47.9))
        p.addLine(to: CGPoint(x: 0.92, y: 47.9))
        p.addLine(to: CGPoint(x: 0.92, y: 49.12))
        p.addLine(to: CGPoint(x: 1.53, y: 49.12))
        p.addLine(to: CGPoint(x: 1.53, y: 47.9))
        p.addLine(to: CGPoint(x: 2.45, y: 47.9))
        p.addLine(to: CGPoint(x: 2.45, y: 49.12))
        p.addLine(to: CGPoint(x: 3.07, y: 49.12))
        p.addLine(to: CGPoint(x: 3.07, y: 47.9))
        p.addLine(to: CGPoint(x: 3.99, y: 47.9))
        p.addLine(to: CGPoint(x: 3.99, y: 53.11))
        p.addLine(to: CGPoint(x: 5.21, y: 53.11))
        p.addLine(to: CGPoint(x: 5.21, y: 46.06))
        p.addLine(to: CGPoint(x: 6.44, y: 46.06))
        p.addLine(to: CGPoint(x: 6.44, y: 47.28))
        p.addLine(to: CGPoint(x: 7.36, y: 47.28))
        p.addLine(to: CGPoint(x: 7.36, y: 46.06))
        p.addLine(to: CGPoint(x: 8.59, y: 46.06))
        p.addLine(to: CGPoint(x: 8.59, y: 47.28))
        p.addLine(to: CGPoint(x: 9.51, y: 47.28))
        p.addLine(to: CGPoint(x: 9.51, y: 46.06))
        p.addLine(to: CGPoint(x: 10.73, y: 46.06))
        p.addLine(to: CGPoint(x: 10.73, y: 53.11))
        p.addLine(to: CGPoint(x: 11.96, y: 53.11))
        p.addLine(to: CGPoint(x: 11.96, y: 47.9))
        p.addLine(to: CGPoint(x: 12.88, y: 47.9))
        p.addLine(to: CGPoint(x: 12.88, y: 49.12))
        p.addLine(to: CGPoint(x: 13.5, y: 49.12))
        p.addLine(to: CGPoint(x: 13.5, y: 47.9))
        p.addLine(to: CGPoint(x: 14.42, y: 47.9))
        p.addLine(to: CGPoint(x: 14.42, y: 49.12))
        p.addLine(to: CGPoint(x: 15.03, y: 49.12))
        p.addLine(to: CGPoint(x: 15.03, y: 47.9))
        p.addLine(to: CGPoint(x: 15.95, y: 47.9))
        p.addLine(to: CGPoint(x: 15.95, y: 61.39))
        p.closeSubpath()
        p.move(to: CGPoint(x: 6.44, y: 61.39))
        p.addLine(to: CGPoint(x: 6.44, y: 58.63))
        p.addCurve(to: CGPoint(x: 7.97, y: 57.1), control1: CGPoint(x: 6.44, y: 57.79), control2: CGPoint(x: 7.13, y: 57.1))
        p.addCurve(to: CGPoint(x: 9.51, y: 58.63), control1: CGPoint(x: 8.82, y: 57.1), control2: CGPoint(x: 9.51, y: 57.79))
        p.addLine(to: CGPoint(x: 9.51, y: 61.39))
        p.closeSubpath()
        p.move(to: CGPoint(x: 7.51, y: 51.27))
        p.addLine(to: CGPoint(x: 8.43, y: 51.27))
        p.addLine(to: CGPoint(x: 8.43, y: 49.12))
        p.addLine(to: CGPoint(x: 7.51, y: 49.12))
        p.closeSubpath()
        p.move(to: CGPoint(x: 1.69, y: 53.42))
        p.addLine(to: CGPoint(x: 2.3, y: 53.42))
        p.addLine(to: CGPoint(x: 2.3, y: 51.58))
        p.addLine(to: CGPoint(x: 1.69, y: 51.58))
        p.closeSubpath()
        p.move(to: CGPoint(x: 13.65, y: 53.42))
        p.addLine(to: CGPoint(x: 14.26, y: 53.42))
        p.addLine(to: CGPoint(x: 14.26, y: 51.58))
        p.addLine(to: CGPoint(x: 13.65, y: 51.58))
        p.closeSubpath()
        p.move(to: CGPoint(x: 48.05, y: 61.39))
        p.addLine(to: CGPoint(x: 48.05, y: 47.9))
        p.addLine(to: CGPoint(x: 48.97, y: 47.9))
        p.addLine(to: CGPoint(x: 48.97, y: 49.12))
        p.addLine(to: CGPoint(x: 49.58, y: 49.12))
        p.addLine(to: CGPoint(x: 49.58, y: 47.9))
        p.addLine(to: CGPoint(x: 50.5, y: 47.9))
        p.addLine(to: CGPoint(x: 50.5, y: 49.12))
        p.addLine(to: CGPoint(x: 51.12, y: 49.12))
        p.addLine(to: CGPoint(x: 51.12, y: 47.9))
        p.addLine(to: CGPoint(x: 52.04, y: 47.9))
        p.addLine(to: CGPoint(x: 52.04, y: 53.11))
        p.addLine(to: CGPoint(x: 53.27, y: 53.11))
        p.addLine(to: CGPoint(x: 53.27, y: 46.06))
        p.addLine(to: CGPoint(x: 54.49, y: 46.06))
        p.addLine(to: CGPoint(x: 54.49, y: 47.28))
        p.addLine(to: CGPoint(x: 55.41, y: 47.28))
        p.addLine(to: CGPoint(x: 55.41, y: 46.06))
        p.addLine(to: CGPoint(x: 56.64, y: 46.06))
        p.addLine(to: CGPoint(x: 56.64, y: 47.28))
        p.addLine(to: CGPoint(x: 57.56, y: 47.28))
        p.addLine(to: CGPoint(x: 57.56, y: 46.06))
        p.addLine(to: CGPoint(x: 58.79, y: 46.06))
        p.addLine(to: CGPoint(x: 58.79, y: 53.11))
        p.addLine(to: CGPoint(x: 60.01, y: 53.11))
        p.addLine(to: CGPoint(x: 60.01, y: 47.9))
        p.addLine(to: CGPoint(x: 60.93, y: 47.9))
        p.addLine(to: CGPoint(x: 60.93, y: 49.12))
        p.addLine(to: CGPoint(x: 61.55, y: 49.12))
        p.addLine(to: CGPoint(x: 61.55, y: 47.9))
        p.addLine(to: CGPoint(x: 62.47, y: 47.9))
        p.addLine(to: CGPoint(x: 62.47, y: 49.12))
        p.addLine(to: CGPoint(x: 63.08, y: 49.12))
        p.addLine(to: CGPoint(x: 63.08, y: 47.9))
        p.addLine(to: CGPoint(x: 64.0, y: 47.9))
        p.addLine(to: CGPoint(x: 64.0, y: 61.39))
        p.closeSubpath()
        p.move(to: CGPoint(x: 54.49, y: 61.39))
        p.addLine(to: CGPoint(x: 54.49, y: 58.63))
        p.addCurve(to: CGPoint(x: 56.03, y: 57.1), control1: CGPoint(x: 54.49, y: 57.79), control2: CGPoint(x: 55.18, y: 57.1))
        p.addCurve(to: CGPoint(x: 57.56, y: 58.63), control1: CGPoint(x: 56.87, y: 57.1), control2: CGPoint(x: 57.56, y: 57.79))
        p.addLine(to: CGPoint(x: 57.56, y: 61.39))
        p.closeSubpath()
        p.move(to: CGPoint(x: 55.57, y: 51.27))
        p.addLine(to: CGPoint(x: 56.49, y: 51.27))
        p.addLine(to: CGPoint(x: 56.49, y: 49.12))
        p.addLine(to: CGPoint(x: 55.57, y: 49.12))
        p.closeSubpath()
        p.move(to: CGPoint(x: 49.74, y: 53.42))
        p.addLine(to: CGPoint(x: 50.35, y: 53.42))
        p.addLine(to: CGPoint(x: 50.35, y: 51.58))
        p.addLine(to: CGPoint(x: 49.74, y: 51.58))
        p.closeSubpath()
        p.move(to: CGPoint(x: 61.7, y: 53.42))
        p.addLine(to: CGPoint(x: 62.31, y: 53.42))
        p.addLine(to: CGPoint(x: 62.31, y: 51.58))
        p.addLine(to: CGPoint(x: 61.7, y: 51.58))
        p.closeSubpath()
        p.move(to: CGPoint(x: 27.64, y: 20.54))
        p.addLine(to: CGPoint(x: 14.35, y: 44.57))
        p.addCurve(to: CGPoint(x: 12.79, y: 45.02), control1: CGPoint(x: 14.04, y: 45.13), control2: CGPoint(x: 13.34, y: 45.33))
        p.addLine(to: CGPoint(x: 12.79, y: 45.02))
        p.addCurve(to: CGPoint(x: 12.34, y: 43.46), control1: CGPoint(x: 12.23, y: 44.71), control2: CGPoint(x: 12.03, y: 44.01))
        p.addLine(to: CGPoint(x: 25.63, y: 19.43))
        p.addCurve(to: CGPoint(x: 27.19, y: 18.98), control1: CGPoint(x: 25.93, y: 18.87), control2: CGPoint(x: 26.63, y: 18.67))
        p.addLine(to: CGPoint(x: 27.19, y: 18.98))
        p.addCurve(to: CGPoint(x: 27.64, y: 20.54), control1: CGPoint(x: 27.75, y: 19.29), control2: CGPoint(x: 27.95, y: 19.99))
        p.closeSubpath()
        p.move(to: CGPoint(x: 38.37, y: 19.43))
        p.addLine(to: CGPoint(x: 51.66, y: 43.46))
        p.addCurve(to: CGPoint(x: 51.21, y: 45.02), control1: CGPoint(x: 51.97, y: 44.01), control2: CGPoint(x: 51.77, y: 44.71))
        p.addLine(to: CGPoint(x: 51.21, y: 45.02))
        p.addCurve(to: CGPoint(x: 49.65, y: 44.57), control1: CGPoint(x: 50.66, y: 45.33), control2: CGPoint(x: 49.96, y: 45.13))
        p.addLine(to: CGPoint(x: 36.36, y: 20.54))
        p.addCurve(to: CGPoint(x: 36.81, y: 18.98), control1: CGPoint(x: 36.05, y: 19.99), control2: CGPoint(x: 36.25, y: 19.29))
        p.addLine(to: CGPoint(x: 36.81, y: 18.98))
        p.addCurve(to: CGPoint(x: 38.37, y: 19.43), control1: CGPoint(x: 37.37, y: 18.67), control2: CGPoint(x: 38.07, y: 18.87))
        p.closeSubpath()
        p.move(to: CGPoint(x: 17.99, y: 52.58))
        p.addLine(to: CGPoint(x: 46.01, y: 52.58))
        p.addCurve(to: CGPoint(x: 47.16, y: 53.73), control1: CGPoint(x: 46.64, y: 52.58), control2: CGPoint(x: 47.16, y: 53.09))
        p.addLine(to: CGPoint(x: 47.16, y: 53.73))
        p.addCurve(to: CGPoint(x: 46.01, y: 54.88), control1: CGPoint(x: 47.16, y: 54.36), control2: CGPoint(x: 46.64, y: 54.88))
        p.addLine(to: CGPoint(x: 17.99, y: 54.88))
        p.addCurve(to: CGPoint(x: 16.84, y: 53.73), control1: CGPoint(x: 17.36, y: 54.88), control2: CGPoint(x: 16.84, y: 54.36))
        p.addLine(to: CGPoint(x: 16.84, y: 53.73))
        p.addCurve(to: CGPoint(x: 17.99, y: 52.58), control1: CGPoint(x: 16.84, y: 53.09), control2: CGPoint(x: 17.36, y: 52.58))
        p.closeSubpath()
        return p
    }()
}

/// A `BrandGlyph` as a `Shape`, for the spots that fill it with a color of
/// their own (the Live Activity's tile) rather than the foreground style.
public struct BrandGlyphShape: Shape {
    public var glyph: BrandGlyph

    public init(_ glyph: BrandGlyph) {
        self.glyph = glyph
    }

    public func path(in rect: CGRect) -> Path {
        glyph.path(in: rect)
    }
}
