# FSEvents removal of a watched directory, raw notify versus notify-debouncer-full

Run 46314344966 on macos-latest (job `full`, 162 runs, and job `serial`, 72
runs).  `fsprobe/` is a standalone program with notify 8.2.2 and
notify-debouncer-full 0.7.0.  Raw notify reports `Create(Folder)` plus
`Remove(Folder)` for the removed directory in every variant; the debouncer
drops the pair (its `was_created` rule) in 0 to 1 of 3 runs.
