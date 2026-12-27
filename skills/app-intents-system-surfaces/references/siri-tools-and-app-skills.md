# Siri tools and app skills (27.3+)

Measured with Xcode 27.3 beta (27C5020n) and RC (27C47) on a to-do app with 34 intents: builds, metadata and the analyzer, not Siri calling the tools on a device. Apple's own guidance is [Bringing custom actions and content to Siri](https://developer.apple.com/documentation/appintents/bringing-custom-actions-and-content-to-siri) and the `siri-app-integration` skill that Xcode 27.3 exports (`xcrun agent skills export <dir>`); this file records what held up when applied to a real app, and the decisions it forced.

## Which intents become tools

Start from every discoverable intent and remove, in this order:

| Remove | Why |
|---|---|
| Intents that adopt a **primary-domain schema** (`reminders`, `messages`, `notes`, `system`, `calendar`, `mail`, `photos`, …) | Siri already handles them. `ToolIntent` on one is a build error, and the error stops metadata export for the whole target. Only the Shortcuts-only domains combine with `.tool`; the list is in `app-intents-entities-and-search`, schema-domains |
| **Intents that find the app's own items** | Siri finds entities itself through Spotlight and `EnumerableEntityQuery`, then passes them to a tool. Keep a search over content you cannot index (a server catalogue) and give it a `GenerableEntity` parameter |
| **Intents that place an order, pay or transfer** | A person needs to start those explicitly [Apple: ToolIntent]. Offer the step before instead (see below) |
| **Duplicates** of a schema intent or of another tool | A single-item delete next to a schema bulk delete, a count next to a richer summary. The analyzer does not flag overlap between your own tools; judge it yourself |
| Open / launch, snippet, Focus filter and widget-configuration intents, intents that are only a step inside a shortcut, and `isDiscoverable = false` UI variants | parts of a screen or a system surface, not something a person asks Siri to do on its own. One exception: an intent that opens the screen where the person finishes an action you kept from Siri (see below) |
| Anything that only works on one screen or while the app is open | tools are callable whenever Siri can reach the app, including while a Live Activity is running |

What is left is usually the app's verbs (complete, snooze, favourite, merge, rename, delete) plus a few read-only intents that answer questions ("what's left today?").

### Actions with effects

Apple draws the line at effects "that a person needs to start explicitly, such as placing an order and paying for it" [Apple: ToolIntent]. Sort the rest by what a wrong call costs:

| Action | Tool? | What to add |
|---|---|---|
| reversible, only the person sees it (complete, favourite, add to cart) | yes | an undo where the app has one |
| loses data (delete, clear, overwrite) | yes, it is what people ask Siri for | `requestConfirmation`; `UndoableIntent` if the data can come back |
| reaches someone else (send, share, invite) | yes | `requestConfirmation` that names the recipient and the content; `OwnershipProvidingEntity` on shared or public items |
| spends or commits the person's money (order, pay, transfer, book with a fee) | no | a tool for the step before: fill the cart, read out the total, open the checkout for the person to finish |
| undoes a commitment (cancel an order, a booking, a subscription) | yes while it is free and still possible | `requestConfirmation` that says what is cancelled and what comes back. When a fee applies or it is too late, open the screen instead |

The table's grouping is [inferred] from that sentence and from Apple's schemas, which cover sending and deleting but no purchase. How `requestConfirmation` looks when Siri's model calls the tool has not been measured here; try each one on a device.

An App Shortcut whose action you keep from Siri ("Place my order") loses its Siri phrase where the preview is active. The step-before tool is what covers it there; the shortcut itself stays for Spotlight, the Action button and builds outside the preview. Apple's article on app skills sketches a shopping skill that runs up to confirming the purchase, so the checkout can be part of a conversation; what stays with the person is the act that charges.


Record the excluded intents and the reason next to the conformances, so the next person does not re-litigate them.

## Adopting

A new intent that exists only on 27.3 and later takes the macro. If the target also supports earlier releases, mark the type `@available` as well (not built here with the macro). In a target shared with watchOS or tvOS, wrap it in the same `#if` as the extension below:

```swift
@AppIntent(.tool)
struct AddToCart: AppIntent {
    static let title: LocalizedStringResource = "Add to Cart"
    static let description = IntentDescription("Adds a product to the shopping cart.")

    @Parameter(title: "Item", description: "The product to add")
    var item: ProductEntity
    @Parameter(title: "Quantity", description: "How many to add", default: 1)
    var quantity: Int
    …
}

@AppIntent(.tool, schema: .journal.createEntry)   // Shortcuts-only domains
struct CreateEntryIntent { … }
```

