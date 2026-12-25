/// What the user chose for one model's replies. Nil leaves it to the model.
struct ReplyChoices: Codable, Equatable, Sendable {
    var effort: ReplyEffort?
    var speed: ReplySpeed?
    var length: ReplyLength?
    var temperature: Double?

    /// Without what the model does not offer, or no longer does.
    func allowed(by options: ModelOptions?) -> ReplyChoices {
        guard let options else { return ReplyChoices() }
        return ReplyChoices(
            effort: effort.flatMap { options.efforts.contains($0) ? $0 : nil },
            speed: speed.flatMap { options.speeds.contains($0) ? $0 : nil },
            length: options.hasLength ? length : nil,
            temperature: options.hasTemperature ? temperature : nil
        )
    }
}
