# LLM Maintenance Guide

This guide is written for future AI coding agents and maintainers. Its goal is to reduce accidental breakage by making the codebase's intent explicit.

## Fast Orientation

SwiftHistoria is a native Apple implementation.

```text
Apple/PaxHistoriaApple/
```

If a task says "Swift native", "Mac native", "iOS", "Apple", "Foundation Models", or "no web", stay in the active product path.

## Read These First

1. `docs/ARCHITECTURE.md`
2. `Apple/PaxHistoriaApple/NativeCampaignStore.swift`
3. `Apple/PaxHistoriaApple/NativeGameEngine.swift`
4. `Apple/PaxHistoriaApple/AIService.swift` and `Apple/PaxHistoriaApple/AIPromptHarness.swift`
5. `Apple/PaxHistoriaApple/DynamicAIService.swift`
6. `Apple/PaxHistoriaApple/AICompletionClient.swift`
7. `Apple/PaxHistoriaApple/NativeStrategyContextDatabase.swift`

These files define the state, generation, persistence, and native-boundary contracts.

## Mental Model

The app offers two cleanly separated modes: an offline 1936 Living World daily simulator (`NativeLivingWorldEngine` / `LivingWorldSession`) and a 2010 Classic AI-routed quarterly sandbox.

In Classic mode, the player creates planned actions. The AI proposes events and summaries. The deterministic engine validates and applies those drafts. The store persists the result and drives the SwiftUI interface.

The core loop is:

```text
SwiftUI controls
  -> NativeCampaignStore intent method
  -> NativeAIService for generated drafts when needed
  -> NativeGameEngine.validated
  -> NativeGameEngine.apply
  -> NativeCampaignStore.persistState
  -> SwiftUI updates through @Published state
```

Never skip the engine validation step for generated turns.

## Ownership Rules

`NativeCampaignStore`

Owns mutable campaign state, async loading flags, draft fields, error surfaces, progress, persistence, import/export, and stale async protection.

`NativeGameEngine`

Owns deterministic state creation, generated-turn validation, turn application, metric clamps, date advancement, action resolution, and event/effect normalization.

`AIService`, `AIPromptHarness`, `AICompletionClient`, and `AIResponseParser`

Own the `NativeAIService` protocol, `AIServiceError`, shared prompt builders, prompt clamping, strict JSON/SSE decoding, and provider-agnostic OpenAI-compatible HTTP transport.

`DynamicAIService`, `NativeNVIDIAService`, and `NativeOpenRouterService`

Own external-provider dispatch. Keep NVIDIA NIM and OpenRouter Free as the only player-selectable routes, and route every AI surface strictly through the selected provider. Do not add a local session budget to those two routes. Never put API keys in source, fixtures, logs, or documentation.

`NativeStrategyContextDatabase`

Owns local facts, consequence rules, action memory, economic ledger math, and prompt evidence packets.

`NativeCampaignModels`

Owns persisted schemas and tolerant decoding.

`NativeGameShell` and `NativeGameView`

Own SwiftUI presentation. They should delegate meaningful state changes to `NativeCampaignStore`.

## Safe Editing Pattern

When adding a feature:

1. Find the state owner and add fields to the smallest stable model.
2. Add backward-compatible decoding defaults for persisted state.
3. Add a store method for mutations instead of mutating state directly in views.
4. If AI output is involved, update prompts and validation together.
5. Add or update tests that assert the contract, not incidental UI text.
6. Run focused tests.

### Mechanic-code protocol

AI prompts must teach and require the canonical tokens `⟦ECO⟧`, `⟦MKT⟧`, `⟦STB⟧`, `⟦SEC⟧`, `⟦DIP⟧`, `⟦MIL⟧`, and `⟦TNS⟧`. Never add a new prose-keyword execution path. Decode codes through `NativeStrategicTrack.decodeMechanicToken`, store typed `NativeStrategicTrack` values, and make `NativeGameEngine.validated` reject consequence tracks that are outside the linked order's code set. Legacy raw values may remain readable, but new AI output must use the code tokens.

## Async Safety Pattern

Use this pattern when awaiting AI work from `NativeCampaignStore`:

```swift
invalidateInFlightWork()
let requestVersion = stateVersion
state = currentState
persistState()

do {
    let result = try await aiService.someGeneration(...)
    guard isCurrentStateVersion(requestVersion) else { return }
    guard var nextState = state else { return }
    // Apply result.
    invalidateInFlightWork()
    state = nextState
    persistState()
} catch {
    guard isCurrentStateVersion(requestVersion) else { return }
    // Preserve user state and surface the error.
}
```

The important detail is not the exact shape of the method. The important detail is that an older model response must not overwrite a newer user choice, import, reset, language change, or scenario change.

## Persistence Safety Pattern

When adding persisted fields to `NativeCampaignState`:

- Add the field to the struct and initializer.
- Add the field to `CodingKeys`.
- Decode with `decodeIfPresent` or a safe fallback.
- Normalize loaded values if they can be out of range.
- Avoid removing old keys without a migration path.

The app loads primary envelope, backup envelope, then legacy state. That order is intentional.

## AI Output Safety Pattern

Generated content should pass through three filters:

1. Prompt constraints in `AIPromptHarness.swift`.
2. Structured decoding and sanitization in `AIResponseParser.swift` and model helpers.
3. `NativeGameEngine.validated` before state application.

Do not trust generated IDs, dates, links, tracks, text quality, or metric ranges until validation has accepted them.

## Common Pitfalls

Do not:

- Put web code back into Apple targets.
- Mutate `NativeCampaignState` from SwiftUI views directly.
- Add a new stored field without tolerant decode behavior.
- Apply generated turns without `NativeGameEngine.validated`.
- Add fake replacement model content when generation fails.
- Remove backup persistence because primary saves "should" work.
- Assume the web reference runtime is the active product.
- Rename schema keys casually; save files depend on them.

## Useful Searches

```bash
rg "stateVersion|invalidateInFlightWork|isCurrentStateVersion" Apple/PaxHistoriaApple
rg "CampaignStateEnvelope|campaign-state-envelope" Apple/PaxHistoriaApple
rg "validated\\(|apply\\(" Apple/PaxHistoriaApple/NativeGameEngine.swift
rg "generateTurn|decodeTurnEnvelope|clamped" Apple/PaxHistoriaApple
rg "NativeStrategyContextDatabase" Apple/PaxHistoriaApple
```

## Verification Choices

Small docs-only change:

```bash
script/lint.sh
```

Native state, AI, or project-boundary change:

```bash
script/build_and_run.sh --verify
```

If Xcode or simulator tooling fails because of local machine state, report that separately from code failures.
