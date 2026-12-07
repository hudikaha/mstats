# HMD and Japanese statistics update: record and rerun procedure

English | [日本語](DATA_UPDATE_ja.md)

Subsequent operating change (December 7, 2026): magician's 05:15 cron fetches, converts and applies
CSV differences. `mstats20261208` was copied once from the live index. The first December 8 run
switches the alias, then future runs update that same index. The new-index creation procedure below
is not repeated for each update. See [automated fetching and publication](AUTO_FETCH.md).

## Update scope on 2026-12-07

1. HMD STMF: pooled CSV updated October 26, 2026; 411,660 converted records through 2026w42.
2. Japanese population: monthly reports through November 2026. July onward was supplied as Excel; originals were retained and converted with LibreOffice. Revised final populations for October 2025–May 2026, based on the 2025 census, are read after the monthly reports and replace matching final-population IDs.
3. Japanese monthly causes: March–July 2026 added; August was not published when checked. The converter accepts Shift_JIS releases while preserving originals.
4. Japanese final deaths: 2025 added from the national month/age/sex/cause table; annual and weekly derivatives regenerated.
5. Japanese infant/perinatal mortality: 2000–2025 regenerated from the 2025 editions of tables 6-1 and 8-1.

The 2025 all-cause, both-sexes monthly total and generated annual count both equal 1,589,533.
Independent population controls are 122,733,000 for revised January 2026 final population,
122,598,000 for June 2026 final population, and 122,430,000 for November provisional population.

## New server and page references

The new server is `153.127.51.230`; imports must not target the old server.
Live inspection on December 7 found `mstats` pointing to `mstats20260819` (3,572,504 records),
while `morttr.rb` and `morttr2.rb` directly referenced `mstats20260821` (3,822,264 records).
The difference is the existing 249,760 COVID cases/deaths/vaccination CSV records, which are
retained in the new index. This does not represent a new OWID source download.
The August 19 index also retained the old `death_cause` name, renamed to `dname` in the August 21
index. Unchanged WPP, cancer, UN monthly, reconstructed OECD, Japanese observed weekly and
US official annual series are carried over from August 21 and compared against that index.
The newly generated Japanese and foreign HMD series are excluded from this carryover.

The update index is `mstats20261207`, copied from `mstats`, then populated with updated CSVs
and those overlays. Nine older HMD records absent from the new release are identified against
the actual old index and removed from the update index. The formal page receives the same file
checked under the development name and uses the `mstats` alias. Old indices, CGI files and
catalogs are retained for rollback.

## Sources and conversion

Keep source data, generated CSVs and credentials outside Git. Local data resides under
`~/work/mstats/`; server import data is under `/home/magician/mstats/data/`.
Monthly population workbooks reside in `popjp-reports/`; revised populations are in
`confirmed-update/pop-revised/`. Git-ignored links `cdeath/src/popjp-reports` and
`cdeath/src/popjp-revised` point to these external directories.

| Source | e-Stat statInfId | fileKind |
|---|---|---|
| Population reports July–November 2026 | 000040475813, 000040489775, 000040501636, 000040514717, 000040526812 | 4 |
| Monthly causes March–July 2026 | 000040479786, 000040497582, 000040510315, 000040520639, 000040535204 | 1 |
| Revised population October 2025–May 2026 | 000040526275 | 0 |
| National final deaths 2025 by month/age/sex/cause | 000040502951 | 1 |
| Infant table 6-1, 2025 | 000040502588 | 1 |
| Perinatal table 8-1, 2025 | 000040502652 | 1 |

Download example, preserving existing files:

```sh
make -C cdeath fetch-source \
  SOURCE_URL='https://www.e-stat.go.jp/stat-search/file-download?statInfId=000040502951&fileKind=1' \
  SOURCE_PATH="$HOME/work/mstats/confirmed-update/2025.csv"
```

Place final deaths in `cdeath/src/causejp-cfm/2025.csv`, infant/perinatal originals in
`cdeath/src/infantjp/2025-infant-6-1.csv` and `2025-perinatal-8-1.csv`, population reports in
`popjp-reports/YYYY-MM.xlsx`, and the revision workbook in `popjp-revised/revised.xlsx`.

```sh
make -C cdeath fetch-stmf
make -C cdeath fetch
make -C cdeath prepare-pop-reports prepare-pop-revisions
make -C cdeath csv
make -C cdeath confirmed-csv
make -C cdeath jp-yearly-csv jp-infant-yearly-csv stmf-csv
```

