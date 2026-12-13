import Foundation
import XCTest
import LibTessSwift
import MiniLexer

class Tests: XCTestCase {
    var OutputTestData = false

    func testTesselate_WithSingleTriangle_ProducesSameTriangle() throws {
        let data = "0,0,0\n0,1,0\n1,1,0"
        var indices: [Int] = []
        let expectedIndices = [0, 1, 2]

        let tess = try setupTess(withString: data)

        try tess.tessellate(windingRule: WindingRule.evenOdd, elementType: ElementType.polygons, polySize: 3)

        for i in 0..<tess.elementCount {
            for j in 0..<3 {
                let index = tess.elements![i * 3 + j]
                indices.append(index)
            }
        }

        XCTAssertEqual(expectedIndices, indices)
    }

    // From https://github.com/memononen/libtess2/issues/14
    public func testTesselate_WithThinQuad_DoesNotCrash() throws {
        let data = "9.5,7.5,-0.5\n9.5,2,-0.5\n9.5,2,-0.4999999701976776123\n9.5,7.5,-0.4999999701976776123"

        let tess = try setupTess(withString: data)

        try tess.tessellate(windingRule: WindingRule.evenOdd, elementType: ElementType.polygons, polySize: 3)
    }


    // From https://github.com/speps/LibTessDotNet/issues/1
    public func testTesselate_WithIssue1Quad_ReturnsSameResultAsLibtess2() throws {
        let data = "50,50\n300,50\n300,200\n50,200"
        var indices: [Int] = []
        let expectedIndices = [ 0, 1, 2, 1, 0, 3 ]

        let tess = try setupTess(withString: data)

        try tess.tessellate(windingRule: WindingRule.evenOdd, elementType: ElementType.polygons, polySize: 3)

        for i in 0..<tess.elementCount {
            for j in 0..<3 {
                let index = tess.elements![i * 3 + j]
                indices.append(index)
            }
        }

        XCTAssertEqual(expectedIndices, indices)
    }

    // From https://github.com/speps/LibTessDotNet/issues/1
    public func testTesselate_WithNoEmptyPolygonsTrue_RemovesEmptyPolygons() throws {
        let data = "2,0,4\n2,0,2\n4,0,2\n4,0,0\n0,0,0\n0,0,4"
        var indices: [Int] = []
        let expectedIndices = [ 0, 1, 2, 2, 3, 4, 3, 1, 5 ]

        let tess = try setupTess(withString: data)
        tess.noEmptyPolygons = true
        try tess.tessellate(windingRule: .evenOdd, elementType: .polygons, polySize: 3)

        for i in 0..<tess.elementCount {
            for j in 0..<3 {
                let index = tess.elements![i * 3 + j]
                indices.append(index)
            }
        }
        XCTAssertEqual(expectedIndices, indices)
    }

    public func testTesselate_CalledTwiceOnSameInstance_DoesNotCrash() throws {
        let data = "0,0,0\n0,1,0\n1,1,0"
        var indices: [Int] = []
        let expectedIndices = [ 0, 1, 2 ]

        let reader = FileReader(string: data)

        let pset = try DataLoader.loadData(reader: reader)
        let tess = TessC()!

        // Call once
        PolyConvert.toTessC(pset: pset, tess: tess)
        try tess.tessellate(windingRule: .evenOdd, elementType: .polygons, polySize: 3)

        for i in 0..<tess.elementCount {
            for j in 0..<3 {
                let index = tess.elements![i * 3 + j]
                indices.append(index)
            }
        }

        XCTAssertEqual(expectedIndices, indices)

        // Call twice
        PolyConvert.toTessC(pset: pset, tess: tess)
        try tess.tessellate(windingRule: .evenOdd, elementType: .polygons, polySize: 3)

        indices.removeAll()
        for i in 0..<tess.elementCount {
            for j in 0..<3 {
                let index = tess.elements![i * 3 + j]
                indices.append(index)
            }
        }

        XCTAssertEqual(expectedIndices, indices)
    }

    func _testTesselate_clipper() throws {
        let loader = try DataLoader()

        guard let data = loader.testCaseData().first(where: { $0.assetName == "clipper" }) else {
            return
        }

        print("Starting test '\(data.assetName)' winding: \(data.winding.description) (\(data.winding.rawValue)) element size: \(data.elementSize)...")

        let pset = try loader.getAsset(name: data.assetName)!.polygon!

        let tess = TessC()!
        PolyConvert.toTessC(pset: pset, tess: tess)

        try tess.tessellate(
            windingRule: data.winding,
            elementType: .polygons,
            polySize: data.elementSize
        )

        let resourceUrl =
            data.assetURL
                .deletingPathExtension()
                .appendingPathExtension("testdat")

        let reader = try FileReader(fileUrl: resourceUrl)

        guard let testData = try Tests.parseTestData(data.winding, data.elementSize, reader) else {
            XCTFail("Unexpected empty data for test result for \(data.assetName)")
            return
        }

        XCTAssertEqual(testData.elementSize, data.elementSize)

        var indices: [Int] = []

        guard let elements = tess.elements else {
            XCTFail("Unexpected empty elements pointer for test result for \(data.assetName)")
            return
        }

        for i in 0..<tess.elementCount {
            for j in 0..<data.elementSize {
                let index = elements[i * data.elementSize + j]
                indices.append(index)
            }
        }

        if testData.indices != indices {
            XCTFail("Failed test: '\(data.assetName)' winding: \(data.winding.description) (\(data.winding.rawValue)) element size: \(data.elementSize)")
            //print(testData.indices, indices)
            return
        }

        print("Test '\(data.assetName)' winding: \(data.winding.description) (\(data.winding.rawValue)) element size: \(data.elementSize) succeeded!")
    }

