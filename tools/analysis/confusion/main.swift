import Foundation

// Cross-validated confusion matrix of your own calibration, with and without the "bumps" (noise) class.
// Rows are the zone you tapped, columns the zone the model read.
let ds = Store(directory: URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)).loadDataset()
let S = ds.samples
let X = S.map { Features.extract(g: $0.g, a: $0.a) }
let aug = S.map { Augment.variants(of: $0) }
for (title, keep) in [("with bumps", S.map { _ in true }), ("zones only", S.map { $0.label != noiseLabel })] {
    let idx = S.indices.filter { keep[$0] }
    let r = Evaluator.evaluate(X: idx.map { X[$0] }, labels: idx.map { S[$0].label }, grid: ds.grid, augmented: idx.map { aug[$0] })
    print("== \(title): best \(r.best), accuracy \(r.scores.map { "\($0.kind)=\(String(format: "%.0f%%", 100 * ($0.accuracy[Layouts.full] ?? 0)))" })")
    print("rows = tapped, columns = read as:", r.labels)
    for (l, row) in zip(r.labels, r.confusion ?? []) { print(l, row) }
}
