extension Board {
    /// Whether the side that just moved left its own king to be captured.
    @inline(__always)
    package var leftKingInCheck: Bool { isAttacked(royalCell(of: side ^ 1), by: side) }

    @inline(__always)
    package var isInCheck: Bool { isAttacked(royalCell(of: side), by: side ^ 1) }

    package func isAttacked(_ cell: UInt8, by attacker: Int) -> Bool {
        guard cell != noCell else { return false }

        let firstRay = Int(cell) * rules.directionCount
        for direction in 0..<rules.directionCount {
            for tile in rules.rays[firstRay + direction] {
                let code = cells[Int(tile)]
                if code == 0 { continue }
                if code.codeSide == attacker, rules.slidesSeenFrom[Int(code)] & (1 << direction) != 0 {
                    return true
                }
                break
            }
        }

        for code in rules.steppers[attacker] {
            for tile in rules.stepsTo[rules.row(code, cell)] where cells[Int(tile)] == code {
                return true
            }
        }
        return false
    }

    /// Every piece attacking a cell.
    func attackers(of cell: UInt8, by attacker: Int) -> [UInt8] {
        guard cell != noCell else { return [] }
        var result: [UInt8] = []

        let firstRay = Int(cell) * rules.directionCount
        for direction in 0..<rules.directionCount {
            guard let tile = rules.rays[firstRay + direction].first(where: { cells[Int($0)] != 0 })
            else { continue }
            let code = cells[Int(tile)]
            if code.codeSide == attacker, rules.slidesSeenFrom[Int(code)] & (1 << direction) != 0 {
                result.append(tile)
            }
        }

        for code in rules.steppers[attacker] {
            result += rules.stepsTo[rules.row(code, cell)].filter { cells[Int($0)] == code }
        }
        return result.sorted()
    }
}
