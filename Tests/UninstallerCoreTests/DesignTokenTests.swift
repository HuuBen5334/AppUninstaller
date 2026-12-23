import Foundation
import Testing

/// Views take every size, font and color from DesignTokens.swift.
@Suite struct DesignTokenTests {
    private static let banned: [(pattern: String, advice: String)] = [
        (#"\.padding\([^)]*[1-9]"#, "use Space"),
        (#"spacing:\s*[1-9]"#, "use Space"),
        (#"minLength:\s*[1-9]"#, "use Space"),
        (#"\b(min|ideal|max|width|height|minWidth|maxWidth|minHeight|maxHeight|size|cornerRadius|radius):\s*[1-9]"#, "use Size"),
        (#"\.(font|foregroundStyle|foregroundColor|tint|bold|fontWeight)\("#, "use .text(role, ink)"),
        (#"\b(Color|NSColor|Font)\b"#, "use Ink or TextRole"),
        (#"\.opacity\(\s*0?\.\d"#, "use a named opacity"),
        (#"duration:\s*[0-9.]"#, "use Motion"),
        (#"\.(shadow|fixedSize)\("#, "not used: shadows add chrome, and fixedSize can push the window's content out of view"),
    ]

    private static func violations(in source: String) -> [String] {
        source.split(separator: "\n", omittingEmptySubsequences: false).enumerated().flatMap { index, line in
            banned.filter { line.range(of: $0.pattern, options: .regularExpression) != nil }
                .map { "line \(index + 1): \($0.advice): \(line.trimmingCharacters(in: .whitespaces))" }
        }
    }

    @Test func viewsUseOnlyTokens() throws {
        let sources = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent("../../Sources/AppUninstaller").standardizedFileURL
        let files = try FileManager.default.contentsOfDirectory(atPath: sources.path)
            .filter { $0.hasSuffix(".swift") && $0 != "DesignTokens.swift" }
        #expect(files.count > 5)
        for file in files {
            let found = Self.violations(in: try String(contentsOf: sources.appendingPathComponent(file), encoding: .utf8))
            #expect(found.isEmpty, "\(file): \(found.joined(separator: "; "))")
        }
    }

    @Test(arguments: [
        ".padding(12)", ".padding(.horizontal, 16)", "HStack(spacing: 6)", ".font(.title)", ".foregroundStyle(.red)",
        ".frame(width: 20)", "Color(red: 1, green: 0, blue: 0)", ".fixedSize(horizontal: false, vertical: true)", ".opacity(0.3)",
    ])
    func oneOffValuesAreCaught(line: String) {
        #expect(!Self.violations(in: line).isEmpty)
    }
}
