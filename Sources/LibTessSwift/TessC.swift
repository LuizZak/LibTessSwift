//
//  TessC.swift
//  Pods
//
//  Created by Luiz Fernando Silva on 01/03/17.
//
//

import libtess2

public enum WindingRule: Int, CustomStringConvertible, CaseIterable, Sendable {
    case evenOdd
    case nonZero
    case positive
    case negative
    case absGeqTwo

    public var description: String {
        switch self {
        case .evenOdd:
            return "evenOdd"
        case .nonZero:
            return "nonZero"
        case .positive:
            return "positive"
        case .negative:
            return "negative"
        case .absGeqTwo:
            return "absGeqTwo"
        }
    }
}

public enum ElementType: Int, Sendable {
    case polygons
    case connectedPolygons
    case boundaryContours
}

public enum ContourOrientation: Sendable {
    case original
    case clockwise
    case counterClockwise
}

/// Wraps the low-level C libtess2 library in a nice interface for Swift
public class TessC {
    /// Memory pool - simple struct that is used as `userData` by the `TESSalloc`
    /// methods.
    /// Nil, if not using memory pooling.
    var memoryPool: UnsafeMutablePointer<MemPool>?
    /// Pointer to raw memory buffer used for memory pool - nil, if not using
    /// memory pooling.
    var poolBuffer: UnsafeMutablePointer<UInt8>?
    /// Allocator - nil, if not using memory pooling.
    var ma: TESSalloc?

    /// TESStesselator* tess
    var _tess: UnsafeMutablePointer<Tesselator>

    /// The pointer to the Tesselator struct that represents the underlying
    /// libtess2 tesselator.
    ///
    /// This pointer wraps the dynamically allocated underlying pointer, and is
    /// automatically deallocated on deinit, so you don't need to (nor should!)
    /// manually deallocate it, or keep it alive externally longer than the life
    /// time of a `TessC` instance.
    ///
    /// If you want to manually manage a libtess2's tesselator lifetime, use
    /// `Tesselator.create(allocator:)` and `Tesselator.destroy(_:Tesselator)`
    /// instead.
    var tess: UnsafePointer<Tesselator> {
        return UnsafePointer(_tess)
    }

    /// Whether to allow the output tesselated polygons to contain 0-area polys
    /// within.
    /// Defaults to false.
    public var noEmptyPolygons: Bool {
        get {
            _tess.pointee.getNoEmptyPolygons()
        }
        set {
            _tess.pointee.setNoEmptyPolygons(newValue)
        }
    }

    /// Tries to init this tesselator
    /// Optionally specifies whether to use memory pooling, and the memory size
    /// of the pool.
    /// This can be useful for cases of constrained memory usage, and reduces
    /// overhead of repeated malloc/free calls
    public init?(usePooling: Bool = true, poolSize: Int = 1024 * 1024 * 10) {
        if usePooling {
            poolBuffer = malloc(poolSize).assumingMemoryBound(to: UInt8.self)
            let bufferPtr = UnsafeMutableBufferPointer(start: poolBuffer, count: poolSize)

            memoryPool = .allocate(capacity: 1)
            memoryPool?.pointee = MemPool(buffer: bufferPtr, size: 0)

            ma = TESSalloc(
                memalloc: poolAlloc,
                memrealloc: nil,
                memfree: poolFree,
                userData: memoryPool,
                meshEdgeBucketSize: 0,
                meshVertexBucketSize: 0,
                meshFaceBucketSize: 0,
                dictNodeBucketSize: 0,
                regionBucketSize: 0,
                extraVertices: 256
            )

            guard let tess = Tesselator.create(allocator: &ma!) else {
                // Free memory
                free(poolBuffer!)

                // Tesselator failed to initialize
                return nil
            }

            self._tess = tess
        } else {
            guard let tess = Tesselator.create(allocator: nil) else {
                // Tesselator failed to initialize
                return nil
            }

            self._tess = tess
        }
    }

    deinit {
        // Free tesselator
        _tess.pointee.destroy()

        if let mem = poolBuffer {
            free(mem)
        }

        if let memoryPool = memoryPool {
            memoryPool.deallocate()
        }
    }