    func testTessellate_withAssets_returnsExpectedTriangulation() throws {
        let loader = try DataLoader()

        for data in loader.testCaseData().sorted(by: { $0.assetName < $1.assetName }) {
            print("Starting test '\(data.assetName)' winding: \(data.winding.description) (\(data.winding.rawValue)) element size: \(data.elementSize)...")

            let pset = try loader.getAsset(name: data.assetName)!.polygon!

            let tess = TessC()!
            PolyConvert.toTessC(pset: pset, tess: tess)

            try tess.tessellate(
                windingRule: data.winding,
                elementType: .polygons,
                polySize: data.elementSize
            )

            let resourceUrl =
                data.assetURL
                    .deletingPathExtension()
                    .appendingPathExtension("testdat")

            let reader = try FileReader(fileUrl: resourceUrl)

            guard let testData = try Tests.parseTestData(data.winding, data.elementSize, reader) else {
                XCTFail("Unexpected empty data for test result for \(data.assetName)")
                break
            }

            XCTAssertEqual(testData.elementSize, data.elementSize)

            var indices: [Int] = []

            guard let elements = tess.elements else {
                XCTFail("Unexpected empty elements pointer for test result for \(data.assetName)")
                break
            }

            for i in 0..<tess.elementCount {
                for j in 0..<data.elementSize {
                    let index = elements[i * data.elementSize + j]
                    indices.append(index)
                }
            }

            if testData.indices != indices {
                XCTFail("Failed test: '\(data.assetName)' winding: \(data.winding.description) (\(data.winding.rawValue)) element size: \(data.elementSize)")
                //print(testData.indices, indices)
                break
            }

            print("Test '\(data.assetName)' winding: \(data.winding.description) (\(data.winding.rawValue)) element size: \(data.elementSize) succeeded!")
        }
    }

    func _testTessellate_WithAssets_ReturnsExpectedTriangulation() throws {
        nonisolated(unsafe)
        let loader = try DataLoader()

        // Multi-task the test
        let queue = OperationQueue()

        for data in loader.testCaseData() {
            queue.addOperation {
                do {
                    let pset = try loader.getAsset(name: data.assetName)!.polygon!
                    let tess = TessC()!
                    PolyConvert.toTessC(pset: pset, tess: tess)
                    try tess.tessellate(
                        windingRule: data.winding,
                        elementType: .polygons,
                        polySize: data.elementSize
                    )

                    let resourceUrl =
                        data.assetURL
                            .deletingPathExtension()
                            .appendingPathExtension("testdat")

                    let reader = try FileReader(fileUrl: resourceUrl)

                    guard let testData = try Tests.parseTestData(data.winding, data.elementSize, reader) else {
                        XCTFail("Unexpected empty data for test result for \(data.assetName)")
                        return
                    }

                    XCTAssertEqual(testData.elementSize, data.elementSize)

                    var indices: [Int] = []

                    for i in 0..<tess.elementCount {
                        for j in 0..<data.elementSize {
                            let index = tess.elements![i * data.elementSize + j]
                            indices.append(index)
                        }
                    }

                    if testData.indices != indices {
                        XCTFail("Failed test: winding: \(data.winding.rawValue) file: \(data.assetName) element size: \(data.elementSize)")
                        print(testData.indices, indices)
                    }
                } catch {
                    XCTFail("Failed test: winding: \(data.winding.rawValue) file: \(data.assetName) element size: \(data.elementSize) - caught unexpected error \(error)")
                }
            }
        }

        queue.waitUntilAllOperationsAreFinished()
    }
}

extension DataLoader {
    func testCaseData() -> [TestCaseData] {
        var data: [TestCaseData] = []

        let windings: [WindingRule] = [
            .evenOdd,
            .nonZero,
            .positive,
            .negative,
            .absGeqTwo
        ]

        for winding in windings {
            for name in assetNames {
                guard let asset = assets[name] else {
                    continue
                }

                let testCase = TestCaseData(
                    assetName: name,
                    assetURL: asset.path,
                    winding: winding,
                    elementSize: 3
                )

                data.append(testCase)
            }
        }

        return data
    }
}

extension Tests {
    public static func parseTestData(
        _ winding: WindingRule,
        _ elementSize: Int,
        _ reader: FileReader
    ) throws -> TestData? {
        var lines: [String] = []
        var found = false

        while let line = reader.readLine() {
            if found && line.isEmpty {
                break
            }
            if found {
                lines.append(line)
            }
            if line == "\(winding.description) \(elementSize)" {
                found = true
            }
        }

        if !found {
            return nil
        }

        var indices: [Int] = []
        indices.reserveCapacity(lines.count * elementSize)
        for line in lines {
            let lexer = Lexer(input: line)

            var parts: [Int] = []
            while !lexer.isEof() {
                parts.append(try lexer.lexInt())
                lexer.skipWhitespace()
            }

            if parts.count != elementSize {
                continue
            }
            for part in parts {
                indices.append(part)
            }
        }

        return TestData(indices: indices, elementSize: elementSize)
    }

    func setupTess(withString string: String) throws -> TessC {
        let reader = FileReader(string: string)

        let pset = try DataLoader.loadData(reader: reader)
        let tess = TessC()!

        PolyConvert.toTessC(pset: pset, tess: tess)

        return tess
    }
}

struct TestCaseData: CustomStringConvertible {
    var assetName: String
    var assetURL: URL
    var winding: WindingRule
    var elementSize: Int

    var description: String {
        return "\(winding), \(assetName), \(assetURL), \(elementSize)"
    }
}

class TestData {
    var elementSize: Int
    var indices: [Int]

    init(indices: [Int], elementSize: Int) {
        self.indices = indices
        self.elementSize = elementSize
    }
}
