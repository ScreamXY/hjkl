import Foundation
import FoundationModels

/// The TL;DR page: bullet summaries made on the device with Apple's Foundation Models.
/// Nothing leaves the device. Only works where Apple Intelligence is available and enabled.
@MainActor
final class Summarizer {
    private let model = SystemLanguageModel(useCase: .general, guardrails: .permissiveContentTransformations)

    var isAvailable: Bool {
        if case .available = model.availability {
            return true
        }
        return false
    }

    /// Runs the prompt that `makePrompt` builds for a character budget. If the text is still
    /// too long for the context window, tries once more with half the budget.
    func bullets(makePrompt: (Int) -> String) async -> [String]? {
        for budget in [6_000, 3_000] {
            let session = LanguageModelSession(model: model, instructions: SummaryPrompt.instructions)
            do {
                let response = try await session.respond(to: makePrompt(budget))
                let bullets = SummaryPrompt.bullets(from: response.content)
                return bullets.isEmpty ? nil : Array(bullets.prefix(5))
            } catch LanguageModelSession.GenerationError.exceededContextWindowSize {
                continue
            } catch {
                return nil
            }
        }
        return nil
    }
}
