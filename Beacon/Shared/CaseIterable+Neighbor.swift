extension CaseIterable where Self: Equatable, AllCases == [Self] {
    func neighbor(at offset: Int) -> Self? {
        let index = Self.allCases.firstIndex(of: self)! + offset
        return Self.allCases.indices.contains(index) ? Self.allCases[index] : nil
    }

    func wrappingNeighbor(at offset: Int) -> Self {
        let count = Self.allCases.count
        let index = Self.allCases.firstIndex(of: self)! + offset
        return Self.allCases[(index + count) % count]
    }
}