`fetch` uses the existing Codex search for monthly CSVs. Excel-only releases, final deaths
and revisions are downloaded separately from the verified sources above before conversion.
Finish `csv` before running `confirmed-csv`, then generate annual records. Do not run these
stages concurrently with `make -j`. Final-source years must be continuous from 1999.

## Importing and checking the new server

The existing Elasticsearch 7.14.0 stays running. A one-shot Logstash 7.14.0 Docker container
connects to 127.0.0.1:9200 through host networking. Ruby reads server credentials from an
external configuration file; credentials are not embedded in command lines or Git.
These steps do not stop Web, Elasticsearch or existing cron jobs.

```sh
make -C cdeath server-update-setup
make -C cdeath server-update-prepare UPDATE_INDEX=mstatsYYYYMMDD
make -C cdeath server-update-upload UPDATE_FILES='/absolute/path/a.csv /absolute/path/b.csv'
make -C cdeath server-update-import UPDATE_INDEX=mstatsYYYYMMDD UPDATE_FILES='/absolute/path/a.csv /absolute/path/b.csv'
make -C cdeath server-update-preserve UPDATE_INDEX=mstatsYYYYMMDD PRESERVE_INDEX=mstats20260821
make -C cdeath server-update-verify-preserved UPDATE_INDEX=mstatsYYYYMMDD PRESERVE_INDEX=mstats20260821
make -C cdeath server-update-verify UPDATE_INDEX=mstatsYYYYMMDD UPDATE_FILES='/absolute/path/a.csv /absolute/path/b.csv' REMOVED_IDS=/absolute/path/removed.json
make -C cdeath server-update-activate UPDATE_INDEX=mstatsYYYYMMDD EXPECTED_COUNT=N
```

The preserve commands above repair this update's split alias/page references. Routine future updates copy the unified current `mstats` index and do not carry data over from the old August 21 index.

`prepare` creates a fresh physical index and never deletes an existing index with the same name.
`import` refuses the live alias target, deletes only supplied CSV IDs, then indexes complete documents.
`verify` compares every supplied ID, value and source URL with the new index, and derives the total
from old-index counts, genuinely new IDs and explicit removed IDs. `activate` atomically switches
the alias only if its expected count matches. Pass all update CSVs together to `verify`; checking one
file alone cannot account for additions imported by other files.

The removed-ID JSON is a string array. `server-update-prune REMOVED_IDS=...` deletes those IDs
only from the update index. The server helper's `hmd-withdrawn` command compares the actual old
index against the new HMD CSV. Do not assume a local old CSV exactly matches the live index.

Rebuild the catalog with `make -C cdeath morttr-catalog-csv YEARLY_INDEX=...`; the public catalog's
index identifier and filename must match `mstats`. Input-dependent cache keys change with updated
data, so existing completed caches need not be deleted. Check one representative public page for
HTTP, embedded data, rendered DOM, loading completion and appearance.

## Work status

Completed December 7, 2026: data was imported into `mstats20261207` on the new server, and the
`mstats` alias and both page names now use that index. All 2,848,403 update-CSV records and
1,024,735 retained August 21 records were compared: 3,873,138 records, zero mismatches.
The public API confirmed the target index, 2025 final deaths, November population and Germany's
2026w41 record. Representative page MY31 passed HTTP/HTML and rendered-DOM checks; loading
disappeared, and the three panels, intervals and cumulative display were visually checked.
Rerun with `make -C cdeath server-update-public-check EXPECTED_COUNT=3873138` and
`make -C cdeath morttr-update-check`. Both page files have SHA-256
`0a041f9397f25278a701b47a75460e4a55749cb1f3788543466f9f3e71774606`.
Old indices and CGI/catalog backups under `/home/magician/backups/mstats-update-20261207/`
were retained. Local checks and the MY31 screenshot are in `cdeath/tmp/make/`; full comparison
logs are in `/home/magician/mstats/logs/` on the server, outside Git.

This initial update used local retrieval and conversion. The subsequent server-side fetching
setup, its verified scope, resource limits and operating status are documented in
[automated source fetching](AUTO_FETCH.md). Routine monthly fetching does not require Codex.

During import, Docker Logstash was found listening for its management API on all interfaces.
Temporary IPv4/IPv6 INPUT rejection rules were added only for TCP 9600, with comment
`mstats-import-temporary`; previous rules were saved under `/var/backups/mstats-update-20261207/`.
The helper now explicitly passes `--http.host 127.0.0.1` for future starts.
The import finished, its management listener disappeared, and only those temporary rules were removed.
The corrected loopback-only invocation also completed successfully in a one-shot run of the 104 infant/perinatal records.
