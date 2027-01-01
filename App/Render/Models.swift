import Metal
import simd

/// Every model in the game, read from one file into two buffers.
@MainActor final class Models {
    struct Part {
        var firstCorner: Int, firstIndex: Int, indexCount: Int
    }

    struct Model {
        var parts: [Part]
        var joints: Joints
        var height: Float
    }

    private struct Header: Decodable {
        struct Entry: Decodable {
            struct Lod: Decodable { var firstVertex: Int, firstIndex: Int, indexCount: Int }
            var name: String, lods: [Lod], joints: [Float], high: [Float]
        }
        var models: [Entry], vertexBytes: Int, indexBytes: Int
    }

    let corners: any MTLBuffer
    let indices: any MTLBuffer
    private(set) var all: [Model] = []
    private var byName: [String: Int] = [:]

    init?(device: any MTLDevice) {
        guard let url = Bundle.main.url(forResource: "models", withExtension: "bin"),
              let data = try? Data(contentsOf: url, options: .mappedIfSafe), data.count > 8 else { return nil }
        let headerLength = Int(data[4]) | Int(data[5]) << 8 | Int(data[6]) << 16 | Int(data[7]) << 24
        guard let header = try? JSONDecoder().decode(Header.self, from: data[8..<8 + headerLength]) else { return nil }
        let start = 8 + headerLength
        let buffers = data.withUnsafeBytes { bytes in
            (device.makeBuffer(bytes: bytes.baseAddress! + start, length: header.vertexBytes, options: .storageModeShared),
             device.makeBuffer(bytes: bytes.baseAddress! + start + header.vertexBytes, length: header.indexBytes, options: .storageModeShared))
        }
        guard let corners = buffers.0, let indices = buffers.1 else { return nil }
        self.corners = corners
        self.indices = indices
        for (i, entry) in header.models.enumerated() {
            let j = entry.joints
            all.append(Model(
                parts: entry.lods.map { Part(firstCorner: $0.firstVertex, firstIndex: $0.firstIndex, indexCount: $0.indexCount) },
                joints: Joints(joints: [j[0], j[1], j[2], j[3]], more: [j[4], j[5], j[6], j[7]]),
                height: max(0.5, entry.high[1])))
            byName[entry.name] = i
        }
    }

    /// Names are checked by a test, so a missing one is a mistake in the code.
    subscript(name: String) -> Int {
        guard let i = byName[name] else { fatalError("There is no model called \(name)") }
        return i
    }
}
