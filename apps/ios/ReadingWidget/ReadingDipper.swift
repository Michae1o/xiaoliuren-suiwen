import SwiftUI

/// 斗口四星、斗柄三星。小尺寸下拉开星距，让天枢和摇光的星芒仍可辨认。
struct ReadingDipper: View {
    let size: CGFloat
    let tint: Color
    var illuminated = false
    var interrupted = false
    var starAssetPrefix: String? = nil
    var highlightedStar: Int? = nil

    private static let stars = [
        CGPoint(x: 0.925, y: 0.405), CGPoint(x: 0.86, y: 0.69),
        CGPoint(x: 0.59, y: 0.72), CGPoint(x: 0.52, y: 0.49),
        CGPoint(x: 0.375, y: 0.36), CGPoint(x: 0.23, y: 0.275),
        CGPoint(x: 0.08, y: 0.365)
    ]

    private func point(_ index: Int) -> CGPoint {
        let star = Self.stars[index]
        return CGPoint(x: star.x * size, y: star.y * size)
    }

    var body: some View {
        let usesStarSprites = starAssetPrefix != nil
        let lineWidth = max(0.65, size * (usesStarSprites ? 0.0175 : 0.026))

        ZStack(alignment: .topLeading) {
            Path { path in
                path.move(to: point(0))
                for i in 1...3 { path.addLine(to: point(i)) }
                path.closeSubpath()
                path.move(to: point(3))
                for i in 4...6 {
                    if interrupted && i == 5 {
                        path.move(to: point(i))
                    } else {
                        path.addLine(to: point(i))
                    }
                }
            }
            .strokedPath(StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round))
            .fill(tint, style: FillStyle(antialiased: true))
            .opacity(usesStarSprites ? (illuminated ? 0.74 : 0.55) : (illuminated ? 0.94 : 0.62))
            ForEach(Self.stars.indices, id: \.self) { index in
                let pole = index == 0 || index == 6
                let diameter = size * (pole ? 0.127 : 0.092)
                let highlighted = index == highlightedStar
                Group {
                    if let starAssetPrefix {
                        let restingOpacity = illuminated || pole ? 0.88 : 0.74
                        Image(starAssetPrefix + (pole ? "Flare" : "Point"))
                            .renderingMode(.original)
                            .resizable()
                            .frame(width: diameter * 3, height: diameter * 3)
                            .opacity(highlighted ? 1 : restingOpacity)
                    } else {
                        ZStack {
                            Circle()
                                .fill(RadialGradient(colors: [tint.opacity(0.68), tint.opacity(0)],
                                                     center: .center, startRadius: 0, endRadius: diameter * 1.5))
                                .frame(width: diameter * 3, height: diameter * 3)
                                .opacity(illuminated || pole ? 1 : 0.48)
                            if pole {
                                DipperFlare().fill(tint)
                                    .frame(width: diameter * 1.65, height: diameter * 2.15)
                            }
                            Circle().fill(tint).frame(width: diameter, height: diameter)
                            Circle().fill(.white.opacity(illuminated || pole ? 1 : 0.65))
                                .frame(width: diameter * 0.57, height: diameter * 0.57)
                        }
                    }
                }
                .scaleEffect(highlighted ? 1.12 : 1)
                .position(point(index))
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

private struct DipperFlare: Shape {
    func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        var path = Path()
        path.move(to: CGPoint(x: rect.midX, y: rect.minY))
        path.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.midY), control: center)
        path.addQuadCurve(to: CGPoint(x: rect.midX, y: rect.maxY), control: center)
        path.addQuadCurve(to: CGPoint(x: rect.minX, y: rect.midY), control: center)
        path.addQuadCurve(to: CGPoint(x: rect.midX, y: rect.minY), control: center)
        return path
    }
}
