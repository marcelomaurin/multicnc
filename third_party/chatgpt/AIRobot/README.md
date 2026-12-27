# CHATGPT / AI Robot snapshot

Origin: `pacote/AI Industrial` of https://github.com/marcelomaurin/CHATGPT,
commit `1e0128d` (2026-12-20).

Units: `airobot_model`, `airobot_driver`, `airobot_fakedriver`,
`airobot_safety` (FCL only, no LCL). They depend on `aibase`
(`../AIUnified/aibase.pas` or the external `pacote/AI`).
Used by MultiArm. They are identical to the upstream files and use the
CHATGPT repository license (`../LICENSE`).

The MultiArm project searches the external CHATGPT `pacote/AI Industrial`
first, with this snapshot as a fallback for checkouts of the library that do not
contain these units yet (for example a feature branch or CI). Change the
component upstream first, then synchronize this copy.

## Motion axis (MultiPhysics PF1)

`aimotionaxis.pas` is copied byte-for-byte from CHATGPT main commit
`1e0028513ebe0489c08333f52bdf3152ee4ac900`, under `pacote/AI Industrial`.
It uses only SysUtils and Math, with SI quantities, no physical I/O, and an optional cooperative cancellation callback.
The regression `multiphysics/tests/test_aimotionaxis.lpr` is the same as the
upstream test. Build and execution are pending CI verification.
