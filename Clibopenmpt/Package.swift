// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Clibopenmpt",
    products: [
        .library(name: "Clibopenmpt", targets: ["Clibopenmpt"])
    ],
    targets: [
        .target(
            name: "Clibopenmpt",
            path: "libopenmpt-0.8.7+release",
            exclude: [
                "soundlib/plugins/dmo",
                "libopenmpt/xmp-openmpt",
                "libopenmpt/in_openmpt",
                "libopenmpt/plugin-common",
                "libopenmpt/libopenmpt_test",
            ],
            sources: [
                "common",
                "src/openmpt/base",
                "src/openmpt/logging",
                "src/openmpt/random",
                "src/openmpt/fileformat_base",
                "src/openmpt/soundbase",
                "src/openmpt/soundfile_data",
                "soundlib",
                "soundlib/plugins",
                "sounddsp",
                "libopenmpt",
            ],
            publicHeadersPath: "swift",
            cxxSettings: [
                .define("LIBOPENMPT_BUILD"),
                .headerSearchPath("."),
                .headerSearchPath("common"),
                .headerSearchPath("src"),
                .headerSearchPath("include"),
            ],
            linkerSettings: [
                .linkedLibrary("c++"),
            ]
        )
    ],
    cxxLanguageStandard: .cxx17
)
