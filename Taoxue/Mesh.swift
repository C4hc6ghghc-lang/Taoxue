import Foundation

/// TXM1 is a little-endian, draw-ready mesh. Only bundled resources are accepted.
struct Mesh {
    struct Part: Decodable {
        let name: String
        let material: String
        let vertices: Int
        let indices: Int
        let skin: Bool
    }
    struct Bone: Decodable {
        let name: String
        let parent: String
        let position: [Float]
    }
    struct Manifest: Decodable {
        let parts: [Part]
        let bones: [Bone]
        let lamps: [[Float]]
    }
    struct Batch {
        let part: Part
        let vertices: Data
        let triangles: Data
        let joints: Data
        let weights: Data
    }
    let manifest: Manifest
    let batches: [Batch]
    init(data: Data) throws {
        var cursor = 0
        func read(_ count: Int) throws -> Data {
            guard count >= 0, count <= data.count - cursor else { throw Failure.corrupt }
            defer { cursor += count }
            return data.subdata(in: cursor..<(cursor + count))
        }
        guard try read(4) == Data("TXM1".utf8) else { throw Failure.corrupt }
        let size = try read(4).withUnsafeBytes { Int(UInt32(littleEndian: $0.loadUnaligned(as: UInt32.self))) }
        let info = try JSONDecoder().decode(Manifest.self, from: read(size))
        var names = Set<String>()
        for bone in info.bones {
            guard bone.position.count == 3, !bone.name.isEmpty,
                bone.parent.isEmpty || names.contains(bone.parent), names.insert(bone.name).inserted
            else { throw Failure.corrupt }
        }
        guard info.lamps.allSatisfy({ $0.count == 3 }), !info.parts.isEmpty else { throw Failure.corrupt }
        var parts: [Batch] = []
        for part in info.parts {
            let n = part.vertices
            guard (1...1_000_000).contains(n), (3...6_000_000).contains(part.indices),
                part.indices % 3 == 0, !part.skin || !names.isEmpty
            else { throw Failure.corrupt }
            parts.append(
                try Batch(
                    part: part, vertices: read(n * 48), triangles: read(part.indices * 4),
                    joints: read(part.skin ? n * 8 : 0), weights: read(part.skin ? n * 16 : 0)))
        }
        guard cursor == data.count else { throw Failure.corrupt }
        manifest = info
        batches = parts
    }
}
