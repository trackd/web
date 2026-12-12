# Recording sources

Use real inputs where they are safe and portable: the checked-out docs repository
for Show-GitManager, and read-only public repository workflow/issue views for
Show-GitHubManager. CI supplies GH_TOKEN through the job environment; it must
never appear in examples or casts. An empty repo should be presented as an empty
state, not filled with invented live GitHub activity.

Use explicit synthetic data for processes, sessions, remote systems and ADO.
Fullscreen should own an opt-in demo provider at the existing IMonitorSource /
backend boundary, not the recorder and not a separate mocked renderer. A demo
parameter set should bypass real authentication and expose no destructive actions.
An evolving deterministic source should produce repeatable timestamps, changing
CPU/memory/disk/network/GPU values and useful rows for all seven monitor tabs.
The real UI, update scheduling and SIXEL presenter then run normally. Record
20–40 seconds per chart view, navigate the tabs and retain marks after readiness.
For ADO, use seeded boards/work items/builds through the same backend interface.

The current monitor is still an explicitly labeled seven-frame replay. It proves
static layout/graphics loading, not motion. Replace it with the demo provider
recording before calling it a moving system-monitor showcase. Add acceptance for
multiple distinct image hashes while staying on a single tab, cleanup/replacement
of prior graphics, backward seek and bounded shared resource count.

The recorder child must start with TERM=xterm-256color, COLORTERM=truecolor and
NO_COLOR absent. Scope these settings to the standalone recording process. The
first prototype inherited NO_COLOR/TERM=dumb; application color was absent in its
raw casts. Rewind did not filter it and the asciicast schema was not responsible.

Keep PowerShell help/recording automation separate from site rendering. The
current PowerShell HTML generator is a preview implementation. Hugo or Astro can
consume the same normalized help, posts, release data and player components.
Choose that site engine before treating the preview generator as a maintained SSG.

Implemented interaction coverage includes file/Commander navigation, live log following and search, true SIXEL chart refresh/data/inspection, object-table nested/JSON/context views, designer drag/save/run, read-only local Git and public GitHub views, and shared layout discovery/export/import/cloning/binding workflows. There are 32 distinct displayed casts across 38 player instances on 17 reference pages. The help catalogue has 27 individually authored adaptations, 24 examples covered through shared workflows, and 9 deferred provider/remoting examples. These are not 60 unchanged standalone executions. Raw sources are separate, hash-linked downloads; explicit preparation cuts affect derived presentation timing only. Static monitor/ADO replays remain labeled and do not prove live provider updates.