    /// A raw access to libtess2's tessAddContour, providing the contour from
    /// a specified array, containing raw indexes.
    ///
    /// Stride of contour that is passed down is:
    ///
    ///     MemoryLayout<TESSreal>.size * vertexSize
    ///
    /// (`vertexSize` is 3 for `.vertex3`, 2 for `.vertex2`).
    ///
    /// - Parameters:
    ///   - vertices: Raw vertices to add
    ///   - vertexSize: Size of vertices. This will change the size of the stride
    /// when adding the contour, as well.
    public func addContourRaw(_ vertices: [TESSreal], vertexSize: VertexSize) {
        if vertices.count % vertexSize.rawValue != 0 {
            print("Warning: Vertices array provided has wrong count! Expected multiple of \(vertexSize.rawValue), received \(vertices.count).")
        }

        _tess.pointee.addContour(
            size: Int32(vertexSize.rawValue),
            pointer: vertices,
            stride: CInt(MemoryLayout<TESSreal>.size * vertexSize.rawValue),
            count: CInt(vertices.count / vertexSize.rawValue)
        )
    }

    /// Adds a new contour using a specified set of 3D points.
    ///
    /// - Parameters:
    ///   - vertices: Vertices to add to the tesselator buffer.
    ///   - forceOrientation: Whether to force orientation of contour in some way.
    /// Defaults to `.original`, which adds contour as-is with no modifications
    /// to orientation.
    public func addContour(_ vertices: [CVector3], _ forceOrientation: ContourOrientation = .original) {
        var vertices = vertices

        // Re-orientation
        if forceOrientation != .original {
            let area = Self.signedArea(vertices)

            if (forceOrientation == .clockwise && area < 0.0) || (forceOrientation == .counterClockwise && area > 0.0) {
                vertices = vertices.reversed()
            }
        }

        _tess.pointee.addContour(size: 3, pointer: vertices, stride: CInt(MemoryLayout<CVector3>.size), count: CInt(vertices.count))
    }

    /// Tesselates a given series of points, and returns the final vector
    /// representation and its indices.
    /// Can throw errors, in case tesselation failed.
    ///
    /// This variant of `tesselate` returns the raw set of vertices on `vertices`.
    /// `vertices` will always be `% vertexSize` count of elements.
    ///
    /// - Parameters:
    ///   - windingRule: Winding rule for tesselation.
    ///   - elementType: Type of elements contained in the contours buffer.
    ///   - polySize: Defines maximum vertices per polygons if output is polygons.
    ///   - vertexSize: Defines the vertex size to fetch with the output. Specifying
    /// .vertex2 on inputs that have 3 coordinates will zero 'z' values of all
    /// coordinates.
    public func tessellateRaw(windingRule: WindingRule, elementType: ElementType, polySize: Int, vertexSize: VertexSize = .vertex3) throws -> RawTessResult {
        if _tess.pointee.tesselate(windingRule: Int32(windingRule.rawValue), elementType: Int32(elementType.rawValue), polySize: Int32(polySize), vertexSize: Int32(vertexSize.rawValue), normal: nil) == 0 {
            throw TessError.tesselationFailed
        }

        // Fetch tesselation out
        let verts = _tess.pointee.getVertices()
        let elements = _tess.pointee.getElements()
        let nVerts = Int(_tess.pointee.getVertexCount())
        let nElements = Int(_tess.pointee.getElementCount())
        let stride = vertexSize.rawValue

        let output = Array(UnsafeBufferPointer(start: verts, count: nVerts * stride))
        let invIndex = ~TESSindex.zero

        var indicesOut: [Int] = []

        for i in 0..<nElements {
            let p = elements + i * polySize

            for j in 0..<polySize where p[j] != invIndex {
                indicesOut.append(Int(p[j]))
            }
        }

        let vertexCount = nVerts
        let elementCount = nElements

        return RawTessResult(verticesRaw: output, elements: indicesOut, vertexCount: vertexCount, elementCount: elementCount)
    }

