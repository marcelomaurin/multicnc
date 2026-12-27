# CHATGPT / AI Project Core snapshot

Origin: `pacote/AI Project Core` of https://github.com/marcelomaurin/CHATGPT,
commit `b31c7df` (2026-10-26).

Units: `aiprojectduration`, `aiundohistory`, `aijsonutils`, `aitaskgraph`,
`aiworkcalendar`, `aicpmscheduler`, `airesourceload`, `aitasktype`,
`aicostmodel`, `aidecisionlog`, `aireferencelog`, `aiconflictlog`, `aidocversions`, `aiapprovallog`, `aitasksheet`, `aiquantity`, `aisha256`, `aireviewcycle`, `aifeasibilitylog`, `aitextpack`, `aichattranscript`, `aibackgroundask` (added 2026-12-27) (FCL only, no LCL),
used by the MultiProject. They are identical to the upstream files and use the
CHATGPT repository license (`../LICENSE`).

Build tooling (`tools/verify_suite.py`) uses the external CHATGPT directory when
it contains these units, with this snapshot as a fallback for older pinned
library revisions (including CI). Change the component upstream first, then
synchronize this copy.
