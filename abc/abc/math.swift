import Dispatch
import Synchronization

nonisolated struct ABC: Sendable {
    struct Triple: Sendable {
        let a, b, radical: Int
        var c: Int { a + b }
        var quality: Double { log(Double(c)) / log(Double(radical)) }
    }

    let pairCount: Int
    private let limit: Int
    private let radicals: [Int]
    private let candidates: [Int]

    init(maxSum: Int) {
        let limit = max(1, maxSum)
        self.limit = limit

        // Each prime contributes exactly once to every multiple.
        var table = Array(repeating: 1, count: limit + 1)
        var phi = Array(0...limit)
        for p in 2..<table.count where table[p] == 1 {
            for multiple in stride(from: p, to: table.count, by: p) {
                table[multiple] *= p
                phi[multiple] -= phi[multiple] / p
            }
        }
        // Each c > 2 has phi(c)/2 coprime pairs with a < b.
        pairCount = phi.dropFirst(3).reduce(0, +) / 2
        radicals = table
        candidates = (1..<limit).filter { table[$0] <= limit / table[$0] }.sorted { table[$0] < table[$1] }
    }

    private func matches(sums: Range<Int>) -> [Triple] {
        var hits = [Triple]()
        for c in sums {
            // For coprime a and b, rad(abc) = rad(a) * rad(b) * rad(c).
            let budget = c / radicals[c]
            guard budget > 1 else { continue }
            // The smaller radical cannot exceed sqrt(budget). Either term can have it.
            for x in candidates {
                let rx = radicals[x]
                if rx * rx > budget { break }
                let y = c - x
                guard y > 0 else { continue }
                let ry = radicals[y]
                guard rx < ry, ry <= budget / rx, isCoprime(a: x, b: y) else { continue }
                hits.append(Triple(a: min(x, y), b: max(x, y), radical: rx * ry * radicals[c]))
            }
        }
        return hits
    }

    func triples() -> [Triple] {
        let end = limit + 1
        var hits: [Triple]
        if limit < 1000 {
            hits = matches(sums: 2..<end)
        } else {
            let results = Mutex<[Triple]>([])
            let chunks = 8
            let size = (end + chunks - 1) / chunks
            DispatchQueue.concurrentPerform(iterations: chunks) { i in
                let start = max(2, i * size)
                let stop = min(end, (i + 1) * size)
                let local = matches(sums: start..<stop)
                results.withLock { $0.append(contentsOf: local) }
            }
            hits = results.withLock { $0 }
        }
        return hits.sorted {
            if $0.quality != $1.quality { return $0.quality > $1.quality }
            return ($0.a, $0.b) < ($1.a, $1.b)
        }
    }
}

private nonisolated func isCoprime(a: Int, b: Int) -> Bool {
    var x = a
    var y = b
    while y != 0 {
        (x, y) = (y, x % y)
    }
    return x == 1
}

import Foundation
import CoreGraphics

extension ABC {
    // rad(abc) <= abc <= c³.
    nonisolated var axisMax: Double { max(1, ceil(3 * log10(Double(limit)))) }

    @concurrent
    func nonHitDots() async throws -> (image: CGImage, count: Int) {
        let side = 900
        let scale = Double(side - 1) / axisMax
        let logs = radicals.map { log10(Double($0)) * scale }
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        let offsets = [-side, -1, 0, 1, side]
        var count = 0
        var seed: UInt64 = 12345
        for c in 3..<max(3, limit + 1) {
            try Task.checkCancellation()
            let y = side - 1 - Int((log10(Double(c)) * scale).rounded())
            // Stratify by sum so small sums remain visible on the log scale.
            let pairs = (c - 1) / 2
            let samples = min(pairs, max(4, 1_000_000 / c))
            for i in 0..<samples {
                seed = seed &* 6364136223846793005 &+ 1
                let low = i * pairs / samples
                let high = (i + 1) * pairs / samples
                let a = 1 + low + Int(seed >> 32) % (high - low)
                let b = c - a
                guard isCoprime(a: a, b: b),
                      radicals[a] * radicals[b] > c / radicals[c] else { continue }
                count += 1
                let x = Int((logs[a] + logs[b] + logs[c]).rounded())
                // Draw a small cross so isolated points survive downsampling.
                let center = y * side + x
                if pixels[4 * center + 3] >= 200 { continue }
                for delta in offsets {
                    let offset = 4 * (center + delta)
                    guard offset >= 0, offset < pixels.count,
                          pixels[offset + 3] < 200 else { continue }
                    for channel in 0..<3 { pixels[offset + channel] += 36 }
                    pixels[offset + 3] += 72
                }
            }
        }
        let provider = CGDataProvider(data: Data(pixels) as CFData)!
        let image = CGImage(width: side, height: side, bitsPerComponent: 8,
                            bitsPerPixel: 32, bytesPerRow: side * 4,
                            space: CGColorSpaceCreateDeviceRGB(),
                            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                            provider: provider, decode: nil, shouldInterpolate: true,
                            intent: .defaultIntent)!
        return (image, count)
    }
}
