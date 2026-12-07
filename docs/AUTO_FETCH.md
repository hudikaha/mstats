# Automated statistics fetching on the new server

English | [日本語](AUTO_FETCH_ja.md)

## Current scheduling and publication (changed December 7, 2026)

The new server `153.127.51.230` runs daily at **05:15 JST from magician's crontab**.
`mstats-fetch.timer` is disabled. Cron comments identify the index and `daily-update.rb` path.
Execution still uses `mstats-fetch.service` to retain a 1 GiB memory maximum, no swap,
one-core CPU quota, Nice 10 and two-hour timeout. Scheduling belongs exclusively to cron.

```cron
# BEGIN mstats automatic update
# HMD/e-Stat fetch -> CSV -> mstats20261208 (05:15 JST); service keeps memory/CPU limits
# runner: /home/magician/mstats/repo/cdeath/bin/daily-update.rb
15 5 * * * /usr/bin/sudo -n /usr/bin/systemctl start mstats-fetch.service >> /home/magician/mstats/logs/cron.log 2>&1
# END mstats automatic update
```

The initial copy moved all 3,873,138 records from `mstats20261207` into `mstats20261208`.
The public alias still targets December 7's index today. The first December 8 run switches
`mstats` to the copy; later runs update **that same fixed `mstats20261208` index**.
No daily index is created. The December 7 index is retained.

1. From the configured start date, ensure the alias points to the fixed target. Earlier runs do not switch it.
2. Find consecutive new e-Stat months and uniquely match population by five-year age/sex or death
   storage table 6, including reference month and format. Preserve CSV/Excel originals and provenance.
3. Authenticate to HMD using stored credentials; remove duplicate pooled downloads with identical hashes.
4. Only changed sources trigger timestamped CSV generation and existing validation. Japanese stages:
   `monthly-csv`, `confirmed-csv`, `jp-yearly-csv`, `jp-infant-yearly-csv`; HMD uses `stmf-csv`.
5. In the same job, compare completed CSV hashes with the last applied files. Read changed CSVs and
   bulk-index only corrected/new documents, replacing complete documents by ID. Remove only IDs
   withdrawn from the previous CSV; preserve IDs transferred to another current CSV.
6. Check readback and counts adjusted for additions/deletions, rebuild the menu catalog from ES,
   and install it atomically. Failed work remains pending for retry in the same index. No approval
   wait or Codex invocation is inserted.

Identical hashes cause no document writes. Changed formatting with identical values also causes no data writes.
Retain the previously applied CSVs: withdrawn-ID detection depends on them.
Successful runs that changed data append row counts and timestamps to `logs/index-updates.jsonl`
for observing actual update frequency.

## Paths and rerunning

All paths below are relative to `/home/magician/mstats/`.

| Path | Contents |
|---|---|
| `repo/` | Staged Git tree, recorded in `DEPLOYED_TREE`, without history or private documents |
| `source/popjp`, `source/causejp` | Monthly source/validated converted CSV archives |
| `source/originals/pop`, `source/originals/death` | Downloaded originals and provenance JSON |
| `source/stmf` | Original HMD CSVs and current `stmf.csv` |
| `source/causejp-cfm`, etc. | Existing final deaths, old/revised population and infant inputs |
| `data/` | Timestamped import CSVs |
| `state/fetch-status.json` | Last run: `running`, `unchanged`, `ready` or `failed` |
| `state/converted-sources.json` | Last successfully converted source hashes |
| `state/ready.json` | Validated CSVs; applied publication/index recorded after success |
| `state/update-config.json` | Fixed index, start date and source index; outside Git |
| `state/published-csv.json` | Last applied paths/hashes and pending catalog work |
| `state/publish-status.json`, `state/daily-status.json` | Publication and whole-job results |
| `logs/index-updates.jsonl` | Successful runs with actual data changes |
| `logs/auto-fetch.log` | Retrieval and conversion log without credential values |
| `tmp/` | Disk-backed working directory; cumulative CSVs do not use RAM-backed `/tmp` |

