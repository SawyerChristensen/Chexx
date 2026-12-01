/// A fixed list in one block of memory, read without bounds checks.
///
/// The tables behind move generation are read millions of times a second. This type and
/// `FlatLists` are the only unsafe storage in the package besides `Board` and `MoveStack`.
package struct FlatArray<Element>: @unchecked Sendable {
    private let values: UnsafeMutablePointer<Element>
    private let count: Int

    init(_ elements: [Element]) {
        count = elements.count
        values = .allocate(capacity: max(1, count))
        values.initialize(from: elements, count: count)
    }

    @inline(__always)
    package subscript(index: Int) -> Element {
        assert(index >= 0 && index < count)
        return values[index]
    }

    func deallocate() { values.deallocate() }
}

/// A fixed list of lists of small numbers, stored end to end.
package struct FlatLists: @unchecked Sendable {
    private let starts: FlatArray<Int32>
    private let values: UnsafeMutablePointer<UInt8>

    init(_ rows: [[UInt8]]) {
        var starts: [Int32] = [0]
        for row in rows { starts.append(starts[starts.count - 1] + Int32(row.count)) }
        let flat = rows.flatMap { $0 }
        self.starts = FlatArray(starts)
        values = .allocate(capacity: max(1, flat.count))
        values.initialize(from: flat, count: flat.count)
    }

    @inline(__always)
    package subscript(row: Int) -> UnsafeBufferPointer<UInt8> {
        let start = Int(starts[row])
        return UnsafeBufferPointer(start: values + start, count: Int(starts[row + 1]) - start)
    }

    func deallocate() {
        starts.deallocate()
        values.deallocate()
    }
}
