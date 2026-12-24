#if canImport(CoreML) && arch(arm64)
// Adapted from tiny-voca-ane. Bound every tensor before accessing Core ML storage.
import CoreML

enum VocaArrays {
    private static func elements(_ shape: [Int]) throws -> Int {
        guard (1...5).contains(shape.count) else { throw VocaModel.Failure.invalid }
        var count = 1
        for dimension in shape {
            guard dimension > 0, dimension <= 131072 / count else { throw VocaModel.Failure.invalid }
            count *= dimension
        }
        return count
    }

    private static func make<T>(_ shape: [Int], _ type: MLMultiArrayDataType, as _: T.Type,
                                _ fill: (UnsafeMutableBufferPointer<T>) -> Void) throws -> MLMultiArray {
        let count = try elements(shape)
        let array = try MLMultiArray(shape: shape.map { NSNumber(value: $0) }, dataType: type)
        var initialized = false
        array.withUnsafeMutableBytes { raw, strides in
            guard strides.count == shape.count, raw.count >= count * MemoryLayout<T>.stride else { return }
            var stride = 1
            for axis in shape.indices.reversed() {
                guard strides[axis] == stride || shape[axis] == 1 else { return }
                stride *= shape[axis]
            }
            raw.initializeMemory(as: UInt8.self, repeating: 0)
            fill(UnsafeMutableBufferPointer(rebasing: raw.bindMemory(to: T.self).prefix(count)))
            initialized = true
        }
        guard initialized else { throw VocaModel.Failure.invalid }
        return array
    }

    static func half(_ shape: [Int], _ fill: (UnsafeMutableBufferPointer<Float16>) -> Void) throws -> MLMultiArray {
        try make(shape, .float16, as: Float16.self, fill)
    }

    static func float(_ shape: [Int], _ values: [Float]) throws -> MLMultiArray {
        guard try elements(shape) == values.count, values.allSatisfy(\.isFinite) else { throw VocaModel.Failure.invalid }
        return try make(shape, .float32, as: Float.self) { buffer in
            _ = buffer.update(from: values)
        }
    }

    /// Read leading columns of each row. Neural Engine outputs can have padded strides.
    static func rows(_ array: MLMultiArray, length: Int? = nil) throws -> [Float] {
        let shape = array.shape.map(\.intValue)
        _ = try elements(shape)
        guard let width = shape.last else { throw VocaModel.Failure.invalid }
        let columns = length ?? width
        guard columns > 0, columns <= width else { throw VocaModel.Failure.invalid }
        func copy<T>(_ type: T.Type, convert: (T) -> Float) throws -> [Float] {
            var output = [Float]()
            var complete = false
            array.withUnsafeMutableBytes { raw, strides in
                let input = raw.bindMemory(to: type)
                guard strides.count == shape.count, let step = strides.last, step > 0 else { return }
                var offsets = [0]
                for axis in shape.indices.dropLast() {
                    let stride = strides[axis]
                    guard stride >= 0, stride <= input.count || shape[axis] == 1 else { return }
                    var next = [Int]()
                    for base in offsets {
                        guard base < input.count, shape[axis] == 1 ||
                            (stride > 0 && shape[axis] - 1 <= (input.count - 1 - base) / stride) else { return }
                        for i in 0..<shape[axis] { next.append(base + i * stride) }
                    }
                    offsets = next
                }
                output.reserveCapacity(offsets.count * columns)
                for offset in offsets {
                    guard offset < input.count, columns - 1 <= (input.count - 1 - offset) / step else { return }
                    for j in 0..<columns { output.append(convert(input[offset + j * step])) }
                }
                complete = true
            }
            guard complete, output.allSatisfy(\.isFinite) else { throw VocaModel.Failure.invalid }
            return output
        }
        switch array.dataType {
        case .float16: return try copy(Float16.self) { Float($0) }
        case .float32: return try copy(Float.self) { $0 }
        default: throw VocaModel.Failure.invalid
        }
    }
}
#endif
