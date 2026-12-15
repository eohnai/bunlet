# Interface direction

Bunlet uses its own **Warm Hardware Companion** visual language rather than cloning the reference Electron app's styling
([session island decisions](../specs/notch/session-island.md#decisions),
[settings decisions](../specs/settings/settings.md#decisions)). Behavioral contracts from
[reference adoption](reference-adoption.md#how-the-reference-works) still apply where adopted, while every visual
surface, transition, and control follows native macOS craft and Apple's fluid-interface principles.

## Truthful states

- Give every session state a clear visual posture and accessibility label. The current states omit Unknown.
- Missing quota never looks like zero remaining. A quota badge shows its last reading, and the popup says how old it is.
- Settings keeps four states apart for each agent: whether it is **on or paused**, whether its hooks are **connected**,
  what **health** checks show, and whether any session has been **seen**. A quiet agent is not "disconnected", and an
  empty session list is not a setup failure.
- A request shows only the actions its channel really supports, or terminal guidance, with plain-language status copy.

## Visual world and motion

- **Island:** pure `#000` outer shell so it fuses seamlessly with the MacBook hardware notch, paired with warm obsidian
  and stone-ivory interior surfaces, WCAG AA+ contrast text, and warm semantic accents.
- **Settings:** adaptive Light and Dark macOS appearance with native translucent `.sidebar` material, semantic grouped
  cards, direct agent row drill-down, and Reduce Transparency fallbacks.
- **Fluidity:** velocity-preserving SwiftUI springs for island open/close and pet-panel anchoring, 1:1 rubber-band
  pull-down feedback before pet detach, dock-target highlighting on return, and causal trackpad haptics.
- **Layout and interaction:** routine rows stay compact with clear hover and selection surfaces; project groups tighten
  header-to-row proximity; approval cards summarize common tool inputs up front with raw JSON behind a disclosure and
  distinct primary/secondary/deny buttons with shortcut keycaps. New events never take keyboard focus. Motion respects
  Reduce Motion, and translucent chrome respects Reduce Transparency.

## Brand

The white lionhead rabbit is the identity. A bespoke minimalist lionhead rabbit mark (`BunletMark`) represents Bunlet
across the closed pill, session rows, empty state, menu bar template icon, and Settings, shifting ear posture across
idle, working, attention, response-ready, and failed states. The [desktop pet](../specs/pets/pet.md#decisions) is the animated White Holland Lop.

## How to review UI changes

Use the Impeccable skill in its Operate mode: scanning, finishing the task, familiar controls and clear states come
before decoration. Check changes against Apple's Human Interface Guidelines and *Designing Fluid Interfaces* for macOS.
VoiceOver testing is excluded from acceptance at the user's request, but native labels, keyboard controls, Reduce
Motion, Reduce Transparency and focus behavior stay.