    /// Tesselates a given series of points, and returns the final vector
    /// representation and its indices.
    /// Can throw errors, in case tesselation failed.
    ///
    /// This variant of `tesselate` automatically compacts vertices into an array
    /// of CVector3 values before returning.
    ///
    /// - Parameters:
    ///   - windingRule: Winding rule for tesselation.
    ///   - elementType: Type of elements contained in the contours buffer.
    ///   - polySize: Defines maximum vertices per polygons if output is polygons.
    ///   - vertexSize: Defines the vertex size to fetch with the output. Specifying
    /// .vertex2 on inputs that have 3 coordinates will zero 'z' values of all
    /// coordinates.
    public func tessellate(windingRule: WindingRule, elementType: ElementType, polySize: Int, vertexSize: VertexSize = .vertex3) throws -> TessResult {
        let tessRaw = try tessellateRaw(windingRule: windingRule, elementType: elementType, polySize: polySize, vertexSize: vertexSize)

        var output: [CVector3] = []
        output.reserveCapacity(tessRaw.vertexCount)

        let stride: Int = vertexSize.rawValue
        for i in 0..<tessRaw.vertexCount {
            let x = tessRaw.verticesRaw[i * stride]
            let y = tessRaw.verticesRaw[i * stride + 1]
            let z = vertexSize == .vertex3 ? tessRaw.verticesRaw[i * stride + 2] : 0

            output.append(CVector3(x: x, y: y, z: z))
        }

        return TessResult(vertices: output, elements: tessRaw.elements, vertexCount: tessRaw.vertexCount, elementCount: tessRaw.elementCount)
    }

    private static func signedArea(_ vertices: [CVector3]) -> TESSreal {
        var area: TESSreal = 0.0

        for i in 0..<vertices.count {
            let v0 = vertices[i]
            let v1 = vertices[(i + 1) % vertices.count]

            area += v0.x * v1.y
            area -= v0.y * v1.x
        }

        return 0.5 * area
    }

    public enum TessError: Error {
        /// Error when a tessTesselate() call fails.
        case tesselationFailed

        /// Error thrown by TessC.tesselate static method when TessC initialization
        /// failed.
        case tessCInitFailed
    }

    /// Used to specify vertex sizing to underlying tesselator.
    ///
    /// - vertex2: Vertices have 2 coordinates.
    /// - vertex3: Vertices have 3 coordinates.
    public enum VertexSize: Int {
        case vertex2 = 2
        case vertex3 = 3
    }

    public struct RawTessResult {
        /// Raw list of vertices tesselated.
        public var verticesRaw: [TESSreal]

        /// List of elements tesselated.
        public var elements: [Int]

        /// Number of vertices present.
        public var vertexCount: Int = 0

        /// Number of elements present.
        public var elementCount: Int = 0
    }

    public struct TessResult {
        /// List of vertices tesselated.
        public var vertices: [CVector3]

        /// List of elements tesselated.
        public var elements: [Int]

        /// Number of vertices present.
        public var vertexCount: Int = 0

        /// Number of elements present.
        public var elementCount: Int = 0
    }
}

// MARK: - Helper static members
public extension TessC {
    /// Tesselates a set of 2d coordinates.
    ///
    /// - Parameter vertices: Set of vertices to tesselate.
    /// - Returns: Pair of vertices/indices outputted by tesselation
    static func tesselate2d<T: Vector2Representable>(polygon: some Sequence<T>) throws -> (vertices: [CVector3], indices: [Int]) {
        guard let tess = TessC() else {
            throw TessError.tessCInitFailed
        }

        let polySize = 3

        let contour = polygon.map {
            CVector3(x: $0.x, y: $0.y, z: 0.0)
        }

        tess.addContour(contour)

        let tessResult = try tess.tessellate(windingRule: .evenOdd, elementType: .polygons, polySize: polySize)

        var indices: [Int] = []
        for i in 0..<tessResult.elementCount {
            for j in 0..<polySize {
                let index = tessResult.elements[i * polySize + j]
                if index == -1 {
                    continue
                }

                indices.append(index)
            }
        }

        return (tessResult.vertices, indices)
    }

    /// Tesselates a set of 3d coordinates.
    ///
    /// Note that the third coordinate is ignored during tesselation, as the
    /// library supports only 2D polygonal tesselations.
    ///
    /// - Parameter vertices: Set of vertices to tesselate.
    /// - Returns: Pair of vertices/indices outputted by tesselation
    static func tesselate3d<T: Vector3Representable>(polygon: some Sequence<T>) throws -> (vertices: [CVector3], indices: [Int]) {
        guard let tess = TessC() else {
            throw TessError.tessCInitFailed
        }

        let polySize = 3

        let contour = polygon.map {
            CVector3(x: $0.x, y: $0.y, z: $0.z)
        }

        tess.addContour(contour)

        let tessResult = try tess.tessellate(windingRule: .evenOdd, elementType: .polygons, polySize: polySize)

        var indices: [Int] = []
        for i in 0..<tessResult.elementCount {
            for j in 0..<polySize {
                let index = tessResult.elements[i * polySize + j]
                if index == -1 {
                    continue
                }

                indices.append(index)
            }
        }

        return (tessResult.vertices, indices)
    }
}
