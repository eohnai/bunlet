# Actions

Owns interactive local responses (approvals, questions and follow-ups) sent from the island back to agents over verified channels. Code: `Sources/HookReplies`, `Sources/NotchPetActionHook`.

## Specs
- `local-responses`: approve/deny permissions, answer multi-choice questions and send follow-ups only over verified local channels.
- `locked-screen-replies`: open proposal for replying while the screen is locked.

## Shared context
- Action socket contract: [local-actions-v1](../../contracts/local-actions-v1.md).
