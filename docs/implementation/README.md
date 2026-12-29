# Implementation

Use this table to find code changes, setup work and decisions about what to build.
Follow the link to update the checkbox in the feature spec.

[Verification](../verification/README.md) · [Current work](../STATUS.md) · [All specs](../specs/README.md)

## Existing features

| Feature | Work |
| --- | --- |
| [Local responses](../specs/actions/local-responses.md#implementation) | Check which agents can forward questions. Decide whether Connect still needs the Stop hook. |
| [OpenCode](../specs/sessions/opencode-setup.md#implementation) | Decide whether a click should return to the desktop app. |
| [Continuous integration](../specs/automation/ci.md#open-work) | Extend automated checks and the build matrix. Set up merge rules. |
| [App verification](../specs/automation/app-verification.md#open-work) | Decide whether CI should run the check. |
| [Resource efficiency](../specs/notch/resource-efficiency.md#implementation) | Remove unnecessary idle work if profiling finds any. |

## Island pages

All four pages are ready for verification.

| Feature | Work |
| --- | --- |
| [System graphs](../specs/notch/system-graphs.md#implementation) | Identify supported temperature sensors. |
| [Keep Awake](../specs/notch/keep-awake.md#implementation) | Investigate closed lids separately. |
