# Automated statistics fetching on the new server

English | [日本語](AUTO_FETCH_ja.md)

## Scope and execution

The new server `153.127.51.230` fetches and converts HMD STMF and Japanese monthly population
and causes of death under `/home/magician/mstats/`. Nothing is installed on the old server.
`mstats-fetch.timer` runs daily from 05:15 Japan time with up to ten minutes of randomized delay;
persistent scheduling catches up after downtime.

`mstats-fetch.service` runs as magician. A shared lock prevents concurrent manual/timer runs.
Existing Web, Elasticsearch, cache workers and other scheduled jobs remain running.
The entire service has a 1 GiB memory maximum, no swap, and a one-core CPU quota.
Exceeding the limit stops the service; `ExecStopPost` records termination in its status file.

1. Read e-Stat's month tree to find consecutive newly published months.
2. Uniquely select the population table by five-year age group and sex, or cause-of-death storage
   table 6. Verify reference month and format; download CSV or the population report workbook.
3. Retain original files and provenance JSON. Convert Excel with a separate LibreOffice profile;
   add a month to the archive only after existing converters and validators pass. Keep existing months.
4. Authenticate to HMD and fetch the pooled CSV. Remove duplicate downloads with identical hashes.
5. Rebuild cumulative CSVs only when source hashes change. Japanese stages run sequentially:
   `monthly-csv`, `confirmed-csv`, `jp-yearly-csv`, `jp-infant-yearly-csv`. HMD uses `stmf-csv`.
   Failed stages do not advance successful fingerprints, so the next run retries conversion.

Publish prepared CSVs through the [dated-index import, verification and alias procedure](DATA_UPDATE.md).
The timer prepares CSVs and does not activate the public alias.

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
| `state/ready.json` | Last changed sources and latest CSV list; does not mean published |
| `logs/auto-fetch.log` | Retrieval and conversion log without credential values |
| `tmp/` | Disk-backed working directory; cumulative CSVs do not use RAM-backed `/tmp` |

Initial deployment from local staged code and external sources:

```sh
make -C cdeath test-fetch-estat
git add cdeath docs
make -C cdeath server-fetch-deploy
make -C cdeath server-fetch-seed
make -C cdeath server-fetch-credentials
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

Stop scheduling with `sudo systemctl disable --now mstats-fetch.timer`.
This does not stop an already running service. To interrupt it as well, separately run
`sudo systemctl stop mstats-fetch.service` and inspect the resulting state.
`server-fetch-run` starts asynchronously; check completion with `server-fetch-status`.
After deploying converter/Makefile changes, use `--rebuild` even if source files are unchanged.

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

## Deployment verification

December 7, 2026: actual automated downloads on the new server retrieved November population
as Excel and July causes as CSV, passing existing converters and validators. The resulting
9 population and 420 cause records matched conversion of the sources used for publication.
HMD authentication/download also succeeded on the new server with 137,220 input rows.
Full Linux regeneration completed from 17:25:04 to 17:44:10, with service exit 0 and status ready.
All nine series (2,598,643 records) matched the published CSV hashes. The daily timer is enabled.
The second run, 17:46:29–17:47:38, exited 0 with status unchanged and no regeneration.
Names, sizes and mtimes of all 34 import CSV/HMD archive files remained identical.
The next scheduled run is December 8, 05:15–05:25 JST. The public API's 3,873,138 records and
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
