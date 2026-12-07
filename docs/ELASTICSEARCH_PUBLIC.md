# Public Elasticsearch API

English | [日本語](ELASTICSEARCH_PUBLIC_ja.md)

`medicalfacts.info` publishes read-only searches for five datasets through
HTTPS and nginx. Elasticsearch remains authenticated; browsers and API clients
do not receive Elasticsearch credentials.

Server-side CGI uses the same read-only API through the loopback-only listener
at `http://localhost:9401/elastic/`, avoiding external DNS and TLS. CGI
that reads public datasets does not use `espass.txt`. Port 9401 is used because
8080 often collides with services such as WordPress and 9200-9400 are
Elasticsearch's own HTTP and transport ranges. To use another port, set the
CGI environment variable `MSTATS_ELASTIC_URL` (for example
`http://localhost:9401/elastic`) to match the nginx configuration.

```text
public name  Elasticsearch target
mstats       alias -> mstats20261207
kcor         alias -> kcor20260816
vdeath       alias -> vdeath20260816 (post-vaccination death data)
indiv        alias -> indiv20260816 (weekly-anonymized IND)
indivdth     alias -> indivdth20260816 (death-only weekly-anonymized individual records)
```

The public paths are limited to:

```text
/elastic/{mstats,kcor,vdeath,indiv,indivdth}/_search
/elastic/{mstats,kcor,vdeath,indiv,indivdth}/_count
/elastic/{mstats,kcor,vdeath,indiv,indivdth}/_mapping
/elastic/{mstats,kcor,vdeath,indiv,indivdth}/_field_caps
/elastic/{mstats,kcor,vdeath,indiv,indivdth}/_doc/{id}
```

Only `GET`, `POST`, and CORS preflight `OPTIONS` are accepted. Direct document
retrieval through `_doc/{id}` accepts only `GET` and `OPTIONS`. Elasticsearch
also enforces the `read` and `view_index_metadata` privileges in
`config/elasticsearch/public-reader-role.json`.

## Private credential

Create the following file outside the repository on the server:

```text
~/.config/mstats/espublic.txt
```

Its format is:

```text
account:password
```

The account is assigned only the public-reader role. The rendered nginx
configuration contains a Basic authorization value derived from this file and
must remain private under `/etc/nginx`.

## Deployment order

1. Create or update the Elasticsearch public-reader role.
2. Create the dedicated user from `espublic.txt`.
3. Render the private nginx configuration from the example.
4. Run `nginx -t`.
5. Reload nginx.
6. Test all five public names without client credentials.
7. Confirm write APIs and unrelated indices return 403 or 404.

Configure the internal listener from
`config/nginx/elasticsearch-internal.conf.example`, and never bind it to an
external interface.

Do not enable Elasticsearch anonymous authentication and do not put the
administrative account in nginx configuration.

See [Using the Elasticsearch API](ELASTICSEARCH_API.md) for client query
examples.

## Server migration on 2026-10-24

The medicalfacts.info CGI runtime and Elasticsearch moved to the new server shared
with ansinkoganei.org. The old server proxies requests during the DNS transition;
public URLs remain unchanged. Direct connections in `web/vaxx.rb`, the legacy URL
`web/mortality.rb`, and the cache worker `web/mortyear.rb` now also use port 9401.
These three files use a fixed port; `MSTATS_ELASTIC_URL` applies to paths using the
shared helper. This compatibility change only adjusts the migration endpoint and
does not extend the functionality of unmaintained pages.

## Completed DNS cutover and operational notes (document review: 2026-12-07)

DNS cutover completed on 2026-10-25. The new server is `153.127.51.230`, with
web root `/home/magician/fujikawa/covid19/`. At migration, CGI ran on host
Ruby 3.3.8 with fcgiwrap; Elasticsearch 7.14.0 ran in Docker container
`medicalfacts-elasticsearch-es-1`. CGI reads through `localhost:9401`.
Cron jobs, including the mortyear cache worker, moved to the new server.
The old server at `153.126.207.23` retained Web and ES for existing dependencies
and recovery.

Sources are the October 25 completion record in the separate workspace
`~/icloud/sakura/sites/medicalfacts/README.md` and `sakura/WORK_STATUS.md`.
The migration summary above is based on documents; certificate renewal was not
retested on December 7. The migration record lists the certificate
renewal dry-run as not performed.

Historical deployment examples and `SERVER ?= fujikawa.org` in `cdeath/Makefile`
remain. The limited checks of the new server's import environment are described below. Changing the host alone
does not establish that imports will work. Verify the target and configuration
before deployment or import. Interpret old pending items against their dates
and subsequent completion records.

### Checks during the same day's automated-fetch investigation

Read-only SSH checks confirmed Ruby 3.3.8, zsh, make, curl, unzip, the web root,
and the cache directory. Standard locations `/home/magician/mstats`,
`/home/magician/icloud/mstats`, `/Users`, `/usr/share/logstash/bin/logstash`, and
`~/.config/mstats/hmdpass.txt` were absent. Codex and Logstash were not on the
normal PATH; Python pandas, xlrd and openpyxl were unavailable. Other locations
and users were not investigated. The ordinary user could not access the Docker
socket, so running containers were not rechecked. A series aggregation through
the public mstats API returned HTTP 200.

Existing Makefiles retain macOS `date -j`, old server defaults and fixed `/Users`
paths. Automated server fetching needs a prepared environment and Linux-compatible
recipes. No data fetching, imports or cron changes were performed.

## Completed data update on 2026-12-07

After the initial inspection above, import helpers, configuration and data were installed under
`/home/magician/mstats/` on the new server. Logstash 7.14.0 ran in one-shot Docker containers;
existing Web, ES and cron services were not stopped. The `mstats` alias now points to
`mstats20261207` with 3,873,138 records. Both morttr page names use that alias. The column-name
cleanup and overlays from the August 21 index previously read by the page were retained.
See the [update record](DATA_UPDATE.md) for sources, full comparisons, public checks and the
server-fetch environment still to be built.

## Fixed-index updates from December 8 (configured December 7, 2026)

Magician's 05:15 JST cron fetches HMD/e-Stat, converts CSVs and applies differences.
All 3,873,138 records were copied from `mstats20261207` into `mstats20261208`; today's alias remains
unchanged. The first December 8 run switches `mstats` to the copy, then later runs correct/add rows
in that same index. No daily index recreation occurs; the original index is retained.
Cron owns scheduling, while a systemd service provides execution limits; the old timer is disabled.
See [automated fetching and publication](AUTO_FETCH.md) for configuration, tests and update history.