This migration starts from an existing verified `ready.json`; copy and seed are initial-only steps:

```sh
make -C cdeath test-publish-csv
git add cdeath docs
make -C cdeath server-fetch-deploy
# Initial setup only; already completed in this migration.
make -C cdeath server-update-prepare UPDATE_INDEX=mstats20261208
make -C cdeath server-publish-seed PUBLISH_INDEX=mstats20261208 PUBLISH_START=2026-12-08
make -C cdeath server-fetch-enable
make -C cdeath server-fetch-run
make -C cdeath server-fetch-status
```

`server-fetch-deploy` archives the current Git index: stage intended changes before deployment.
Seeding does not overwrite existing server files. Credentials travel over SSH from the external
`~/.config/mstats/hmdpass.txt`; the server copy is owned by magician, mode 0600.
Routine runs require neither Codex/OpenAI nor an e-Stat API key. Dependencies are Ruby, Nokogiri,
zsh and LibreOffice Calc. Ruby replaces macOS-only date arithmetic; LibreOffice launch differs by OS.

Force rebuilding on the server:

```sh
ruby /home/magician/mstats/repo/cdeath/bin/auto-fetch.rb /home/magician/mstats --rebuild
```

Stop scheduling by removing only the marked mstats block with `crontab -e`.
Stop active work separately with `sudo systemctl stop mstats-fetch.service`.
`server-fetch-run` starts asynchronously; `server-fetch-status` shows cron, fetch and publication state.
After converter changes, run `--rebuild`, then `publish-csv.rb run /home/magician/mstats`.
Standalone `auto-fetch.rb` fetches/converts; cron's `daily-update.rb` immediately continues to publication.

## Cron and incremental-publication verification (December 7, 2026)

- The copy task created 3,873,138 records with zero conflicts/failures. Today's public alias was retained.
- A temporary record was added, corrected and withdrawn in the inactive copy. Readback and counts
  passed at every step; the probe was removed and the count returned to 3,873,138.
- Normalized documents matched 27 records sampled across nine CSVs. A read-only check under
  tomorrow's condition returned `changed_files=[]`. Unit tests cover the start date, fixed-index reuse,
  zero writes for unchanged values, and IDs transferred between CSVs.
- Catalog rebuilding through ES completed into a separate cache: 239 locations and 58,212 series.
- Today's manual run of the cron service completed at 19:37:19: fetching was unchanged and
  publication returned `not_started` because its start date is December 8. Other cron entries were
  preserved; backups reside in server `logs/crontab-before-*.txt`, mode 0600.
- Repeatable targets: `test-publish-csv`, `server-publish-test-live` (inactive copies only),
  `server-publish-check`, `server-publish-catalog-check`. Runtime configuration: `state/update-config.json`.

## When AI or human input is needed

| Condition | AI invocation | Human authentication/review |
|---|---|---|
| Routine HMD update | None | None; stored account authenticates automatically |
| New Japanese monthly population/death release | None | None; public e-Stat files |
| Expired HMD password, renewed agreement or additional authentication | Not automatic | Resolve account requirements, then update private configuration |
| Missing/ambiguous table, format change or month gap | Not automatic | Review meaning and parser changes; AI may assist investigation |
| New final-death/infant/perinatal year | Outside routine fetching | Verify annual table/statInfId, update converter/Makefile year selection, attribution and originals |
| Census revisions or corrections to archived months | Outside routine fetching | Review scope and precedence, prepare validated input CSVs, run `--rebuild` |

Automatic discovery of annual releases, retrospective revisions and archived-month corrections
is not implemented; daily status does not claim those were checked. Existing months are not
silently replaced by redownloads. Reviewed final/revised sources enter cumulative CSVs on the next
hash change or `--rebuild`. Convert and validate revised population Excel before placing input CSVs
in `source/popjp-revised`; adding a workbook alone does not refresh the converted inputs.

