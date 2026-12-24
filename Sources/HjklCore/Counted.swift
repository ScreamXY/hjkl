extension Int {
    /// The number with the right form of its unit: "1 reply", "3 replies".
    public func counted(_ one: String, _ many: String) -> String {
        "\(self) \(self == 1 ? one : many)"
    }
}
