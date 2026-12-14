ximport Charts
import SwiftUI

struct ContentView: View {
    private static let maxSum = 10_000_000
    private static let axisMax = ceil(3 * log10(Double(maxSum)))
    @State private var triples = [ABC.Triple]()
    @State private var nonHits: Int?
    @State private var dots: (image: CGImage, count: Int)?

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 16) {
                Text("Sum vs. radical · c ≤ \(Self.maxSum)")
                    .font(.title2.bold())
                if let nonHits {
                    Text("\(nonHits) coprime non-hits").font(.subheadline)
                }
                HStack {
                    Label("\(triples.count) hits", systemImage: "circle.fill")
                        .foregroundStyle(.teal)
                    if let dots {
                        Label("\(dots.count) sampled non-hits", systemImage: "circle.fill")
                            .foregroundStyle(.secondary)
                    } else {
                        ProgressView("Plotting non-hits…")
                    }
                }
                .font(.caption)
                Chart {
                    ForEach([0.0, Self.axisMax], id: \.self) { value in
                        LineMark(x: .value("Log radical", value), y: .value("Log sum", value))
                            .foregroundStyle(.secondary)
                            .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                    }
                    ForEach(triples.indices, id: \.self) { index in
                        let hit = triples[index]
                        PointMark(
                            x: .value("Log radical", log10(Double(hit.radical))),
                            y: .value("Log sum", log10(Double(hit.c)))
                        )
                        .symbolSize(65)
                        .foregroundStyle(.teal)
                        .accessibilityLabel("a = \(hit.a), b = \(hit.b)")
                        .accessibilityValue("Radical \(hit.radical), sum \(hit.c)")
                    }
                }
                .chartXScale(domain: 0...Self.axisMax, range: .plotDimension(padding: 0))
                .chartYScale(domain: 0...Self.axisMax, range: .plotDimension(padding: 0))
                .chartBackground { proxy in
                    GeometryReader { geometry in
                        if let dots, let anchor = proxy.plotFrame {
                            let frame = geometry[anchor]
                            Image(decorative: dots.image, scale: 1)
                                .resizable()
                                .frame(width: frame.width, height: frame.height)
                                .position(x: frame.midX, y: frame.midY)
                        }
                    }
                }
                .task {
                    guard dots == nil else { return }
                    let limit = Self.maxSum
                    let (search, hits) = await Task.detached {
                        let search = ABC(maxSum: limit)
                        return (search, search.triples())
                    }.value
                    triples = hits
                    nonHits = search.pairCount - hits.count
                    dots = try? await search.nonHitDots()
                }
                .chartPlotStyle { plot in
                    plot.aspectRatio(1, contentMode: .fit)
                }
                .chartXAxisLabel("log₁₀(rad(abc))", alignment: .center)
                .chartYAxisLabel("log₁₀(a + b)", position: .leading, alignment: .center)
                .frame(maxWidth: 600)

                Divider()
                Text("\(triples.count) hits ranked by quality")
                    .font(.headline)
                ForEach(triples.indices, id: \.self) { index in
                    let hit = triples[index]
                    VStack(alignment: .leading, spacing: 4) {
                        Text("#\(index + 1)  Quality \(hit.quality, specifier: "%.6f")")
                            .font(.headline)
                        Text("a = \(hit.a), b = \(hit.b), c = \(hit.c), rad(abc) = \(hit.radical)")
                    }
                    .monospacedDigit()
                }
            }
            .padding()
        }
    }
}

#Preview {
    ContentView()
}