## Initial fetch/conversion verification (before migration from timer to cron)

December 7, 2026: actual automated downloads on the new server retrieved November population
as Excel and July causes as CSV, passing existing converters and validators. The resulting
9 population and 420 cause records matched conversion of the sources used for publication.
HMD authentication/download also succeeded on the new server with 137,220 input rows.
Full Linux regeneration completed from 17:25:04 to 17:44:10, with service exit 0 and status ready.
All nine series (2,598,643 records) matched the published CSV hashes. At that stage, the daily timer was enabled.
The second run, 17:46:29–17:47:38, exited 0 with status unchanged and no regeneration.
Names, sizes and mtimes of all 34 import CSV/HMD archive files remained identical.
The initial timer scheduled December 8, 05:15–05:25 JST; it was later replaced by the cron above. The public API's 3,873,138 records and
three representative documents were rechecked. Evidence is retained in server
`state/fetch-initial-20261207.json`, `state/ready-initial-20261207.json`,
`state/repeat-check-20261207.json` and `logs/auto-fetch.log`. The nine-series hash comparison
is also logged locally at `cdeath/tmp/make/server-fetch-baseline-20261207.log`.
Completed public-statistics CSVs are mode 0644. `server-fetch-check-readable` confirmed all nine
headers were readable by UID 1000 in the actual Logstash image, with networking disabled and
a read-only mount; it does not start an import. Credentials remain 0600 and service umask protects
state and logs.

The initial full regeneration exhausted memory; the kernel logged an OOM kill of that Ruby process
at 17:01 on December 7. SSH and the public API became temporarily unresponsive. After recovery,
the public API again returned 3,873,138 records and the existing ES container remained running.
That first run had no memory cap and the timer had not yet been registered. The cgroup limits
above were added to prevent a repeat.

Weekly conversion now calculates and spools one cause/sex at a time, then restores ID ordering
with a 64 MiB external sort. CSV input is streamed rather than retained twice. Besides the small
comparison test, `make -C cdeath check-weekly-bounded` confirmed byte-identical output for all
1,897,432 existing weekly records. Validator sorts also have a 64 MiB limit.

Subsequent runs also stopped at the service's 1 GiB limit while the public API remained responsive.
The server mounts `/tmp` as tmpfs, so spooled CSVs still consumed RAM. `TMPDIR` now points to
disk-backed `/home/magician/mstats/tmp`; approximately 571 MiB left by two stopped workers was
removed from tmpfs. Linux additionally releases flushed spool cache. Automated runs avoid duplicate
intermediate weeks: `monthly-csv` prepares monthly files, then `confirmed-csv` generates the
confirmed-priority weekly series once. The old-population converter also normalizes trailing spaces
retained by Linux LibreOffice exports.

HMD conversion now spools by country and externally sorts, producing byte-identical output for all
411,660 records. Local peak RSS was approximately 819 MiB for Japanese weeks and 632 MiB for HMD.
Recheck with `check-weekly-bounded`, `check-stmf-bounded`, `server-fetch-test-live` and
`server-fetch-verify-baseline`. The last target compares nine series with the published December 7
hashes; it is date-specific and must not be included in routine runs after sources change.

## Existing mortyear cache cron inspection (December 7, 2026)

This separate per-minute simulation-cache worker was left unchanged. Actual cron invocations were
confirmed at 19:40–19:42. The queue was empty; 14 completed cache files had last been generated
on September 17. However, 11 files use the current v3 format, and before content inspection their
access times included a reference today at 19:21. No recent computation was observed, but the cache
function cannot be classified as unused. Cron calls the older `mortyear.rb` (v2 key-generation code),
while formal `morttr.rb` generates v3 keys. Self-contained queue keys mean that difference alone
cannot prove the worker is nonfunctional. Consider aligning the worker if retaining it; browser
calculation fallback also remains available.