An intent that also ships on earlier releases:

```swift
// ToolIntentConformances.swift — one file for all of them
#if !os(watchOS) && !os(tvOS)
@available(iOS 27.3, macOS 27.3, visionOS 27.3, *)
extension SnoozeTodoIntent: ToolIntent {}
#endif
```

- Gated extensions, not `@available` on the type: the intents keep working in Shortcuts and Spotlight on earlier releases.
- The built metadata changes in exactly one place per tool: `com.apple.link.systemProtocol.ToolIntent` is added to `systemProtocols`. Identity, parameters and saved shortcuts are untouched.
- **Toolchain:** the type does not exist in the 27.2 SDK, so this file does not build on Xcode 27.2. `#if compiler(>=…)` cannot separate the two (both Swift 6.4.2); `#if canImport(AppIntents, _version: 301.2)` can. Prefer building with 27.3 or later over shipping an underscored guard.
- **Shipping:** the code can go to external testers and the App Store. The system ignores it there, and Siri works with the app as it does outside the preview [Apple]. That implies App Shortcuts stay available to Siri in those builds [inferred].
- **What App Store users get meanwhile:** App Shortcuts, schema intents and `.system.searchInApp`. The last one opens your own search screen and sits next to a search tool without duplicating it: the tool returns results, the schema shows them. Say so in the tool's description.

## Metadata Siri reads

Fix these before trusting any Siri behaviour, then run the analyzer (`app-intents-testing`, rung 0.5):

- Every tool parameter has a description that says what the value means. An `AppEnum` mode parameter lists its cases in the description.
- `IntentDescription(_:categoryName:searchKeywords:)` with words people say that the title does not contain. This API exists since iOS 16, so it needs no gate.
- Entity property descriptions need `@Property(description:)`, which is **27.3-only on an entity that also ships earlier**. With a 27.0 deployment target they cannot be added yet; expect `SMA203` suggestions until then.

## App skills (`Skills.skillsbundle`)

A skill gives Siri's model task-level context and the order to use tools in. It is read on the person's device at runtime; it is not a coding-assistant skill. It is guidance, not a script: Siri does not run the listed tools in sequence, so a rule that has to hold belongs in the intent itself [Apple: Orchestrating complex actions with app skills].

```
<AppTarget>/Skills.skillsbundle/
└── Skills/
    └── tidy-lists-and-tags/
        └── SKILL.md      # frontmatter: name, description only
```

- **If the app target is a synchronized folder, putting the bundle inside it is enough.** It lands in Copy Bundle Resources without touching the project file, and the build writes `Metadata.appintents/Skills.skillsc` into the app [measured]. If the target is not synchronized, add the bundle through Xcode (File ▸ New ▸ File from Template ▸ Skills Bundle) — a bundle outside every build phase ships nothing and says nothing.
- **A malformed skill fails the build** [measured]: `SKILL.md:2: error: 'tidy-lists-and-tags': Invalid identifier format 'Tidy_Lists'` and `The 'name' field must match the parent directory name`, exit 65. Apple's guidance adds that while any error remains, *no* skill ships.
- One bundle per app target. Skill names have to be unique across the app, its extensions and embedded frameworks; with a duplicate, the system uses one of them, and which one is undefined [Apple].
- `name` is 1 to 64 lowercase letters, digits and single hyphens, and equals the directory name. `description` (one line, ≤ 1,024 characters) is the only thing read when choosing a skill: name the requests in the user's words, and say what the skill is *not* for. Quote it if it contains `: `.
- The body (≤ 10,000 characters) names tools by their **title in natural language** ("the Merge Lists tool"), never by Swift type name. Say the order, when to ask, and what not to do. Do not restate titles and descriptions.
- Write a skill only for a task that needs context or several tools in order. Every tool must still make sense without it.
- Put only `SKILL.md` in each folder. Siri supports no scripts, references or other frontmatter fields [Apple].

## Checking

1. Clean build, then `xcrun sirimetadataanalyzer <App>.app --format json` (and `--language` per shipping language). The JSON's `toolbox.skills` shows the compiled skill text.
2. On a device with 27.3 and Apple Intelligence (a skill cannot be tried in the simulator [Apple]): SiriEvaluations scenarios with `Calls` for each tool, `Calls(.disallowed)` for destructive tools the request should not reach, and `Loads(.required)` for each skill.
