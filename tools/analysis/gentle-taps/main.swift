import Foundation

// What happens when you tap more gently than you did during calibration?
// Each calibration tap is scaled down around its pre-tap level (same shape, less force) and classified by a
// model trained on every other tap (leave-one-out), so no tap is judged by a model that has seen it.
let ds = Store(directory: URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)).loadDataset()
let S = ds.samples
let X = S.map { Features.extract(g: $0.g, a: $0.a) }
let aug = S.map { Augment.variants(of: $0) }
let labels = S.map(\.label)

func gentler(_ s: TapSample, _ k: Double) -> [Double] {
    func scale(_ m: [[Double]]) -> [[Double]] {
        let base = (0..<3).map { ax in m.prefix(20).map { $0[ax] }.reduce(0, +) / 20 }
        return m.map { r in (0..<3).map { base[$0] + (r[$0] - base[$0]) * k } }
    }
    return Features.extract(g: scale(s.g), a: scale(s.a))
}

for zone in Array(Set(labels)).filter({ $0 != noiseLabel }).sorted() {
    var line = "\(zone):"
    for k in [1.0, 0.7, 0.5, 0.35] {
        var counts: [String: Int] = [:]
        for t in S.indices where labels[t] == zone {
            let train = S.indices.filter { $0 != t }
            let p = fitPredict(.logreg, X: train.map { X[$0] }, labels: train.map { labels[$0] }, test: [gentler(S[t], k)],
                               augmented: train.map { aug[$0] })[0]
            counts[p, default: 0] += 1
        }
        line += "  force x\(k): " + counts.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" }.joined(separator: ",")
    }
    print(line)
}
