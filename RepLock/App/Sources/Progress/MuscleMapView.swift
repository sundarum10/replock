import SwiftUI
import RepLockCore

/// Front and back body map, each muscle shaded by working sets this week,
/// with the 10 to 20 sets a week guideline: grey none, orange under 10, green 10 to 20, red over 20.
struct MuscleMapView: View {
    let sets: [Muscle: Int]

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 24) {
                figure(title: "Front", regions: Self.front)
                figure(title: "Back", regions: Self.back)
            }
            .frame(maxWidth: .infinity)
            legend
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Muscle map, working sets this week")
        .accessibilityValue(accessibilitySummary)
    }

    private func figure(title: String, regions: [Region]) -> some View {
        VStack(spacing: 4) {
            GeometryReader { geo in
                let sx = geo.size.width / 100, sy = geo.size.height / 200
                ZStack(alignment: .topLeading) {
                    ForEach(Array(regions.enumerated()), id: \.offset) { _, r in
                        shape(r.kind)
                            .fill(color(for: r.muscle))
                            .overlay(shape(r.kind).stroke(Color.primary.opacity(0.15), lineWidth: 0.5))
                            .frame(width: r.rect.width * sx, height: r.rect.height * sy)
                            .offset(x: r.rect.minX * sx, y: r.rect.minY * sy)
                    }
                }
            }
            .aspectRatio(0.5, contentMode: .fit)
            .frame(maxHeight: 220)
            Text(title).font(.caption).foregroundStyle(.secondary)
        }
    }

    private var legend: some View {
        HStack(spacing: 12) {
            legendItem(.gray.opacity(0.25), "0")
            legendItem(.orange.opacity(0.7), "1–9")
            legendItem(.green.opacity(0.8), "10–20")
            legendItem(.red.opacity(0.75), "20+")
        }
        .font(.caption2)
        .foregroundStyle(.secondary)
    }

    private func legendItem(_ color: Color, _ label: String) -> some View {
        HStack(spacing: 4) {
            Circle().fill(color).frame(width: 8, height: 8)
            Text(label)
        }
    }

    private func color(for muscle: Muscle?) -> Color {
        guard let muscle else { return Color.gray.opacity(0.12) }
        let n = sets[muscle, default: 0]
        switch n {
        case 0: return Color.gray.opacity(0.25)
        case 1..<10: return Color.orange.opacity(0.3 + 0.5 * Double(n) / 10)
        case 10...20: return Color.green.opacity(0.8)
        default: return Color.red.opacity(0.75)
        }
    }

    private func shape(_ kind: Region.Kind) -> AnyShape {
        switch kind {
        case .ellipse: AnyShape(Ellipse())
        case .capsule: AnyShape(Capsule())
        case .rounded: AnyShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
        }
    }

    private var accessibilitySummary: String {
        let trained = sets.filter { $0.value > 0 }.sorted { $0.value > $1.value }
        guard !trained.isEmpty else { return "No sets this week" }
        return trained.map { "\($0.key.displayName) \($0.value)" }.joined(separator: ", ")
    }

    // MARK: Layout in a 100 × 200 design space. A nil muscle is neutral (head, hands, shins).

    struct Region {
        enum Kind { case ellipse, capsule, rounded }
        let muscle: Muscle?
        let rect: CGRect
        let kind: Kind
        init(_ muscle: Muscle?, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ kind: Kind = .rounded) {
            self.muscle = muscle
            self.rect = CGRect(x: x, y: y, width: w, height: h)
            self.kind = kind
        }
    }

    static let front: [Region] = [
        Region(nil, 40, 0, 20, 22, .ellipse),
        Region(.neck, 44, 21, 12, 8),
        Region(.sideDelts, 15, 31, 9, 14, .ellipse), Region(.sideDelts, 76, 31, 9, 14, .ellipse),
        Region(.frontDelts, 22, 29, 14, 15, .ellipse), Region(.frontDelts, 64, 29, 14, 15, .ellipse),
        Region(.chest, 33, 31, 16, 19), Region(.chest, 51, 31, 16, 19),
        Region(.biceps, 17, 46, 11, 24, .capsule), Region(.biceps, 72, 46, 11, 24, .capsule),
        Region(.forearms, 12, 71, 10, 28, .capsule), Region(.forearms, 78, 71, 10, 28, .capsule),
        Region(.obliques, 33, 52, 7, 34, .capsule), Region(.obliques, 60, 52, 7, 34, .capsule),
        Region(.abs, 41, 52, 18, 38),
        Region(.abductors, 26, 92, 6, 22, .capsule), Region(.abductors, 68, 92, 6, 22, .capsule),
        Region(.quads, 32, 92, 14, 50, .capsule), Region(.quads, 54, 92, 14, 50, .capsule),
        Region(.adductors, 46, 94, 8, 28, .capsule),
        Region(nil, 33, 146, 11, 46, .capsule), Region(nil, 56, 146, 11, 46, .capsule),
    ]

    static let back: [Region] = [
        Region(nil, 40, 0, 20, 22, .ellipse),
        Region(.traps, 35, 21, 30, 14, .ellipse),
        Region(.rearDelts, 20, 29, 15, 15, .ellipse), Region(.rearDelts, 65, 29, 15, 15, .ellipse),
        Region(.upperBack, 34, 34, 32, 16),
        Region(.triceps, 17, 46, 11, 24, .capsule), Region(.triceps, 72, 46, 11, 24, .capsule),
        Region(nil, 12, 71, 10, 28, .capsule), Region(nil, 78, 71, 10, 28, .capsule),
        Region(.lats, 30, 50, 13, 30), Region(.lats, 57, 50, 13, 30),
        Region(.lowerBack, 43, 51, 14, 38),
        Region(.glutes, 32, 89, 17, 20, .ellipse), Region(.glutes, 51, 89, 17, 20, .ellipse),
        Region(.hamstrings, 32, 110, 14, 34, .capsule), Region(.hamstrings, 54, 110, 14, 34, .capsule),
        Region(.calves, 33, 148, 11, 36, .capsule), Region(.calves, 56, 148, 11, 36, .capsule),
    ]
}
