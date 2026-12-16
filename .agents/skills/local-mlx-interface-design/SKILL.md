---
name: local-mlx-interface-design
description: "Use when creating or revising Local MLX SwiftUI screens, navigation, visual design, interaction states, accessibility, responsive layouts, or English/French UI text."
---

# Local MLX Interface Design

Use this skill for user-facing SwiftUI work in Local MLX. Read Agent.md first for the app's current capabilities, targets, strings and screen map. Pair it with swiftui-expert-skill when changing SwiftUI state flow or using an API that needs deeper review.

## Start from the task and current product

- Inspect the target screen and neighboring views before designing a new interaction. Follow the established navigation and controls unless the request calls for a change.
- Design for the active Xcode destination and the layouts that the project actually supports. Check current target settings and platform conditionals before assuming a Mac-only or touch-only behavior.
- Let each screen make its primary action and current status clear. Keep technical information such as model size or generation metrics secondary to the task.
- Use native SwiftUI controls and SF Symbols where they fit. Add custom styling only when it improves hierarchy, readability, or recognition.

## Cover the full interaction

For model loading, chat generation, attachment extraction, import and download, account for the relevant empty, progress, success, error, disabled, retry and cancellation states. Keep progress truthful; do not show completion before data is fully imported or validated.

- Use Button and other semantic controls for actions. Make keyboard focus and the expected shortcuts usable on Mac; use suitable touch targets on touch platforms.
- Make labels and errors understandable without relying on color or symbols alone. Include accessibility labels or hints when the visible control does not explain its action.
- Preserve dynamic text sizing, contrast, VoiceOver and reduced-motion behavior. Avoid fixed widths that clip longer French translations.
- Avoid alert or toast overload. Put actionable recovery close to the state that needs it.
- Keep previews self-contained. They must not load a model, access a real conversation store, or make network requests.

## Keep the visual language calm and native

Use spacing, typography, grouping and restrained materials to create a clear hierarchy. Avoid unnecessary gradients, decorative cards, strong shadows, always-on motion, and novel controls that imitate platform behavior poorly. Do not adopt Liquid Glass styling just to make a screen appear modern; use the platform's standard surfaces unless the user specifically asks for a glass treatment and the target SDK supports it.

Do not use process-global screen dimensions for layout. Prefer the size and environment available where the view consumes them. Extract subviews when doing so clarifies ownership, reuse or state invalidation, not simply to split a long file.

## Localize the experience

- Keep user-facing text and default source values in professional English, and preserve valid French translations in Localizable.xcstrings.
- Add or update the French translation for every new or changed visible string. Keep placeholders and plural behavior aligned across languages.
- Avoid building a sentence from unlocalized fragments. Give actions concise verbs and errors enough context to recover.
- Preserve filenames and model identifiers as user data; do not translate identifiers.

## Use the imported SwiftUI references selectively

Open only the references needed for the screen:

- State, ownership or invalidation: [state-management](../swiftui-expert-skill/references/state-management.md) and [view-structure](../swiftui-expert-skill/references/view-structure.md).
- Layout and window behavior: [layout-best-practices](../swiftui-expert-skill/references/layout-best-practices.md), [macOS views](../swiftui-expert-skill/references/macos-views.md), or [macOS window styling](../swiftui-expert-skill/references/macos-window-styling.md).
- Accessibility, focus or interaction: [accessibility-patterns](../swiftui-expert-skill/references/accessibility-patterns.md), [focus-patterns](../swiftui-expert-skill/references/focus-patterns.md), or [list-patterns](../swiftui-expert-skill/references/list-patterns.md).
- Localization: [localization](../swiftui-expert-skill/references/localization.md).
- A newly adopted or migrated API: [latest-apis](../swiftui-expert-skill/references/latest-apis.md); read the relevant current Apple documentation when SDK behavior may have changed.

When asked to validate, inspect the affected view at a useful window size and check its empty/loading/error states and keyboard or accessibility behavior that changed. Report what was actually checked and which platform or device was not available.
