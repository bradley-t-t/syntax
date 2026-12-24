// swift-tools-version: 6.0
import PackageDescription

/// Vendored because the manifests of these four drop `src/scanner.c` when they are built as a dependency,
/// and the app then fails to link.
func vendored(_ name: String, sources: [String] = ["src/parser.c", "src/scanner.c"], exclude: [String] = []) -> Target {
    .target(
        name: name,
        path: "vendor/\(name)",
        exclude: ["LICENSE"] + exclude,
        sources: sources,
        publicHeadersPath: "include",
        cSettings: [.headerSearchPath("src")]
    )
}

let package = Package(
    name: "Grammars",
    platforms: [.macOS(.v15)],
    products: [
        .library(name: "Grammars", targets: ["Grammars"]),
    ],
    dependencies: [
        .package(url: "https://github.com/tree-sitter/swift-tree-sitter", exact: "0.10.0"),
        .package(url: "https://github.com/tree-sitter/tree-sitter", exact: "0.25.10"),
        .package(url: "https://github.com/alex-pinkus/tree-sitter-swift", exact: "0.7.4-with-generated-files"),
        .package(url: "https://github.com/tree-sitter/tree-sitter-typescript", exact: "0.23.2"),
        .package(url: "https://github.com/tree-sitter/tree-sitter-html", exact: "0.23.2"),
        .package(url: "https://github.com/tree-sitter/tree-sitter-json", exact: "0.24.8"),
        .package(url: "https://github.com/tree-sitter-grammars/tree-sitter-markdown", exact: "0.5.4"),
        .package(url: "https://github.com/tree-sitter/tree-sitter-bash", exact: "0.25.1"),
        .package(url: "https://github.com/DerekStride/tree-sitter-sql", revision: "2d088525f3f986108d969dab526a0d7129281e24"),
        .package(url: "https://github.com/tree-sitter-grammars/tree-sitter-toml", exact: "0.7.0"),
        .package(url: "https://github.com/tree-sitter-grammars/tree-sitter-xml", exact: "0.7.0"),
    ],
    targets: [
        .target(
            name: "Grammars",
            dependencies: [
                "SyntaxArena", "TreeSitterJavaScript", "TreeSitterCSS", "TreeSitterPython", "TreeSitterYAML",
                .product(name: "SwiftTreeSitter", package: "swift-tree-sitter"),
                .product(name: "TreeSitter", package: "tree-sitter"),
                .product(name: "TreeSitterSwift", package: "tree-sitter-swift"),
                .product(name: "TreeSitterTypeScript", package: "tree-sitter-typescript"),
                .product(name: "TreeSitterHTML", package: "tree-sitter-html"),
                .product(name: "TreeSitterJSON", package: "tree-sitter-json"),
                .product(name: "TreeSitterMarkdown", package: "tree-sitter-markdown"),
                .product(name: "TreeSitterBash", package: "tree-sitter-bash"),
                .product(name: "TreeSitterSql", package: "tree-sitter-sql"),
                .product(name: "TreeSitterTOML", package: "tree-sitter-toml"),
                .product(name: "TreeSitterXML", package: "tree-sitter-xml"),
            ]
        ),
        .target(name: "SyntaxArena", dependencies: [.product(name: "TreeSitter", package: "tree-sitter")]),
        vendored("TreeSitterJavaScript"),
        vendored("TreeSitterCSS"),
        // Its scanner differs from the original: it saves an indent only when both its bytes fit, because half of one
        // ends the app inside a string more than 510 levels deep.
        vendored("TreeSitterPython"),
        // Its scanner differs from the original: it counts rows and columns in 32 bits, because 16 lose all color
        // after line 32,767.
        vendored("TreeSitterYAML", exclude: ["src/schema.core.c"]),
    ],
    cLanguageStandard: .c11
)
