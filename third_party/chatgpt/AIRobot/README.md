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
`16bedc010b9ad6d529cd2538a49a97b52a176787`, under `pacote/AI Industrial`.
It uses only SysUtils and Math, with SI quantities, and no physical I/O.
The regression `multiphysics/tests/test_aimotionaxis.lpr` is the same as the
upstream test. Build and execution are pending CI verification.
