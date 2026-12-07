SHELL := /bin/zsh
.SHELLFLAGS := -eu -o pipefail -c
.DEFAULT_GOAL := help

# Target flow
#
#   make (default) -> help
#   check          -> source-month checks -> temporary pop/death conversion -> CSV checks
#   csv            -> source-month checks -> manifest comparison
#                     -> changed: timestamped pop/monthly-death/weekly-death CSV creation and checks
#                     -> unchanged: print the next months and e-Stat URLs
#   fetch          -> fetch-pop -> fetch-death
#   fetch-pop      -> Codex searches e-Stat -> saves new population source CSVs
#   fetch-death    -> Codex searches e-Stat -> saves new cause-of-death source CSVs
#   cod, codtr     -> csv
#                     -> CSV created: upload -> logstash
#                     -> no CSV created: stop after the URL guidance
#   all            -> fetch -> cod
#   upload         -> scp latest CSVs -> update server symlinks
#   logstash       -> stop service -> run server-side mstats2026.conf once

ROOT := $(abspath $(dir $(lastword $(MAKEFILE_LIST))))
POP_ARCHIVE_DIR ?= $(ROOT)/src/popjp
POP_REVISION_DIR ?= $(ROOT)/src/popjp-revised
POP_REPORT_DIR ?= $(ROOT)/src/popjp-reports
SOURCE_URL ?=
SOURCE_PATH ?=
SOFFICE_RUN := $(if $(filter Darwin,$(shell uname -s)),launchctl asuser $(shell id -u)) soffice
DCAUSE_SOURCE_DIR ?= $(ROOT)/src/causejp
DCAUSE_CFM_DIR ?= $(ROOT)/src/causejp-cfm
DCAUSE_CFM_YEARLY_DIR ?= $(ROOT)/src/causejp-cfm-yearly
POP_CFM_LEGACY_DIR ?= $(ROOT)/src/popjp-cfm-legacy
STMF_DIR ?= $(ROOT)/src/stmf
STMF_SOURCE ?= $(STMF_DIR)/stmf.csv
US_MORTYEAR_SOURCE ?= $(ROOT)/import/us-mortyear-series.csv
JP_INFANT_DIR ?= $(ROOT)/src/infantjp
JP_INFANT_SOURCE ?= $(JP_INFANT_DIR)/2025-infant-6-1.csv
JP_PERINATAL_SOURCE ?= $(JP_INFANT_DIR)/2025-perinatal-8-1.csv
WPP_DIR ?= $(ROOT)/src/wpp
WPP_BASE_URL := https://population.un.org/wpp/assets/Excel%20Files/1_Indicator%20(Standard)/CSV_FILES
WPP_DEMOGRAPHIC := $(WPP_DIR)/WPP2024_Demographic_Indicators_Medium.csv.gz
WPP_DEATH_HIST := $(WPP_DIR)/WPP2024_DeathsBySingleAgeSex_Medium_1950-2023.csv.gz
WPP_DEATH_PROJ := $(WPP_DIR)/WPP2024_DeathsBySingleAgeSex_Medium_2024-2100.csv.gz
WPP_EXPOSURE_HIST := $(WPP_DIR)/WPP2024_PopulationExposureBySingleAgeSex_Medium_1950-2023.csv.gz
WPP_EXPOSURE_PROJ := $(WPP_DIR)/WPP2024_PopulationExposureBySingleAgeSex_Medium_2024-2100.csv.gz
OECD_DIR ?= $(ROOT)/src/oecd
OECD_MIM_SOURCE ?= $(OECD_DIR)/maternal-infant-mortality.csv
OECD_MIM_URL := https://sdmx.oecd.org/public/rest/v1/data/OECD.ELS.HD,DSD_HEALTH_STAT@DF_MIM,1.1/.A.INM+PERM..........?startPeriod=2000&dimensionAtObservation=AllDimensions
UN_MONTHLY_DIR ?= $(ROOT)/src/un
UN_MONTHLY_ARCHIVE ?= $(UN_MONTHLY_DIR)/un-monthly-mortality.zip
UN_MONTHLY_SOURCE ?= $(UN_MONTHLY_DIR)/UNdata_Export_mortality.csv
UN_MONTHLY_URL := https://data.un.org/Handlers/DownloadHandler.ashx?DataFilter=tableCode%3A65&DataMartId=POP&Format=csv
EXDEATHS_DIR ?= $(ROOT)/src/exdeaths
EXDEATHS_ALL ?= $(EXDEATHS_DIR)/Observed.csv
EXDEATHS_CAUSE_ARCHIVE ?= $(EXDEATHS_DIR)/Observed.csv.zip
EXDEATHS_CAUSE_DIR ?= $(EXDEATHS_DIR)/cause
EXDEATHS_URL := https://exdeaths-japan.org/data/Observed.csv
EXDEATHS_CAUSE_URL := https://exdeaths-japan.org/data/Observed.csv.zip
NCC_SOURCE_DIR ?= $(ROOT)/../var/hpvvhv/handoff_data
NCC_MORTALITY_SOURCE ?= $(NCC_SOURCE_DIR)/cancer_mortality(1958-2024).xls
MCIJ_INCIDENCE_SOURCE ?= $(NCC_SOURCE_DIR)/cancer_incidence(1975-2015).xls
NCR_INCIDENCE_SOURCE ?= $(NCC_SOURCE_DIR)/cancer_incidenceNCR(2016-2023).xls
DATA_DIR ?= $(ROOT)/out
STATE_DIR ?= $(ROOT)/tmp/make
CATALOG_DIR ?= $(STATE_DIR)/catalog
NCC_PYTHON_DIR ?= $(STATE_DIR)/ncc-python
OWID_DIR ?= $(ROOT)/src/owid
OWID_CASES_DEATHS ?= $(OWID_DIR)/cases_deaths.csv
OWID_VACCINATIONS ?= $(OWID_DIR)/vaccinations_global.csv
OWID_PREFECTURE ?= $(OWID_DIR)/prefecture.ndjson
OWID_CASES_DEATHS_URL := https://catalog.ourworldindata.org/garden/covid/latest/cases_deaths/cases_deaths.csv
OWID_VACCINATIONS_URL := https://catalog.ourworldindata.org/garden/covid/latest/vaccinations_global/vaccinations_global.csv
MORTTR ?= $(ROOT)/../web/morttr.rb
MORTTR_QR ?= $(ROOT)/../web/qr/morttr.rb.svg
MORTTR_URL ?= https://medicalfacts.info/morttr.rb

POP_URL := https://www.e-stat.go.jp/stat-search/files?page=1&layout=datalist&toukei=00200524&tstat=000000090001&cycle=1&tclass1=000001011678&cycle_facet=tclass1&tclass2val=0
DCAUSE_URL := https://www.e-stat.go.jp/stat-search/files?page=1&layout=datalist&toukei=00450011&tstat=000001028897&cycle=1&tclass1=000001053058&tclass2=000001053060&tclass3val=0

SERVER ?= fujikawa.org
SERVER_MSTATS_DIR ?= mstats
SERVER_WEB_DIR ?= fujikawa/covid19
YEARLY_INDEX ?= mstats20260819
SOURCE_INDEX ?= mstats20260818
LOGSTASH ?= /usr/share/logstash/bin/logstash
CODEX ?= codex
UPDATE_SERVER ?= magician@153.127.51.230
UPDATE_DIR ?= /home/magician/mstats
UPDATE_INDEX ?= mstats$(shell date +%Y%m%d)
UPDATE_FILES ?=
REMOVED_IDS ?=
EXPECTED_COUNT ?=
PRESERVE_INDEX ?=
UPDATE_QUERY ?= l=ja&period=weekly&mode=country&metric=deaths&c=jpn~deu~eng&from=2019&algo=farrington&ref=2015-2019&deficit=1&covid=1&vaxx=1
UPDATE_CHECK_ID ?= MY31
UPDATE_CHECK_PORT ?= 9449
UPDATE_CONTROL_FILE ?= $(ROOT)/test/update-controls-20261207.json
FETCH_ROOT ?= $(UPDATE_DIR)
PUBLISH_INDEX ?= mstats20261208
PUBLISH_START ?= 2026-12-08

.PHONY: test-publish-csv server-publish-seed server-publish-check server-publish-catalog-check server-publish-test-live
test-publish-csv:
	ruby "$(ROOT)/test/publish-csv-test.rb"

server-publish-seed:
	ssh $(UPDATE_SERVER) 'ruby $(FETCH_ROOT)/repo/cdeath/bin/publish-csv.rb seed $(FETCH_ROOT) $(PUBLISH_INDEX) $(PUBLISH_START)'

server-publish-check:
	ssh $(UPDATE_SERVER) 'ruby $(FETCH_ROOT)/repo/cdeath/bin/publish-csv.rb check $(FETCH_ROOT)'

server-publish-test-live:
	ssh $(UPDATE_SERVER) 'ruby $(FETCH_ROOT)/repo/cdeath/test/publish-csv-live.rb $(FETCH_ROOT)'

server-publish-catalog-check:
	ssh $(UPDATE_SERVER) 'mkdir -p $(FETCH_ROOT)/state/catalog-check; sudo -n systemd-run --quiet --wait --collect --pipe --unit=mstats-catalog-check --property=User=magician --property=MemoryMax=1G --property=MemorySwapMax=0 --property=CPUQuota=100% --property=Nice=10 --setenv=HOME=/home/magician --setenv=TMPDIR=$(FETCH_ROOT)/tmp --setenv=REQUEST_METHOD=GET /usr/bin/ruby /home/magician/fujikawa/covid19/morttr.rb --index mstats --cache-dir $(FETCH_ROOT)/state/catalog-check --rebuild-catalog'

.PHONY: auto-fetch monthly-csv server-fetch-deploy server-fetch-seed server-fetch-credentials server-fetch-run server-fetch-enable server-fetch-status server-fetch-verify-baseline server-fetch-check-readable server-fetch-test-live test-fetch-estat test-weekly-bounded test-validator-sort check-weekly-bounded check-stmf-bounded
auto-fetch:
	ruby "$(ROOT)/bin/auto-fetch.rb" "$(FETCH_ROOT)"

# 自動処理では確定値優先の週次をconfirmed-csvで一度だけ作る。
# Automated runs generate confirmed-priority weeks once in confirmed-csv.
monthly-csv:
	@pop_sources=("$(POP_ARCHIVE_DIR)"/*.csv(N)); death_sources=("$(DCAUSE_SOURCE_DIR)"/*.csv(N)); revisions=("$(POP_REVISION_DIR)"/*.csv(N)); \
	 $(VALIDATE_MONTHS); validate_months pop "$${pop_sources[@]}"; validate_months death "$${death_sources[@]}"; \
	 mkdir -p "$(DATA_DIR)" "$(STATE_DIR)"; stamp=$$(date +%Y%m%d-%H%M%S); \
	 pop="$(DATA_DIR)/jp-pop-$$stamp.csv"; death="$(DATA_DIR)/jp-dcause-$$stamp.csv"; \
	 trap 'rm -f "$$pop.tmp" "$$death.tmp"' EXIT; \
	 ruby "$(ROOT)/import/jp-pop.rb" "$${pop_sources[@]}" "$${revisions[@]}" > "$$pop.tmp"; \
	 ruby "$(ROOT)/import/jp-dcause.rb" "$${death_sources[@]}" > "$$death.tmp"; \
	 ruby "$(ROOT)/bin/validate-mstats-csv.rb" --require-src-url "$$pop.tmp" "$$death.tmp"; \
	 mv "$$pop.tmp" "$$pop"; mv "$$death.tmp" "$$death"; echo "created $$pop"; echo "created $$death"

test-fetch-estat:
	ruby "$(ROOT)/test/fetch-estat-test.rb"

test-weekly-bounded:
	ruby "$(ROOT)/test/weekly-bounded-test.rb"

test-validator-sort:
	ruby "$(ROOT)/test/validator-sort-test.rb"

check-stmf-bounded:
	@mkdir -p "$(STATE_DIR)/bounded"; baseline=("$(DATA_DIR)"/stmf-weekly-<->-<->.csv(Nom)); test -n "$$baseline[1]"; \
	 /usr/bin/time $(if $(filter Darwin,$(shell uname -s)),-l,-v) ruby "$(ROOT)/import/stmf-weekly.rb" "$(STMF_SOURCE)" \
	 > "$(STATE_DIR)/bounded/stmf.csv" 2> "$(STATE_DIR)/bounded/stmf-time.log"; \
	 cmp "$(STATE_DIR)/bounded/stmf.csv" "$$baseline[1]"; echo 'bounded STMF CSV matches existing baseline byte for byte'

check-weekly-bounded:
	@mkdir -p "$(STATE_DIR)/bounded"; \
	 old=("$(DATA_DIR)"/jp-pop-cfm-legacy-<->-<->.csv(Nom)); pop=("$(DATA_DIR)"/jp-pop-<->-<->.csv(Nom)); \
	 cfm=("$(DATA_DIR)"/jp-dcause-cfm-<->-<->.csv(Nom)); current=("$(DATA_DIR)"/jp-dcause-<->-<->.csv(Nom)); baseline=("$(DATA_DIR)"/jp-dcause-weekly-<->-<->.csv(Nom)); \
	 test -n "$$old[1]" -a -n "$$pop[1]" -a -n "$$cfm[1]" -a -n "$$current[1]" -a -n "$$baseline[1]"; \
	 { head -1 "$$old[1]"; tail -n +2 "$$old[1]"; tail -n +2 "$$pop[1]"; } > "$(STATE_DIR)/bounded/pop.csv"; \
	 /usr/bin/time $(if $(filter Darwin,$(shell uname -s)),-l,-v) ruby "$(ROOT)/import/jp-dcause-weekly.rb" \
	 --population "$(STATE_DIR)/bounded/pop.csv" --preferred-monthly "$$cfm[1]" "$$current[1]" \
	 > "$(STATE_DIR)/bounded/weekly.csv" 2> "$(STATE_DIR)/bounded/time.log"; \
	 cmp "$(STATE_DIR)/bounded/weekly.csv" "$$baseline[1]"; echo 'bounded weekly CSV matches existing baseline byte for byte'

server-fetch-deploy:
	@mkdir -p "$(STATE_DIR)"; tree=$$(git -C "$(ROOT)/.." write-tree); printf '%s\n' "$$tree" > "$(STATE_DIR)/fetch-tree.txt"; git -C "$(ROOT)/.." archive --format=tar.gz --output="$(STATE_DIR)/fetch-repo.tar.gz" "$$tree"
	ssh $(UPDATE_SERVER) 'mkdir -p $(FETCH_ROOT)/repo $(FETCH_ROOT)/source $(FETCH_ROOT)/state $(FETCH_ROOT)/logs $(FETCH_ROOT)/tmp'
	scp "$(STATE_DIR)/fetch-repo.tar.gz" $(UPDATE_SERVER):$(FETCH_ROOT)/fetch-repo.tar.gz
	ssh $(UPDATE_SERVER) 'set -eu; tar -xzf $(FETCH_ROOT)/fetch-repo.tar.gz -C $(FETCH_ROOT)/repo; rm $(FETCH_ROOT)/fetch-repo.tar.gz; sudo -n apt-get install -y --no-install-recommends ruby-nokogiri libreoffice-calc zsh'
	scp "$(STATE_DIR)/fetch-tree.txt" $(UPDATE_SERVER):$(FETCH_ROOT)/repo/DEPLOYED_TREE
	ssh $(UPDATE_SERVER) 'mkdir -p $(FETCH_ROOT)/repo/cdeath/src; for name in popjp causejp causejp-cfm causejp-cfm-yearly popjp-cfm-legacy popjp-revised infantjp stmf; do mkdir -p $(FETCH_ROOT)/source/$$name; ln -sfn $(FETCH_ROOT)/source/$$name $(FETCH_ROOT)/repo/cdeath/src/$$name; done'

server-fetch-seed:
	@for name in popjp causejp causejp-cfm causejp-cfm-yearly popjp-cfm-legacy popjp-revised infantjp stmf; do \
	 test -d "$(ROOT)/src/$$name" || { echo "source directory missing: $$name"; exit 1; }; \
	 rsync -rL --ignore-existing "$(ROOT)/src/$$name/" $(UPDATE_SERVER):$(FETCH_ROOT)/source/$$name/; done

server-fetch-credentials:
	@test -s "$(HOME)/.config/mstats/hmdpass.txt"
	ssh $(UPDATE_SERVER) 'set -eu; tmp=$$(mktemp); trap '\''rm -f "$$tmp"'\'' EXIT; cat > "$$tmp"; sudo -n install -m 600 -o magician -g magician "$$tmp" /home/magician/.config/mstats/hmdpass.txt' < "$(HOME)/.config/mstats/hmdpass.txt"

server-fetch-run:
	ssh $(UPDATE_SERVER) 'sudo -n systemctl start --no-block mstats-fetch.service; systemctl show mstats-fetch.service -p ActiveState -p SubState'

server-fetch-enable:
	@test "$(FETCH_ROOT)" = /home/magician/mstats || { echo 'systemd templates require the documented server path'; exit 1; }
	ssh $(UPDATE_SERVER) 'set -eu; if systemctl cat mstats-fetch.timer >/dev/null 2>&1; then sudo -n systemctl disable --now mstats-fetch.timer; fi; sudo -n touch $(FETCH_ROOT)/logs/auto-fetch.log; sudo -n chown magician:magician $(FETCH_ROOT)/logs/auto-fetch.log; sudo -n chmod 640 $(FETCH_ROOT)/logs/auto-fetch.log; sudo -n install -m 644 $(FETCH_ROOT)/repo/cdeath/config/systemd/mstats-fetch.service /etc/systemd/system/; sudo -n systemctl daemon-reload; ruby $(FETCH_ROOT)/repo/cdeath/bin/install-fetch-cron.rb $(FETCH_ROOT)'

server-fetch-status:
	ssh $(UPDATE_SERVER) 'crontab -l; cat $(FETCH_ROOT)/state/fetch-status.json; test ! -e $(FETCH_ROOT)/state/publish-status.json || cat $(FETCH_ROOT)/state/publish-status.json; test ! -e $(FETCH_ROOT)/state/daily-status.json || cat $(FETCH_ROOT)/state/daily-status.json'

server-fetch-verify-baseline:
	ssh $(UPDATE_SERVER) 'ruby $(FETCH_ROOT)/repo/cdeath/bin/check-fetch-baseline.rb $(FETCH_ROOT) $(FETCH_ROOT)/repo/cdeath/test/fetch-baseline-20261207.json'

server-fetch-check-readable:
	ssh $(UPDATE_SERVER) 'ruby $(FETCH_ROOT)/repo/cdeath/bin/check-fetch-readable.rb $(FETCH_ROOT)'

server-fetch-test-live:
	ssh $(UPDATE_SERVER) 'ruby $(FETCH_ROOT)/repo/cdeath/test/fetch-estat-live.rb $(FETCH_ROOT)'

.PHONY: fetch-source prepare-pop-reports prepare-pop-revisions
fetch-source:
	@test -n "$(SOURCE_URL)" -a -n "$(SOURCE_PATH)" || { echo 'SOURCE_URL and SOURCE_PATH are required'; exit 1; }
	@if test -s "$(SOURCE_PATH)"; then echo 'kept existing source: $(SOURCE_PATH)'; else \
	 mkdir -p "$$(dirname "$(SOURCE_PATH)")"; tmp="$(SOURCE_PATH).download"; trap 'rm -f "$$tmp"' EXIT; \
	 curl -fL --retry 3 '$(SOURCE_URL)' -o "$$tmp"; \
	 ruby -e 's = File.binread(ARGV[0]); abort "empty or HTML response" if s.empty? || s.lstrip.match?(/\A(?:<!doctype|<html)/i)' "$$tmp"; \
	 mv "$$tmp" "$(SOURCE_PATH)"; fi

prepare-pop-reports:
	@work=$$(mktemp -d); trap 'rm -rf "$$work"' EXIT; books=("$(POP_REPORT_DIR)"/*.xlsx(N)); \
	 (( $$#books )) || { echo 'population report XLSX files required'; exit 1; }; \
	 $(SOFFICE_RUN) --headless --convert-to 'csv:Text - txt - csv (StarCalc):44,34,76,1,,0,false,true,true,false,false,-1' --outdir "$$work" "$${books[@]}"; \
	 for book in "$${books[@]}"; do src="$$work/$${book:t:r}-表.csv"; dst="$(POP_ARCHIVE_DIR)/$${book:t:r}.csv"; \
	 test -s "$$src" || { echo "converted report missing: $$src"; exit 1; }; \
	 test -e "$$dst" || cp "$$src" "$$dst"; done

prepare-pop-revisions:
	@work=$$(mktemp -d); trap 'rm -rf "$$work"' EXIT; \
	 $(SOFFICE_RUN) --headless --convert-to 'csv:Text - txt - csv (StarCalc):44,34,76,1,,0,false,true,true,false,false,-1' --outdir "$$work" "$(POP_REVISION_DIR)/revised.xlsx"; \
	 files=("$$work"/*.csv(N)); (( $$#files )) || { echo 'converted revision CSV required'; exit 1; }; \
	 for src in "$${files[@]}"; do dst="$(POP_REVISION_DIR)/$${src:t}"; test -e "$$dst" || cp "$$src" "$$dst"; done

# 新serverでは既存ESへhost networkで接続する一回実行用Logstashを使う。
# Use one-shot Logstash containers against the existing ES on the new server.
.PHONY: server-update-setup server-update-prepare server-update-upload server-update-import server-update-verify server-update-prune server-update-activate server-update-preserve server-update-verify-preserved server-update-preview
server-update-setup:
	ssh $(UPDATE_SERVER) 'mkdir -p $(UPDATE_DIR)/bin $(UPDATE_DIR)/config $(UPDATE_DIR)/data $(UPDATE_DIR)/logs'
	scp "$(ROOT)/bin/server-update.rb" $(UPDATE_SERVER):$(UPDATE_DIR)/bin/
	scp "$(ROOT)/config/logstash/mstats-import.conf" $(UPDATE_SERVER):$(UPDATE_DIR)/config/
	ssh $(UPDATE_SERVER) 'sudo -n docker pull docker.elastic.co/logstash/logstash:7.14.0'

server-update-prepare:
	ssh $(UPDATE_SERVER) 'ruby $(UPDATE_DIR)/bin/server-update.rb prepare $(UPDATE_INDEX)'

server-update-upload:
	@test -n "$(UPDATE_FILES)" || { echo 'UPDATE_FILES is required'; exit 1; }
	scp $(UPDATE_FILES) $(UPDATE_SERVER):$(UPDATE_DIR)/data/

server-update-import:
	@test -n "$(UPDATE_FILES)" || { echo 'UPDATE_FILES is required'; exit 1; }
	ssh $(UPDATE_SERVER) 'ruby $(UPDATE_DIR)/bin/server-update.rb import $(UPDATE_INDEX) $(addprefix $(UPDATE_DIR)/data/,$(notdir $(UPDATE_FILES)))'

server-update-prune:
	@test -n "$(REMOVED_IDS)" || { echo 'REMOVED_IDS is required'; exit 1; }
	scp "$(REMOVED_IDS)" $(UPDATE_SERVER):$(UPDATE_DIR)/data/
	ssh $(UPDATE_SERVER) 'ruby $(UPDATE_DIR)/bin/server-update.rb prune $(UPDATE_INDEX) $(UPDATE_DIR)/data/$(notdir $(REMOVED_IDS))'

server-update-verify:
	@test -n "$(UPDATE_FILES)" || { echo 'UPDATE_FILES is required'; exit 1; }
	ssh $(UPDATE_SERVER) 'ruby $(UPDATE_DIR)/bin/server-update.rb verify $(UPDATE_INDEX) $(addprefix $(UPDATE_DIR)/data/,$(notdir $(UPDATE_FILES))) $(if $(REMOVED_IDS),$(UPDATE_DIR)/data/$(notdir $(REMOVED_IDS)))'

server-update-activate:
	@test -n "$(EXPECTED_COUNT)" || { echo 'EXPECTED_COUNT is required'; exit 1; }
	ssh $(UPDATE_SERVER) 'ruby $(UPDATE_DIR)/bin/server-update.rb activate $(UPDATE_INDEX) $(EXPECTED_COUNT)'

server-update-preserve:
	@test -n "$(PRESERVE_INDEX)" || { echo 'PRESERVE_INDEX is required'; exit 1; }
	ssh $(UPDATE_SERVER) 'ruby $(UPDATE_DIR)/bin/server-update.rb preserve $(UPDATE_INDEX) $(PRESERVE_INDEX)'

server-update-verify-preserved:
	@test -n "$(PRESERVE_INDEX)" || { echo 'PRESERVE_INDEX is required'; exit 1; }
	ssh $(UPDATE_SERVER) 'ruby $(UPDATE_DIR)/bin/server-update.rb verify-preserved $(UPDATE_INDEX) $(PRESERVE_INDEX)'

server-update-preview:
	ssh $(UPDATE_SERVER) 'mkdir -p $(UPDATE_DIR)/check-cache'
	scp "$(CATALOG_DIR)/catalog-$(UPDATE_INDEX).json" $(UPDATE_SERVER):$(UPDATE_DIR)/check-cache/
	ssh $(UPDATE_SERVER) 'REQUEST_METHOD=GET SCRIPT_NAME=/morttr2.rb QUERY_STRING="$(UPDATE_QUERY)" ruby /home/magician/fujikawa/covid19/morttr2.rb --index $(UPDATE_INDEX) --cache-dir $(UPDATE_DIR)/check-cache > $(UPDATE_DIR)/logs/preview-$(UPDATE_INDEX).html'
	scp $(UPDATE_SERVER):$(UPDATE_DIR)/logs/preview-$(UPDATE_INDEX).html "$(STATE_DIR)/preview-$(UPDATE_INDEX).html"

.PHONY: server-update-public-check
server-update-public-check:
	@test -n "$(EXPECTED_COUNT)" || { echo 'EXPECTED_COUNT is required'; exit 1; }
	ruby "$(ROOT)/bin/check-update-public.rb" $(UPDATE_INDEX) $(EXPECTED_COUNT) "$(UPDATE_CONTROL_FILE)"

.PHONY: morttr-update-check
morttr-update-check:
	@ruby -e 'abort "select exactly one representative case" unless ARGV[0].match?(/\AMY\d\d\z/)' '$(UPDATE_CHECK_ID)'
	ruby "$(ROOT)/bin/test-web.rb" --ids $(UPDATE_CHECK_ID) --formal
	@mkdir -p "$(STATE_DIR)/review"; profile=$$(mktemp -d); \
	 '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome' --headless=new --disable-gpu --no-first-run \
	 --remote-debugging-address=127.0.0.1 --remote-debugging-port=$(UPDATE_CHECK_PORT) --user-data-dir="$$profile" about:blank > "$(STATE_DIR)/review/chrome.log" 2>&1 & browser_pid=$$!; \
	 trap 'kill $$browser_pid 2>/dev/null || true; wait $$browser_pid 2>/dev/null || true; rm -rf "$$profile"' EXIT; \
	 for i in {1..100}; do curl -fsS http://127.0.0.1:$(UPDATE_CHECK_PORT)/json/version >/dev/null 2>&1 && break; sleep 0.2; done; \
	 node "$(ROOT)/bin/test-web-dom.js" --ids $(UPDATE_CHECK_ID) --formal --port $(UPDATE_CHECK_PORT) --screenshots "$(STATE_DIR)/review"

.PHONY: help all location-config fetch fetch-pop fetch-death fetch-stmf fetch-exdeaths fetch-wpp fetch-un-monthly fetch-owid check csv rebuild-all-csv schema-csv mort-csv stmf-csv exdeaths-sample-csv exdeaths-csv covid-vaxx-weekly-csv confirmed-sample-csv confirmed-csv canonical-weekly-csv japan-mortality-csv \
  yearly-csv jp-yearly-csv jp-infant-yearly-csv us-yearly-csv oecd-infant-yearly-csv wpp-yearly-csv un-monthly-csv ncc-python ncc-cancer-sample-csv ncc-cancer-csv validate-csv upload-official \
  upload-hmd upload-wpp upload-oecd upload-un-monthly upload-confirmed upload-yearly logstash-official logstash-hmd logstash-wpp logstash-oecd logstash-un-monthly logstash-confirmed \
	upload-exdeaths-sample upload-exdeaths upload-ncc upload-covid-vaxx upload-japan-mortality upload-mstats-all check-latest-id-collisions morttr-catalog-csv mortyear-catalog-csv morttr-qr morttr-check morttr-calc-check reset-mstats-index clone-mstats-index check-mstats-index delete-ncc-index-records replace-ncc-index delete-japan-mortality-index-records replace-japan-mortality-index switch-mstats-alias upload logstash logstash-exdeaths-sample logstash-exdeaths logstash-ncc logstash-covid-vaxx logstash-japan-monthly logstash-japan-weekly logstash-japan-yearly logstash-japan-mortality logstash-all cod codtr

define VALIDATE_MONTHS
validate_months() { \
  local label=$$1; shift; local files=("$$@") names=(); \
  local first='' last='' previous=-1 count=0 name year month serial file; \
	  for file in "$${files[@]}"; do \
	    [[ -s $$file ]] || { echo "empty source file: $$file"; return 1; }; \
	    names+=("$${file:t:r}"); \
	  done; \
	  names=("$${(@on)names}"); \
	  for name in "$${names[@]}"; do \
	    [[ $$name == <->-<-> ]] || { echo "unexpected source name: $$name"; return 1; }; \
    year=$${name%-*}; month=$${name#*-}; serial=$$(( year * 12 + month )); \
    (( previous < 0 || serial == previous + 1 )) || { echo "missing or duplicate $$label month before $$name"; return 1; }; \
    [[ -n $$first ]] || first=$$name; last=$$name; previous=$$serial; (( count += 1 )); \
  done; \
  echo "$$label source months: $$count ($$first..$$last)"; \
}
endef

define VALIDATE_CSV
validate_csv() { \
  local category=$$1 file=$$2 header duplicates rows periods first last; \
  header=$$(head -1 "$$file"); \
  [[ $$header == id,loc,area,areaj,yearmonth,category,*age_junior ]] || { echo "wrong mstats2026 header: $$file"; return 1; }; \
  rows=$$(( $$(wc -l < "$$file") - 1 )); (( rows > 0 )) || { echo "no data rows: $$file"; return 1; }; \
  duplicates=$$(tail -n +2 "$$file" | cut -d, -f1 | LC_ALL=C sort | uniq -d); \
  [[ -z $$duplicates ]] || { echo "duplicate ids: $$file"; return 1; }; \
  awk -F, -v category="$$category" 'NR > 1 && $$6 != category { exit 1 }' "$$file" || { echo "wrong category: $$file"; return 1; }; \
  ruby "$(ROOT)/bin/validate-mstats-csv.rb" --require-src-url "$$file" || return 1; \
  periods=$$(tail -n +2 "$$file" | cut -d, -f5 | LC_ALL=C sort -u); \
  first=$$(print -r -- "$$periods" | head -1); last=$$(print -r -- "$$periods" | tail -1); \
  echo "$$category: rows=$$rows periods=$$(print -r -- "$$periods" | wc -l | tr -d ' ') ($$first..$$last)"; \
}
endef

define VALIDATE_WEEKLY_CSV
validate_weekly_csv() { \
  local file=$$1 header summary; \
  header=$$(head -1 "$$file"); \
  [[ $$header == id,loc,area,areaj,yearweek,category,*age_50_64 ]] || { echo "wrong weekly mstats2026 header: $$file"; return 1; }; \
  summary=$$(awk -F, 'NR == 1 { next } \
    seen[$$1]++ { duplicate = $$1; exit } \
    $$6 != "death" { wrong_category = $$6; exit } \
    { rows += 1; if (!period[$$5]++) { periods += 1; if (first == "" || $$5 < first) first = $$5; if ($$5 > last) last = $$5 } } \
    END { \
      if (duplicate != "") { print "duplicate weekly id: " duplicate > "/dev/stderr"; exit 1 } \
      if (wrong_category != "") { print "wrong weekly category: " wrong_category > "/dev/stderr"; exit 1 } \
      if (rows == 0) { print "no weekly data rows" > "/dev/stderr"; exit 1 } \
      printf "weekly death: rows=%d periods=%d (%s..%s)", rows, periods, first, last \
    }' "$$file") || return 1; \
  echo "$$summary"; \
}
endef

help:
	@echo 'server自動取得: server-fetch-deploy → server-fetch-seed → server-fetch-credentials → server-fetch-enable → server-fetch-run'
	@echo '  server-fetch-statusで次回実行と取得・変換の結果を確認（公開index切替はserver-update-*）'
	@echo '新server更新: server-update-setup → server-update-prepare → server-update-upload → server-update-import → server-update-verify → server-update-activate'
	@echo '  UPDATE_INDEX=mstatsYYYYMMDD UPDATE_FILES="/absolute/path/file.csv ..." EXPECTED_COUNT=N (activate時)'
	@echo 'make fetch-source SOURCE_URL=... SOURCE_PATH=... 原資料を保存（既存fileを上書きしない）'
	@echo 'make prepare-pop-reports / prepare-pop-revisions 保存済み人口Excelを既存変換用CSVへ変換'
	@echo 'make location-config locに対応する日英地域名とmortyear用地域分類を再生成'
	@echo 'make check    原CSVの月抜けと変換結果を検証'
	@echo 'make fetch    Codexで人口・死因の次月公開確認と取得（既存CSVは検証しない）'
	@echo 'make fetch-pop   Codexで人口の新規原CSVを取得'
	@echo 'make fetch-death Codexで死因の新規原CSVを取得'
	@echo 'make fetch-stmf HMD認証情報を環境変数から読みSTMF pooled CSVを取得'
	@echo 'make fetch-wpp UN WPP 2024の人口・単年齢死亡・population exposureを取得'
	@echo 'make fetch-un-monthly UNdataの月別死亡数を取得'
	@echo 'make fetch-owid OWIDの現行COVID症例・死亡・接種CSVを取得'
	@echo 'make un-monthly-csv UN月別死亡数と年率換算死亡率の投入前CSVを作成'
	@echo 'make all      Codexで取得後、CSV生成・必要時のみ投入'
	@echo 'make csv      原CSV更新時に月次・週次の日時付き累積CSVを同時生成'
	@echo 'make schema-csv data形式変更時に人口・月次死亡・週次死亡CSVを無条件で再生成'
	@echo 'make confirmed-csv 1999年以降の日本確定数から月次・週次・年次CSVを生成（投入しない）'
	@echo 'make canonical-weekly-csv 確定月次を優先し、その後を概数・速報で補う週次CSVを生成'
	@echo 'make confirmed-sample-csv 1999年だけで確定人口・年次死亡のfieldとIDを短縮検査'
	@echo 'make mort-csv 最新の月次CSVからmort.rb用週次CSVを生成（投入しない）'
	@echo 'make stmf-csv STMF pooled CSVをmstats2026週次CSVへ変換（投入しない）'
	@echo 'make ncc-cancer-sample-csv NCC/MCIJ/NCRのC53短縮CSVを生成・検査（投入しない）'
	@echo 'make ncc-cancer-csv NCC/MCIJ/NCRの全癌年次CSVを生成・検査（投入しない）'
	@echo 'make covid-vaxx-weekly-csv OWIDと日本VRSから固定ISO週CSVを生成・検査（投入しない）'
	@echo 'make rebuild-all-csv 全系列CSVを新しい名前とschemaで再生成し時間を計測'
	@echo 'make fetch-exdeaths 超過死亡dashboardの全死因・死因別CSVを取得'
	@echo 'make exdeaths-sample-csv 全国7系列の短縮検査CSVを生成（投入しない）'
	@echo 'make exdeaths-csv 全国・47都道府県の7系列CSVを生成（投入しない）'
	@echo 'make yearly-csv 最新の日本月次CSVから年次CSVを生成（投入しない）'
	@echo 'make jp-yearly-csv 最新の日本月次CSVから年次CSVを生成（投入しない）'
	@echo 'make jp-infant-yearly-csv 日本の乳児・周産期死亡の年次CSVを生成（投入しない）'
	@echo 'make us-yearly-csv 米国の出生・乳児死亡・周産期死亡年次CSVを生成（投入しない）'
	@echo 'make oecd-infant-yearly-csv OECD率とWPP出生数から各国の近似年次CSVを生成（投入しない）'
	@echo 'make wpp-yearly-csv UN WPPの人口・死亡・粗死亡率・WHO標準ASRを生成（投入しない）'
	@echo 'make upload-official 各国公式CSVをserverへ送る（投入しない）'
	@echo 'make upload-hmd 最新のHMD週次CSVをserverへ送る（投入しない）'
	@echo 'make upload-wpp 最新のWPP年次CSVをserverへ送る（投入しない）'
	@echo 'make upload-oecd 最新のOECD乳児・周産期年次CSVをserverへ送る（投入しない）'
	@echo 'make upload-un-monthly 最新のUN月次死亡CSVをserverへ送る（投入しない）'
	@echo 'make upload-confirmed 日本確定数の人口・月次・週次・年次CSVをserverへ送る（投入しない）'
	@echo 'make logstash-official YEARLY_INDEX=mstats20260816 各国公式dataを指定indexへ投入'
	@echo 'make logstash-hmd YEARLY_INDEX=mstats20260816 HMDを指定indexへ投入'
	@echo 'make logstash-wpp YEARLY_INDEX=mstats20260816 WPPを指定indexへ投入'
	@echo 'make logstash-oecd YEARLY_INDEX=mstats20260816 OECD乳児・周産期dataを指定indexへ投入'
	@echo 'make logstash-un-monthly YEARLY_INDEX=mstats20260816 UN月次死亡dataを指定indexへ投入'
	@echo 'make logstash-confirmed YEARLY_INDEX=mstats20260816 日本確定数dataを指定indexへ投入'
	@echo 'make upload-exdeaths-sample 全国7系列の短縮CSVをserverへ送る（投入しない）'
	@echo 'make logstash-exdeaths-sample YEARLY_INDEX=mstats20260816 全国7系列を指定indexへ投入'
	@echo 'make upload-exdeaths 全国・47都道府県の7系列CSVをserverへ送る（投入しない）'
	@echo 'make logstash-exdeaths YEARLY_INDEX=mstats20260816 全国・47都道府県の7系列を指定indexへ投入'
	@echo 'make upload-mstats-all 全系列の最新CSVをserverへ送りsymlinkを更新'
	@echo 'make check-latest-id-collisions 各系列の最新版1本ずつについて横断ID重複を検査'
	@echo 'make morttr-catalog-csv YEARLY_INDEX=mstats20260819 最新CSVからmorttr catalogを生成'
	@echo 'make morttr-qr morttr.rbの正式URLを指すQR SVGを再生成'
	@echo 'make morttr-check morttr.rbの構文と代表Web検査MY01・MY31〜MY33を実行'
	@echo 'make morttr-calc-check Rubyと同じschemaを作るbrowser計算の構文・固定data検査を実行'
	@echo 'make reset-mstats-index YEARLY_INDEX=mstats20260816 指定物理indexだけを削除・新規作成'
	@echo 'make clone-mstats-index SOURCE_INDEX=mstats20260818 YEARLY_INDEX=mstats20260819 mapping作成後に全recordを複製'
	@echo 'make replace-ncc-index YEARLY_INDEX=mstats20260819 NCC CSVを生成・検査・転送後、指定物理indexの旧NCC系列を削除して再投入'
	@echo 'make replace-japan-mortality-index YEARLY_INDEX=mstats20260819 日本の人口・死亡CSVを生成・検査・転送後、CSV記載IDを削除して再投入'
	@echo 'make check-mstats-index YEARLY_INDEX=mstats20260816 mappingと件数を表示'
	@echo 'make switch-mstats-alias YEARLY_INDEX=mstats20260816 mstats aliasをatomicに切替え'
	@echo 'make validate-csv FILES="..." 投入前に期間・ID・値・出典を検査'
	@echo 'make cod      CSV更新があればサーバへ送りLogstashで投入'
	@echo 'make codtr    make codと同じデータ更新（codtr.rbは年未完の月も表示）'
	@echo 'make upload   最新の人口・月次死因・週次死因CSVをサーバへ送る'
	@echo 'make logstash サーバ上でmstats2026.confを一回実行'

fetch: fetch-pop fetch-death

location-config:
	@ruby "$(ROOT)/bin/export-areas.rb" "$(ROOT)/config/areas.json"
	@python3 "$(ROOT)/bin/export-regions.py" "$(WPP_DEMOGRAPHIC)" "$(ROOT)/config/regions.json"
	@cp "$(ROOT)/config/regions.json" "$(ROOT)/../web/mort-regions.json"
	@echo 'updated config/areas.json, config/regions.json, and web/mort-regions.json'

all: fetch cod

fetch-pop:
	@mkdir -p "$(STATE_DIR)"; \
	 result="$(STATE_DIR)/codex-pop-result.txt"; log="$(STATE_DIR)/codex-pop.log"; rm -f "$$result" "$$log"; \
	 files=("$(POP_ARCHIVE_DIR)"/*.csv(N)); names=(); for file in "$${files[@]}"; do names+=("$${file:t:r}"); done; names=("$${(@on)names}"); \
	 latest=$${names[-1]}; next=$$(ruby -rdate -e 'puts((Date.strptime(ARGV[0], "%Y-%m") >> 1).strftime("%Y-%m"))' "$$latest"); SECONDS=0; \
	 prompt="$(POP_URL)を起点に、人口推計月次の$${next}以降が新しく公開されているかだけを確認してください。$(POP_ARCHIVE_DIR)にある既存CSVの内容は読まず、検証もしないでください。公開済みならe-Statが提供するCSVを$(POP_ARCHIVE_DIR)/YYYY-MM.csvとして保存し、既存ファイルは変更・上書きしないでください。XLSXの解析やCSVへの変換は不要です。連続して複数月が公開済みなら取得し、最初の未公開月で止めてください。リポジトリ内のコードは変更しないでください。最後に取得した月、または$${next}が未公開だったことだけを日本語で簡潔に報告してください。"; \
	 echo; \
	 echo "[Codex] 人口推計月次の$${next}以降が公開済みか確認します。"; \
	 echo '[Codex] 起点URL: $(POP_URL)'; \
	 echo '[Codex] 既存原CSVの内容確認・変換・検証は行いません。'; \
	 unsetopt BG_NICE; \
	 { print -r -- "$$prompt" | $(CODEX) --search exec -c approval_policy=\"never\" --ephemeral --sandbox workspace-write -c sandbox_workspace_write.network_access=true --add-dir "$$(ruby -e 'puts File.realpath(ARGV[0])' "$(POP_ARCHIVE_DIR)")" -C "$(ROOT)" -o "$$result" -; } > "$$log" 2>&1 & pid=$$!; \
	 trap 'kill $$pid 2>/dev/null || true; wait $$pid 2>/dev/null || true; exit 130' INT TERM; \
	 while kill -0 $$pid 2>/dev/null; do sleep 10; kill -0 $$pid 2>/dev/null || break; echo "[Codex] 人口$${next}以降の公開有無を確認中... $${SECONDS}秒"; done; \
	 if wait $$pid; then \
	   if [[ -f $$result ]]; then cat "$$result"; echo; fi; echo; \
	 else \
	   echo '[error] Codexによる人口CSV取得に失敗しました。'; cat "$$log"; exit 1; \
	 fi

fetch-death:
	@mkdir -p "$(STATE_DIR)"; \
	 result="$(STATE_DIR)/codex-death-result.txt"; log="$(STATE_DIR)/codex-death.log"; rm -f "$$result" "$$log"; \
	 files=("$(DCAUSE_SOURCE_DIR)"/*.csv(N)); names=(); for file in "$${files[@]}"; do names+=("$${file:t:r}"); done; names=("$${(@on)names}"); \
	 latest=$${names[-1]}; next=$$(ruby -rdate -e 'puts((Date.strptime(ARGV[0], "%Y-%m") >> 1).strftime("%Y-%m"))' "$$latest"); SECONDS=0; \
	 prompt="$(DCAUSE_URL)を起点に、人口動態統計月報概数の$${next}以降に対応する保管第6表・死因簡単分類CSVが新しく公開されているかだけを確認してください。$(DCAUSE_SOURCE_DIR)にある既存CSVの内容は読まず、検証もしないでください。公開済みならe-Statが提供するCSVを$(DCAUSE_SOURCE_DIR)/YYYY-MM.csvとして保存し、既存ファイルは変更・上書きしないでください。XLSXの解析やCSVへの変換は不要です。連続して複数月が公開済みなら取得し、最初の未公開月で止めてください。リポジトリ内のコードは変更しないでください。最後に取得した月、または$${next}が未公開だったことだけを日本語で簡潔に報告してください。"; \
	 echo; \
	 echo "[Codex] 月次死因CSVの$${next}以降が公開済みか確認します。"; \
	 echo '[Codex] 起点URL: $(DCAUSE_URL)'; \
	 echo '[Codex] 既存原CSVの内容確認・変換・検証は行いません。'; \
	 unsetopt BG_NICE; \
	 { print -r -- "$$prompt" | $(CODEX) --search exec -c approval_policy=\"never\" --ephemeral --sandbox workspace-write -c sandbox_workspace_write.network_access=true --add-dir "$$(ruby -e 'puts File.realpath(ARGV[0])' "$(DCAUSE_SOURCE_DIR)")" -C "$(ROOT)" -o "$$result" -; } > "$$log" 2>&1 & pid=$$!; \
	 trap 'kill $$pid 2>/dev/null || true; wait $$pid 2>/dev/null || true; exit 130' INT TERM; \
	 while kill -0 $$pid 2>/dev/null; do sleep 10; kill -0 $$pid 2>/dev/null || break; echo "[Codex] 死因$${next}以降の公開有無を確認中... $${SECONDS}秒"; done; \
	 if wait $$pid; then \
	   if [[ -f $$result ]]; then cat "$$result"; echo; fi; echo; \
	 else \
	   echo '[error] Codexによる死因CSV取得に失敗しました。'; cat "$$log"; exit 1; \
	 fi

fetch-stmf:
	@mkdir -p "$(STMF_DIR)"; stamp=$$(date +%Y%m%d-%H%M%S); \
	 out="$(STMF_DIR)/stmf-$$stamp.csv"; \
	 echo '[fetch-stmf] HMDからSTMF pooled CSVを取得します。'; \
	 if ! ruby "$(ROOT)/import/fetch-stmf.rb" "$$out"; then rm -f "$$out"; exit 1; fi; \
	 ln -sfn "$${out:t}" "$(STMF_SOURCE)"; \
	echo "updated $(STMF_SOURCE) -> $${out:t}"

fetch-exdeaths:
	@mkdir -p "$(EXDEATHS_DIR)" "$(EXDEATHS_CAUSE_DIR)"; \
	 all_tmp="$(EXDEATHS_ALL).tmp"; cause_tmp="$(EXDEATHS_CAUSE_ARCHIVE).tmp"; \
	 curl -fL --retry 3 '$(EXDEATHS_URL)' -o "$$all_tmp"; \
	 curl -fL --retry 3 '$(EXDEATHS_CAUSE_URL)' -o "$$cause_tmp"; \
	 [[ $$(head -1 "$$all_tmp" | tr -d '\r') == 'prefecture_id,prefectureJP,prefecture_EN,week_ending_date,Observed_weighted,Observed' ]] || { rm -f "$$all_tmp" "$$cause_tmp"; echo 'unexpected Observed.csv header'; exit 1; }; \
	 unzip -t "$$cause_tmp" >/dev/null; old_causes=("$(EXDEATHS_CAUSE_DIR)"/*.csv(N)); (( $$#old_causes == 0 )) || rm -f $$old_causes; \
	 unzip -q "$$cause_tmp" -d "$(EXDEATHS_CAUSE_DIR)"; \
	 mv "$$all_tmp" "$(EXDEATHS_ALL)"; mv "$$cause_tmp" "$(EXDEATHS_CAUSE_ARCHIVE)"; \
	 echo 'updated exdeaths-japan.org source CSVs'

fetch-owid:
	@mkdir -p "$(OWID_DIR)"; \
	 for item in '$(OWID_CASES_DEATHS_URL)|$(OWID_CASES_DEATHS)' '$(OWID_VACCINATIONS_URL)|$(OWID_VACCINATIONS)'; do \
	   url=$${item%%|*}; dst=$${item#*|}; tmp="$$dst.tmp"; \
	   echo "[fetch-owid] $${dst:t}"; \
	   curl -L --fail --retry 8 --retry-all-errors --silent --show-error "$$url" -o "$$tmp"; \
	   [[ $$(head -1 "$$tmp") == country,date,* ]] || { rm -f "$$tmp"; echo "unexpected OWID header: $$dst"; exit 1; }; \
	   mv "$$tmp" "$$dst"; \
	 done

covid-vaxx-weekly-csv:
	@for file in "$(OWID_CASES_DEATHS)" "$(OWID_VACCINATIONS)" "$(OWID_PREFECTURE)"; do \
	   test -s "$$file" || { echo "COVID/vaccine source is missing: $$file"; exit 1; }; \
	 done; \
	 mkdir -p "$(DATA_DIR)"; stamp=$$(date +%Y%m%d-%H%M%S); \
	 out="$(DATA_DIR)/covid-vaxx-weekly-$$stamp.csv"; tmp="$$out.tmp"; started=$$SECONDS; \
	 ruby "$(ROOT)/import/owid-weekly.rb" "$(OWID_CASES_DEATHS)" "$(OWID_VACCINATIONS)" "$(OWID_PREFECTURE)" > "$$tmp" || { rm -f "$$tmp"; exit 1; }; \
	 ruby "$(ROOT)/bin/validate-mstats-csv.rb" --require-src-url "$$tmp" || { rm -f "$$tmp"; exit 1; }; \
	 mv "$$tmp" "$$out" || exit 1; echo "created $$out ($$(($$(wc -l < "$$out") - 1)) records)"; \
	 echo "[timing] COVID/vaccine weekly CSV: $$((SECONDS - started))s"

exdeaths-sample-csv:
	@test -s "$(EXDEATHS_ALL)" || { echo '先に make fetch-exdeaths を実行してください。'; exit 1; }
	@mkdir -p "$(DATA_DIR)" "$(STATE_DIR)"; stamp=$$(date +%Y%m%d-%H%M%S); \
	 out="$(DATA_DIR)/exdeaths-weekly-national-$$stamp.csv"; tmp="$$out.tmp"; log="$(STATE_DIR)/exdeaths-sample.log"; \
	 started=$$SECONDS; \
	 if ! ruby "$(ROOT)/import/exdeaths-weekly.rb" --prefecture-ids 48 --through 2024-12-29 \
	   "$(EXDEATHS_ALL)" "$(EXDEATHS_CAUSE_DIR)" > "$$tmp" 2> "$$log"; then cat "$$log"; rm -f "$$tmp"; exit 1; fi; \
	 ruby "$(ROOT)/bin/validate-mstats-csv.rb" --require-src-url "$$tmp"; \
	 mv "$$tmp" "$$out"; echo "created $$out"; echo "[timing] national conversion/validation: $$((SECONDS - started))s"

exdeaths-csv:
	@test -s "$(EXDEATHS_ALL)" || { echo '先に make fetch-exdeaths を実行してください。'; exit 1; }
	@mkdir -p "$(DATA_DIR)" "$(STATE_DIR)"; stamp=$$(date +%Y%m%d-%H%M%S); \
	 out="$(DATA_DIR)/exdeaths-weekly-$$stamp.csv"; tmp="$$out.tmp"; log="$(STATE_DIR)/exdeaths.log"; \
	 started=$$SECONDS; \
	 if ! ruby "$(ROOT)/import/exdeaths-weekly.rb" "$(EXDEATHS_ALL)" "$(EXDEATHS_CAUSE_DIR)" > "$$tmp" 2> "$$log"; then cat "$$log"; rm -f "$$tmp"; exit 1; fi; \
	 ruby "$(ROOT)/bin/validate-mstats-csv.rb" --require-src-url "$$tmp"; \
	 mv "$$tmp" "$$out"; cat "$$log"; echo "created $$out"; echo "[timing] all-area conversion/validation: $$((SECONDS - started))s"

fetch-wpp:
	@mkdir -p "$(WPP_DIR)"; \
	 for name in \
	   WPP2024_Demographic_Indicators_Medium.csv.gz \
	   WPP2024_DeathsBySingleAgeSex_Medium_1950-2023.csv.gz \
	   WPP2024_DeathsBySingleAgeSex_Medium_2024-2100.csv.gz \
	   WPP2024_PopulationExposureBySingleAgeSex_Medium_1950-2023.csv.gz \
	   WPP2024_PopulationExposureBySingleAgeSex_Medium_2024-2100.csv.gz; do \
	   dst="$(WPP_DIR)/$$name"; tmp="$$dst.tmp"; \
	   echo "[fetch-wpp] $$name"; \
	   curl -L --fail --retry 8 --retry-all-errors --silent --show-error \
	     "$(WPP_BASE_URL)/$$name" -o "$$tmp"; \
	   gzip -t "$$tmp"; mv "$$tmp" "$$dst"; \
	 done

check:
	@pop_sources=("$(POP_ARCHIVE_DIR)"/*.csv(N)); \
	 death_sources=("$(DCAUSE_SOURCE_DIR)"/*.csv(N)); \
	 (( $$#pop_sources )) || { echo '人口原CSVがありません: $(POP_ARCHIVE_DIR)'; exit 1; }; \
	 (( $$#death_sources )) || { echo '死因原CSVがありません: $(DCAUSE_SOURCE_DIR)'; exit 1; }; \
	 echo '[check] 原CSVの月抜け・重複・空ファイルを確認します。'; \
	 $(VALIDATE_MONTHS); $(VALIDATE_CSV); \
	 validate_months pop "$${pop_sources[@]}" || exit 1; validate_months death "$${death_sources[@]}" || exit 1; revisions=("$(POP_REVISION_DIR)"/*.csv(N)); \
	 tmp=$$(mktemp -d); trap 'rm -rf "$$tmp"' EXIT; \
	 echo '[check] 人口原CSVを一時変換し、mstats2026形式を確認します。'; \
	 if ! ruby "$(ROOT)/import/jp-pop.rb" "$${pop_sources[@]}" "$${revisions[@]}" > "$$tmp/pop.csv" 2> "$$tmp/pop.log"; then cat "$$tmp/pop.log"; exit 1; fi; \
	 validate_csv pop "$$tmp/pop.csv"; \
	 echo '[check] 死因原CSVを一時変換し、mstats2026形式を確認します。'; \
	 if ! ruby "$(ROOT)/import/jp-dcause.rb" "$${death_sources[@]}" > "$$tmp/death.csv" 2> "$$tmp/death.log"; then cat "$$tmp/death.log"; exit 1; fi; \
	 validate_csv death "$$tmp/death.csv"; \
	 echo '[check] OK: 月抜け・重複・空ファイル・CSV形式・ID重複・必須人口値に問題はありません。'

csv:
	@pop_sources=("$(POP_ARCHIVE_DIR)"/*.csv(N)); \
	 death_sources=("$(DCAUSE_SOURCE_DIR)"/*.csv(N)); \
	 (( $$#pop_sources && $$#death_sources )) || { echo '原CSVが不足しています。先に make check を実行してください。'; exit 1; }; \
	 mkdir -p "$(DATA_DIR)" "$(STATE_DIR)"; rm -f "$(STATE_DIR)/csv-updated"; \
	 echo '[csv] 原CSVの変更を確認します。'; \
	 $(VALIDATE_MONTHS); $(VALIDATE_CSV); $(VALIDATE_WEEKLY_CSV); \
	 validate_months pop "$${pop_sources[@]}" || exit 1; validate_months death "$${death_sources[@]}" || exit 1; revisions=("$(POP_REVISION_DIR)"/*.csv(N)); \
	 for file in "$${pop_sources[@]}" "$${revisions[@]}"; do shasum -a 256 "$$file"; done | LC_ALL=C sort > "$(STATE_DIR)/pop.current"; \
	 for file in "$${death_sources[@]}"; do shasum -a 256 "$$file"; done | LC_ALL=C sort > "$(STATE_DIR)/death.current"; \
	 changed=0; pop_changed=0; death_changed=0; stamp=$$(date +%Y%m%d-%H%M%S); \
	 cmp -s "$(STATE_DIR)/pop.current" "$(STATE_DIR)/pop.sources" || pop_changed=1; \
	 cmp -s "$(STATE_DIR)/death.current" "$(STATE_DIR)/death.sources" || death_changed=1; \
	 if (( pop_changed )); then \
	    echo '[csv] 人口の日時付き累積CSVを生成します。'; \
	    tmp="$(DATA_DIR)/.jp-pop-$$stamp.csv.tmp"; out="$(DATA_DIR)/jp-pop-$$stamp.csv"; \
	    if ! ruby "$(ROOT)/import/jp-pop.rb" "$${pop_sources[@]}" "$${revisions[@]}" > "$$tmp" 2> "$(STATE_DIR)/jp-pop.log"; then cat "$(STATE_DIR)/jp-pop.log"; exit 1; fi; \
	    validate_csv pop "$$tmp"; mv "$$tmp" "$$out"; \
	    echo "created $$out"; \
	  fi; \
	 if (( pop_changed || death_changed )); then \
	    pop_files=("$(DATA_DIR)"/jp-pop-<->-<->.csv(Nom)); pop=$$pop_files[1]; \
	    test -n "$$pop" || { echo '人口CSVを生成できませんでした。'; exit 1; }; \
	    old_pop_files=("$(DATA_DIR)"/jp-pop-cfm-legacy-<->-<->.csv(Nom)); old_pop=$$old_pop_files[1]; weekly_pop="$$pop"; \
	    if [[ -n $$old_pop ]]; then weekly_pop="$(STATE_DIR)/jp-pop-history.csv"; \
	      { head -1 "$$old_pop"; tail -n +2 "$$old_pop"; tail -n +2 "$$pop"; } > "$$weekly_pop"; fi; \
	    cfm_monthly_files=("$(DATA_DIR)"/jp-dcause-cfm-<->-<->.csv(Nom)); cfm_monthly=$$cfm_monthly_files[1]; \
	    weekly_priority=(); [[ -z $$cfm_monthly ]] || weekly_priority=(--preferred-monthly "$$cfm_monthly"); \
	    monthly="$(DATA_DIR)/jp-dcause-$$stamp.csv"; \
	    weekly="$(DATA_DIR)/jp-dcause-weekly-$$stamp.csv"; \
	    echo '[csv] 原死因CSVを一度読み、月次・週次CSVを同時生成します。'; \
	    if ! ruby "$(ROOT)/import/causejp.rb" --population "$$weekly_pop" --monthly-out "$$monthly" --weekly-out "$$weekly" \
	      "$${weekly_priority[@]}" "$${death_sources[@]}" 2> "$(STATE_DIR)/causejp.log"; then cat "$(STATE_DIR)/causejp.log"; rm -f "$$monthly" "$$weekly"; exit 1; fi; \
	    validate_csv death "$$monthly" || { rm -f "$$monthly" "$$weekly"; exit 1; }; \
	    validate_weekly_csv "$$weekly" || { rm -f "$$monthly" "$$weekly"; exit 1; }; \
	    cat "$(STATE_DIR)/causejp.log"; echo "created $$monthly"; echo "created $$weekly"; \
	    (( pop_changed )) && cp "$(STATE_DIR)/pop.current" "$(STATE_DIR)/pop.sources"; \
	    (( death_changed )) && cp "$(STATE_DIR)/death.current" "$(STATE_DIR)/death.sources"; \
	    changed=1; \
	  fi; \
	 if (( changed )); then touch "$(STATE_DIR)/csv-updated"; else \
	    pop_names=(); for file in "$${pop_sources[@]}"; do pop_names+=("$${file:t:r}"); done; pop_names=("$${(@on)pop_names}"); \
	    death_names=(); for file in "$${death_sources[@]}"; do death_names+=("$${file:t:r}"); done; death_names=("$${(@on)death_names}"); \
	    pop_latest=$${pop_names[-1]}; death_latest=$${death_names[-1]}; \
	    pop_next=$$(ruby -rdate -e 'puts((Date.strptime(ARGV[0], "%Y-%m") >> 1).strftime("%Y-%m"))' "$$pop_latest"); \
	    death_next=$$(ruby -rdate -e 'puts((Date.strptime(ARGV[0], "%Y-%m") >> 1).strftime("%Y-%m"))' "$$death_latest"); \
	    echo "新しい人口推計月次（$${pop_next}以降）を取ってきて、とAIに頼んでください。場所は" '$(POP_URL)'; \
	    echo "新しい月次死因CSV（$${death_next}以降）を取ってきて、とAIに頼んでください。場所は" '$(DCAUSE_URL)'; \
	  fi

schema-csv:
	@pop_sources=("$(POP_ARCHIVE_DIR)"/*.csv(N)); death_sources=("$(DCAUSE_SOURCE_DIR)"/*.csv(N)); \
	 (( $$#pop_sources && $$#death_sources )) || { echo '原CSVが不足しています。'; exit 1; }; \
	 mkdir -p "$(DATA_DIR)" "$(STATE_DIR)"; stamp=$$(date +%Y%m%d-%H%M%S); \
	 pop="$(DATA_DIR)/jp-pop-$$stamp.csv"; \
	 monthly="$(DATA_DIR)/jp-dcause-$$stamp.csv"; \
	 weekly="$(DATA_DIR)/jp-dcause-weekly-$$stamp.csv"; \
	 cfm_monthly_files=("$(DATA_DIR)"/jp-dcause-cfm-<->-<->.csv(Nom)); cfm_monthly=$$cfm_monthly_files[1]; \
	 weekly_priority=(); [[ -z $$cfm_monthly ]] || weekly_priority=(--preferred-monthly "$$cfm_monthly"); \
	 revisions=("$(POP_REVISION_DIR)"/*.csv(N)); echo '[schema-csv] 人口CSVを新しいdata形式で再生成します。'; \
	 ruby "$(ROOT)/import/jp-pop.rb" "$${pop_sources[@]}" "$${revisions[@]}" > "$$pop"; \
	 ruby "$(ROOT)/bin/validate-mstats-csv.rb" --require-src-url "$$pop"; \
	 old_pop_files=("$(DATA_DIR)"/jp-pop-cfm-legacy-<->-<->.csv(Nom)); old_pop=$$old_pop_files[1]; weekly_pop="$$pop"; \
	 if [[ -n $$old_pop ]]; then weekly_pop="$(STATE_DIR)/jp-pop-history.csv"; \
	   ruby "$(ROOT)/bin/merge-mstats-csv.rb" "$$pop" "$$old_pop" "$$pop" > "$$weekly_pop" || exit 1; fi; \
	 echo '[schema-csv] 月次死亡・週次派生CSVを新しいdata形式で再生成します。'; \
	 ruby "$(ROOT)/import/causejp.rb" --population "$$weekly_pop" --monthly-out "$$monthly" \
	   --weekly-out "$$weekly" "$${weekly_priority[@]}" "$${death_sources[@]}" || { rm -f "$$monthly" "$$weekly"; exit 1; }; \
	 ruby "$(ROOT)/bin/validate-mstats-csv.rb" --require-src-url "$$monthly" "$$weekly" || { rm -f "$$monthly" "$$weekly"; exit 1; }; \
	echo "created $$pop"; echo "created $$monthly"; echo "created $$weekly"

japan-mortality-csv: schema-csv confirmed-csv jp-yearly-csv

confirmed-sample-csv:
	@annual="$(DCAUSE_CFM_YEARLY_DIR)/1999.csv"; book="$(POP_CFM_LEGACY_DIR)/1999.xls"; \
	 test -s "$$annual" -a -s "$$book" || { echo '1999年の短縮検査sourceが不足しています。'; exit 1; }; \
	 command -v soffice >/dev/null || { echo 'LibreOfficeのsofficeが必要です。'; exit 1; }; \
	 mkdir -p "$(STATE_DIR)"; tmp=$$(mktemp -d); trap 'rm -rf "$$tmp"' EXIT; \
	 cp "$$book" "$$tmp/1999.xls"; mkdir "$$tmp/csv"; \
	 echo '[confirmed-sample-csv] 1999年人口bookを変換します。'; \
	 $(SOFFICE_RUN) --headless \
	   --convert-to 'csv:Text - txt - csv (StarCalc):44,34,76,1,,0,false,true,true,false,false,-1' \
	   --outdir "$$tmp/csv" "$$tmp/1999.xls" >/dev/null; \
	 csv_files=("$$tmp/csv/"*.csv(N)); (( $$#csv_files == 3 )) || { echo "soffice created $$#csv_files of 3 expected population CSVs"; exit 1; }; \
	 ruby "$(ROOT)/import/jp-pop-confirmed-legacy.rb" --sample --oldest-output "$$tmp/oldest.csv" "$${csv_files[@]}" > "$$tmp/pop.csv"; \
	 ruby "$(ROOT)/import/jp-dcause-confirmed-yearly.rb" "$$annual" > "$$tmp/death.csv"; \
	 ruby "$(ROOT)/bin/validate-mstats-csv.rb" --require-src-url "$$tmp/pop.csv" "$$tmp/death.csv"; \
	 ruby -rcsv -e 'ARGV.first(2).each { |path| rows = CSV.read(path, headers: true); abort "old over field: #$${path}" if rows.headers.any? { |h| h&.end_with?("over") }; abort "age_75plus missing from shared schema" unless rows.headers.include?("age_75plus"); abort "age_75plus has no values: #$${path}" unless rows.any? { |r| !r["age_75plus"].to_s.empty? }; abort "age_100plus missing: #$${path}" if File.basename(path) == "death.csv" && rows.none? { |r| !r["age_100plus"].to_s.empty? } }; oldest = CSV.read(ARGV[2], headers: true); abort "ASR sidecar missing age_75plus" unless oldest.headers == %w[yearmonth sex age_75plus] && oldest.any?; puts "confirmed sample validation=ok"' "$$tmp/pop.csv" "$$tmp/death.csv" "$$tmp/oldest.csv"

confirmed-csv:
	@cause_sources=("$(DCAUSE_CFM_DIR)"/<->.csv(N)); annual_sources=("$(DCAUSE_CFM_YEARLY_DIR)"/<->.csv(N)); pop_books=("$(POP_CFM_LEGACY_DIR)"/<->.xls(N)); \
	 overall=$$SECONDS; \
	 (( $$#cause_sources >= 26 )) || { echo '確定死亡原CSVは1999年以降の連続した年次fileが必要です。'; exit 1; }; \
	 ruby -e 'years = ARGV.map { |p| File.basename(p, ".csv").to_i }.sort; abort "confirmed source year gap" unless years == (1999..years.last).to_a' "$${cause_sources[@]}"; \
	 (( $$#annual_sources == 10 )) || { echo '年次確定死亡原CSVは1999〜2008年の10fileが必要です。'; exit 1; }; \
	 (( $$#pop_books == 11 )) || { echo '確定人口原bookは1999〜2009年の11fileが必要です。'; exit 1; }; \
	 regular_pop_files=("$(DATA_DIR)"/jp-pop-<->-<->.csv(Nom)); regular_pop=$$regular_pop_files[1]; \
	 test -n "$$regular_pop" || { echo '人口推計・月次公表表のCSVがありません。先に make schema-csv を実行してください。'; exit 1; }; \
	 command -v soffice >/dev/null || { echo 'LibreOfficeのsofficeが必要です。'; exit 1; }; \
	 mkdir -p "$(DATA_DIR)" "$(STATE_DIR)"; tmp=$$(mktemp -d); trap 'rm -rf "$$tmp"' EXIT; mkdir "$$tmp/books" "$$tmp/pop-csv"; \
	 cp "$${pop_books[@]}" "$$tmp/books/"; \
	 echo '[confirmed-csv] 確定人口bookの全sheetをCSVへ変換します。'; \
	 started=$$SECONDS; \
	 $(SOFFICE_RUN) --headless \
	   --convert-to 'csv:Text - txt - csv (StarCalc):44,34,76,1,,0,false,true,true,false,false,-1' \
	   --outdir "$$tmp/pop-csv" "$$tmp/books/"*.xls >/dev/null; \
	 converted_books=("$$tmp/pop-csv/"*.csv(N)); \
	 (( $$#converted_books >= $$#pop_books )) || { echo "soffice created only $$#converted_books CSVs from $$#pop_books population books"; exit 1; }; \
	 echo "[timing] population book conversion: $$((SECONDS - started))s"; \
	 stamp=$$(date +%Y%m%d-%H%M%S); pop_old="$(DATA_DIR)/jp-pop-cfm-legacy-$$stamp.csv"; annual_raw="$(DATA_DIR)/jp-dcause-cfm-yearly-raw-$$stamp.csv"; \
	 monthly="$(DATA_DIR)/jp-dcause-cfm-$$stamp.csv"; weekly="$(DATA_DIR)/jp-dcause-weekly-$$stamp.csv"; \
	 yearly="$(DATA_DIR)/jp-yearly-cfm-$$stamp.csv"; combined="$$tmp/jp-pop-combined.csv"; oldest="$$tmp/jp-pop-oldest.csv"; \
	 pop_all="$$tmp/jp-pop-cfm-legacy-all.csv"; \
	 started=$$SECONDS; ruby "$(ROOT)/import/jp-pop-confirmed-legacy.rb" --oldest-output "$$oldest" \
	   --all-output "$$pop_all" --exclude-ids "$$regular_pop" "$${converted_books[@]}" > "$$pop_old" || exit 1; \
	 echo "[timing] population CSV generation: $$((SECONDS - started))s"; \
	 started=$$SECONDS; ruby "$(ROOT)/import/jp-dcause-confirmed.rb" "$${cause_sources[@]}" > "$$monthly" || exit 1; \
	 echo "[timing] monthly death generation: $$((SECONDS - started))s"; \
	 started=$$SECONDS; ruby "$(ROOT)/import/jp-dcause-confirmed-yearly.rb" "$${annual_sources[@]}" > "$$annual_raw" || exit 1; \
	 echo "[timing] annual death generation: $$((SECONDS - started))s"; \
	 { head -1 "$$pop_all"; tail -n +2 "$$pop_all"; tail -n +2 "$$regular_pop"; } > "$$combined"; \
	 regular_death_files=("$(DATA_DIR)"/jp-dcause-<->-<->.csv(Nom)); regular_death=$$regular_death_files[1]; \
	 test -n "$$regular_death" || { echo '概数・速報月次死亡CSVがありません。先に make schema-csv を実行してください。'; exit 1; }; \
	 started=$$SECONDS; ruby "$(ROOT)/import/jp-dcause-weekly.rb" --population "$$combined" \
	   --preferred-monthly "$$monthly" "$$regular_death" > "$$weekly" || exit 1; \
	 echo "[timing] weekly death generation: $$((SECONDS - started))s"; \
	 started=$$SECONDS; ruby "$(ROOT)/import/jp-yearly.rb" --annual-death "$$annual_raw" --oldest-pop "$$oldest" \
	   --deaths-only "$$monthly" "$$combined" > "$$yearly" || exit 1; \
	 echo "[timing] annual population/rate generation: $$((SECONDS - started))s"; \
	 started=$$SECONDS; ruby "$(ROOT)/bin/validate-mstats-csv.rb" --require-src-url "$$annual_raw" || exit 1; \
	 ruby "$(ROOT)/bin/validate-mstats-csv.rb" --require-src-url "$$pop_old" "$$monthly" "$$weekly" "$$yearly" || exit 1; \
	 echo "[timing] CSV validation: $$((SECONDS - started))s"; \
	 echo "created $$pop_old ($$(($$(wc -l < "$$pop_old") - 1)) records)"; \
	 echo "created $$monthly ($$(($$(wc -l < "$$monthly") - 1)) records)"; \
	 echo "created $$weekly ($$(($$(wc -l < "$$weekly") - 1)) records; confirmed then provisional)"; \
	 echo "created $$annual_raw ($$(($$(wc -l < "$$annual_raw") - 1)) records)"; \
	 echo "created $$yearly ($$(($$(wc -l < "$$yearly") - 1)) records)"; \
	 echo "[timing] confirmed-csv total: $$((SECONDS - overall))s"; \
	 echo '[confirmed-csv] uploadとElasticsearch投入は行っていません。'

canonical-weekly-csv:
	@old_pop_files=("$(DATA_DIR)"/jp-pop-cfm-legacy-<->-<->.csv(Nom)); old_pop=$$old_pop_files[1]; \
	 pop_files=("$(DATA_DIR)"/jp-pop-<->-<->.csv(Nom)); pop=$$pop_files[1]; \
	 cfm_files=("$(DATA_DIR)"/jp-dcause-cfm-<->-<->.csv(Nom)); cfm=$$cfm_files[1]; \
	 current_files=("$(DATA_DIR)"/jp-dcause-<->-<->.csv(Nom)); current=$$current_files[1]; \
	 test -n "$$old_pop" -a -n "$$pop" -a -n "$$cfm" -a -n "$$current" || { echo 'canonical週次生成用CSVが不足しています。'; exit 1; }; \
	 work=$$(mktemp -d); trap 'rm -rf "$$work"' EXIT; \
	 { head -1 "$$old_pop"; tail -n +2 "$$old_pop"; tail -n +2 "$$pop"; } > "$$work/pop.csv"; \
	 stamp=$$(date +%Y%m%d-%H%M%S); out="$(DATA_DIR)/jp-dcause-weekly-$$stamp.csv"; \
	 started=$$SECONDS; ruby "$(ROOT)/import/jp-dcause-weekly.rb" --population "$$work/pop.csv" \
	   --preferred-monthly "$$cfm" "$$current" > "$$out"; \
	 echo "[timing] canonical weekly generation: $$((SECONDS - started))s"; \
	 ruby "$(ROOT)/bin/validate-mstats-csv.rb" --require-src-url "$$out"; \
	 echo "created $$out ($$(($$(wc -l < "$$out") - 1)) records)"

mort-csv:
	@pop_files=("$(DATA_DIR)"/jp-pop-<->-<->.csv(Nom)); pop=$$pop_files[1]; \
	 death_files=("$(DATA_DIR)"/jp-dcause-<->-<->.csv(Nom)); death=$$death_files[1]; \
	 test -n "$$pop" -a -n "$$death" || { echo 'mstats2026月次CSVが不足しています。先に make csv を実行してください。'; exit 1; }; \
	 mkdir -p "$(DATA_DIR)" "$(STATE_DIR)"; stamp=$$(date +%Y%m%d-%H%M%S); \
	 tmp="$(DATA_DIR)/.jp-dcause-weekly-$$stamp.csv.tmp"; \
	 out="$(DATA_DIR)/jp-dcause-weekly-$$stamp.csv"; \
	 log="$(STATE_DIR)/jp-dcause-weekly.log"; \
	 echo "[mort-csv] $${death:t}と$${pop:t}から週次CSVを生成します。"; \
	 if ! ruby "$(ROOT)/import/jp-dcause-weekly.rb" --population "$$pop" "$$death" > "$$tmp" 2> "$$log"; then cat "$$log"; rm -f "$$tmp"; exit 1; fi; \
	 header=$$(head -1 "$$tmp"); \
	 [[ $$header == id,loc,area,areaj,yearweek,category,*age_50_64 ]] || { echo "wrong weekly mstats2026 header: $$tmp"; rm -f "$$tmp"; exit 1; }; \
	 rows=$$(( $$(wc -l < "$$tmp") - 1 )); (( rows > 0 )) || { echo "no weekly data rows: $$tmp"; rm -f "$$tmp"; exit 1; }; \
	 duplicates=$$(tail -n +2 "$$tmp" | cut -d, -f1 | LC_ALL=C sort | uniq -d | head -1); \
	 [[ -z $$duplicates ]] || { echo "duplicate weekly id: $$duplicates"; rm -f "$$tmp"; exit 1; }; \
	 periods=$$(tail -n +2 "$$tmp" | cut -d, -f5 | LC_ALL=C sort -u); \
	 first=$$(print -r -- "$$periods" | head -1); last=$$(print -r -- "$$periods" | tail -1); \
	 mv "$$tmp" "$$out"; \
	 echo "created $$out: rows=$$rows periods=$$(print -r -- "$$periods" | wc -l | tr -d ' ') ($$first..$$last)"; \
	 echo '[mort-csv] uploadとElasticsearch投入はまだ行いません。'

stmf-csv:
	@source="$(STMF_SOURCE)"; test -s "$$source" || { echo 'STMF pooled CSVがありません: $(STMF_SOURCE)'; exit 1; }; \
	 mkdir -p "$(DATA_DIR)" "$(STATE_DIR)"; stamp=$$(date +%Y%m%d-%H%M%S); \
	 tmp="$(DATA_DIR)/.stmf-weekly-$$stamp.csv.tmp"; \
	 out="$(DATA_DIR)/stmf-weekly-$$stamp.csv"; \
	 log="$(STATE_DIR)/stmf-weekly.log"; \
	 echo "[stmf-csv] $${source:t}を週次CSVへ変換します。"; \
	 if ! ruby "$(ROOT)/import/stmf-weekly.rb" "$$source" > "$$tmp" 2> "$$log"; then cat "$$log"; rm -f "$$tmp"; exit 1; fi; \
	 rows=$$(( $$(wc -l < "$$tmp") - 1 )); (( rows > 0 )) || { echo "no STMF rows: $$tmp"; rm -f "$$tmp"; exit 1; }; \
	 duplicates=$$(tail -n +2 "$$tmp" | cut -d, -f1 | LC_ALL=C sort | uniq -d | head -1); \
	 [[ -z $$duplicates ]] || { echo "duplicate STMF id: $$duplicates"; rm -f "$$tmp"; exit 1; }; \
	 ruby "$(ROOT)/bin/validate-mstats-csv.rb" --require-src-url "$$tmp" || { rm -f "$$tmp"; exit 1; }; \
	 periods=$$(tail -n +2 "$$tmp" | cut -d, -f5 | LC_ALL=C sort -u); \
	 first=$$(print -r -- "$$periods" | head -1); last=$$(print -r -- "$$periods" | tail -1); \
	 mv "$$tmp" "$$out"; \
	 echo "created $$out: rows=$$rows periods=$$(print -r -- "$$periods" | wc -l | tr -d ' ') ($$first..$$last)"; \
	 echo '[stmf-csv] uploadとElasticsearch投入はまだ行いません。'

yearly-csv: jp-yearly-csv

jp-yearly-csv:
	@pop_files=("$(DATA_DIR)"/jp-pop-<->-<->.csv(Nom)); pop=$$pop_files[1]; \
	 old_pop_files=("$(DATA_DIR)"/jp-pop-cfm-legacy-<->-<->.csv(Nom)); old_pop=$$old_pop_files[1]; \
	 death_files=("$(DATA_DIR)"/jp-dcause-<->-<->.csv(Nom)); death=$$death_files[1]; \
	 test -n "$$pop" -a -n "$$old_pop" -a -n "$$death" || { echo '月次CSVが不足しています。先に make schema-csv confirmed-csv を実行してください。'; exit 1; }; \
	 mkdir -p "$(DATA_DIR)"; work=$$(mktemp -d); trap 'rm -rf "$$work"' EXIT; \
	 { head -1 "$$old_pop"; tail -n +2 "$$old_pop"; tail -n +2 "$$pop"; } > "$$work/pop-history.csv"; \
	 stamp=$$(date +%Y%m%d-%H%M%S); \
	 out="$(DATA_DIR)/jp-yearly-$$stamp.csv"; tmp="$$out.tmp"; \
	 ruby "$(ROOT)/import/jp-yearly.rb" "$$death" "$$work/pop-history.csv" > "$$tmp"; \
	 ruby "$(ROOT)/bin/validate-mstats-csv.rb" --require-src-url "$$tmp"; \
	 mv "$$tmp" "$$out"; echo "created $$out"

us-yearly-csv:
	@test -s "$(US_MORTYEAR_SOURCE)"
	@mkdir -p "$(DATA_DIR)"; stamp=$$(date +%Y%m%d-%H%M%S); \
	 out="$(DATA_DIR)/us-yearly-$$stamp.csv"; tmp="$$out.tmp"; \
	 if ! ruby "$(ROOT)/import/us-infant-yearly.rb" "$(US_MORTYEAR_SOURCE)" > "$$tmp"; then rm -f "$$tmp"; exit 1; fi; \
	 if ! ruby "$(ROOT)/bin/validate-mstats-csv.rb" --require-src-url "$$tmp"; then rm -f "$$tmp"; exit 1; fi; \
	 mv "$$tmp" "$$out"; echo "created $$out"

oecd-infant-yearly-csv:
	@mkdir -p "$(OECD_DIR)" "$(DATA_DIR)"; tmp_source="$(OECD_MIM_SOURCE).tmp"; \
	 if ! curl -fsSL -H 'Accept: text/csv' '$(OECD_MIM_URL)' -o "$$tmp_source"; then rm -f "$$tmp_source"; exit 1; fi; \
	 header=$$(head -1 "$$tmp_source" | tr -d '\r'); \
	 if test "$$header" != 'DATAFLOW,REF_AREA,FREQ,MEASURE,UNIT_MEASURE,AGE,SEX,SOCIO_ECON_STATUS,DEATH_CAUSE,CALC_METHODOLOGY,GESTATION_THRESHOLD,HEALTH_STATUS,DISEASE,CANCER_SITE,TIME_PERIOD,OBS_VALUE,DECIMALS,OBS_STATUS,OBS_STATUS2,OBS_STATUS3,UNIT_MULT'; then rm -f "$$tmp_source"; echo 'unexpected OECD CSV header'; exit 1; fi; \
	 mv "$$tmp_source" "$(OECD_MIM_SOURCE)"; stamp=$$(date +%Y%m%d-%H%M%S); \
	 out="$(DATA_DIR)/oecd-infant-yearly-$$stamp.csv"; tmp="$$out.tmp"; \
	 if ! ruby "$(ROOT)/import/oecd-infant-yearly.rb" "$(OECD_MIM_SOURCE)" "$(WPP_DEMOGRAPHIC)" > "$$tmp"; then rm -f "$$tmp"; exit 1; fi; \
	 if ! ruby "$(ROOT)/bin/validate-mstats-csv.rb" --require-src-url "$$tmp"; then rm -f "$$tmp"; exit 1; fi; \
	 mv "$$tmp" "$$out"; echo "created $$out"; \
	 echo '[oecd-infant-yearly-csv] uploadとElasticsearch投入は行いません。'

jp-infant-yearly-csv:
	@test -s "$(JP_INFANT_SOURCE)" || { echo "日本乳児死亡sourceがありません: $(JP_INFANT_SOURCE)"; exit 1; }
	@test -s "$(JP_PERINATAL_SOURCE)" || { echo "日本周産期死亡sourceがありません: $(JP_PERINATAL_SOURCE)"; exit 1; }
	@mkdir -p "$(DATA_DIR)"; stamp=$$(date +%Y%m%d-%H%M%S); \
	 out="$(DATA_DIR)/jp-infant-yearly-$$stamp.csv"; tmp="$$out.tmp"; \
	 if ! ruby "$(ROOT)/import/jp-infant-yearly.rb" "$(JP_INFANT_SOURCE)" "$(JP_PERINATAL_SOURCE)" > "$$tmp"; then rm -f "$$tmp"; exit 1; fi; \
	 if ! ruby "$(ROOT)/bin/validate-mstats-csv.rb" --require-src-url "$$tmp"; then rm -f "$$tmp"; exit 1; fi; \
	 mv "$$tmp" "$$out"; echo "created $$out"; \
	 echo '[jp-infant-yearly-csv] uploadとElasticsearch投入は行いません。'

wpp-yearly-csv:
	@for file in "$(WPP_DEMOGRAPHIC)" "$(WPP_DEATH_HIST)" "$(WPP_DEATH_PROJ)" \
	  "$(WPP_EXPOSURE_HIST)" "$(WPP_EXPOSURE_PROJ)"; do \
	   test -s "$$file" || { echo "WPP source is missing: $$file"; exit 1; }; \
	   gzip -t "$$file"; \
	 done; \
	 mkdir -p "$(DATA_DIR)"; stamp=$$(date +%Y%m%d-%H%M%S); \
	 out="$(DATA_DIR)/un-wpp-yearly-$$stamp.csv"; tmp="$$out.tmp"; \
	 if ! python3 "$(ROOT)/import/un-wpp-yearly.py" \
	   "$(WPP_DEMOGRAPHIC)" "$(WPP_DEATH_HIST)" "$(WPP_DEATH_PROJ)" \
	   "$(WPP_EXPOSURE_HIST)" "$(WPP_EXPOSURE_PROJ)" > "$$tmp"; then rm -f "$$tmp"; exit 1; fi; \
	 if ! ruby "$(ROOT)/bin/validate-mstats-csv.rb" --require-src-url "$$tmp"; then rm -f "$$tmp"; exit 1; fi; \
	 mv "$$tmp" "$$out"; echo "created $$out"; \
	 echo '[wpp-yearly-csv] uploadとElasticsearch投入は行いません。'

fetch-un-monthly:
	@mkdir -p "$(UN_MONTHLY_DIR)"; tmp="$(UN_MONTHLY_ARCHIVE).tmp"; unpack=$$(mktemp -d); \
	 trap 'rm -f "$$tmp"; rm -rf "$$unpack"' EXIT; \
	 curl -fL --retry 3 --retry-delay 5 '$(UN_MONTHLY_URL)' -o "$$tmp"; \
	 test -s "$$tmp" || { echo 'UNdata download is empty'; exit 1; }; \
	 unzip -t "$$tmp"; unzip -q "$$tmp" -d "$$unpack"; \
	 files=("$$unpack"/*.csv(N)); (( $${#files} == 1 )) || { echo 'UNdata archive must contain exactly one CSV'; exit 1; }; \
	 header=$$(head -1 "$$files[1]" | tr -d '\r'); \
	 [[ $$header == '"Country or Area","Year","Area","Month","Record Type","Reliability","Source Year","Value","Value Footnotes"'* ]] || { echo "unexpected UNdata header: $$header"; exit 1; }; \
	 mv "$$tmp" "$(UN_MONTHLY_ARCHIVE)"; cp "$$files[1]" "$(UN_MONTHLY_SOURCE)"; \
	 echo "created $(UN_MONTHLY_SOURCE)"

un-monthly-csv:
	@test -s "$(UN_MONTHLY_SOURCE)" || { echo "UN monthly source is missing: $(UN_MONTHLY_SOURCE)"; exit 1; }
	@wpp_files=("$(DATA_DIR)"/un-wpp-yearly-<->-<->.csv(Nom)); wpp=$$wpp_files[1]; \
	 test -n "$$wpp" || { echo 'WPP年次CSVがありません。'; exit 1; }; \
	 stamp=$$(date +%Y%m%d-%H%M%S); out="$(DATA_DIR)/un-monthly-mortality-$$stamp.csv"; tmp="$$out.tmp"; \
	 if ! ruby "$(ROOT)/import/un-monthly-mortality.rb" "$(UN_MONTHLY_SOURCE)" "$$wpp" > "$$tmp"; then rm -f "$$tmp"; exit 1; fi; \
	 if ! ruby "$(ROOT)/bin/validate-mstats-csv.rb" --require-src-url "$$tmp"; then rm -f "$$tmp"; exit 1; fi; \
	 mv "$$tmp" "$$out"; echo "created $$out"; \
	 echo '[un-monthly-csv] uploadとElasticsearch投入は行いません。'

ncc-python:
	@mkdir -p "$(NCC_PYTHON_DIR)"; \
	 if ! PYTHONPATH="$(NCC_PYTHON_DIR)" python3 -c 'import xlrd, msoffcrypto' 2>/dev/null; then \
	   python3 -m pip install --disable-pip-version-check --target "$(NCC_PYTHON_DIR)" xlrd msoffcrypto-tool; \
	 fi

ncc-cancer-sample-csv: ncc-python
	@for file in "$(NCC_MORTALITY_SOURCE)" "$(MCIJ_INCIDENCE_SOURCE)" "$(NCR_INCIDENCE_SOURCE)"; do \
	   test -s "$$file" || { echo "NCC cancer source is missing: $$file"; exit 1; }; \
	 done; \
	 work=$$(mktemp -d); trap 'rm -rf "$$work"' EXIT; started=$$SECONDS; \
	 PYTHONPATH="$(NCC_PYTHON_DIR)" python3 "$(ROOT)/import/ncc-cancer-yearly.py" --category death --type ncc --encrypted --years 2024 --codes c53 "$(NCC_MORTALITY_SOURCE)" > "$$work/ncc.csv"; \
	 PYTHONPATH="$(NCC_PYTHON_DIR)" python3 "$(ROOT)/import/ncc-cancer-yearly.py" --category incidence --type mcij --years 2015 --codes c53 "$(MCIJ_INCIDENCE_SOURCE)" > "$$work/mcij.csv"; \
	 PYTHONPATH="$(NCC_PYTHON_DIR)" python3 "$(ROOT)/import/ncc-cancer-yearly.py" --category incidence --type ncr --years 2016 --codes c53 "$(NCR_INCIDENCE_SOURCE)" > "$$work/ncr.csv"; \
	 ruby "$(ROOT)/bin/validate-mstats-csv.rb" --require-src-url "$$work"/*.csv; \
	 ruby -rcsv -e 'ARGV.each { |path| rows = CSV.read(path, headers: true).select { |row| row["rate"].to_s.empty? }; abort "age_75plus missing: #$${path}" if rows.empty? || rows.any? { |row| row["age_75plus"].to_s.empty? } }; puts "NCC age_75plus sample validation=ok"' "$$work"/*.csv; \
	 echo "[timing] NCC cancer sample CSV generation and validation: $$((SECONDS - started))s"

ncc-cancer-csv: ncc-python
	@for file in "$(NCC_MORTALITY_SOURCE)" "$(MCIJ_INCIDENCE_SOURCE)" "$(NCR_INCIDENCE_SOURCE)"; do \
	   test -s "$$file" || { echo "NCC cancer source is missing: $$file"; exit 1; }; \
	 done; \
	 mkdir -p "$(DATA_DIR)"; stamp=$$(date +%Y%m%d-%H%M%S); overall=$$SECONDS; \
	 ncc="$(DATA_DIR)/ncc-cancer-mortality-$$stamp.csv"; mcij="$(DATA_DIR)/mcij-cancer-incidence-$$stamp.csv"; ncr="$(DATA_DIR)/ncr-cancer-incidence-$$stamp.csv"; \
	 started=$$SECONDS; PYTHONPATH="$(NCC_PYTHON_DIR)" python3 "$(ROOT)/import/ncc-cancer-yearly.py" --category death --type ncc --encrypted "$(NCC_MORTALITY_SOURCE)" > "$$ncc"; echo "[timing] NCC mortality CSV generation: $$((SECONDS - started))s"; \
	 started=$$SECONDS; PYTHONPATH="$(NCC_PYTHON_DIR)" python3 "$(ROOT)/import/ncc-cancer-yearly.py" --category incidence --type mcij "$(MCIJ_INCIDENCE_SOURCE)" > "$$mcij"; echo "[timing] MCIJ incidence CSV generation: $$((SECONDS - started))s"; \
	 started=$$SECONDS; PYTHONPATH="$(NCC_PYTHON_DIR)" python3 "$(ROOT)/import/ncc-cancer-yearly.py" --category incidence --type ncr "$(NCR_INCIDENCE_SOURCE)" > "$$ncr"; echo "[timing] NCR incidence CSV generation: $$((SECONDS - started))s"; \
	 started=$$SECONDS; ruby "$(ROOT)/bin/validate-mstats-csv.rb" --require-src-url "$$ncc" "$$mcij" "$$ncr"; echo "[timing] NCC cancer CSV validation: $$((SECONDS - started))s"; \
	 for file in "$$ncc" "$$mcij" "$$ncr"; do echo "created $$file ($$(($$(wc -l < "$$file") - 1)) records)"; done; \
	 echo "[timing] NCC cancer CSV total: $$((SECONDS - overall))s"; \
	 echo '[ncc-cancer-csv] uploadとElasticsearch投入は行っていません。'

rebuild-all-csv:
	@started=$$SECONDS; \
	 for target in schema-csv confirmed-csv jp-yearly-csv jp-infant-yearly-csv us-yearly-csv stmf-csv wpp-yearly-csv oecd-infant-yearly-csv un-monthly-csv exdeaths-csv ncc-cancer-csv covid-vaxx-weekly-csv; do \
	   echo "[rebuild-all-csv] $$target"; \
	   $(MAKE) --no-print-directory "$$target" || exit 1; \
	 done; \
	 $(MAKE) --no-print-directory check-latest-id-collisions || exit 1; \
	 echo "[timing] all CSV generation: $$((SECONDS - started))s"

validate-csv:
	@test -n "$(FILES)" || { echo 'FILES="CSV ..."を指定してください。'; exit 1; }
	@ruby "$(ROOT)/bin/validate-mstats-csv.rb" --require-src-url $(FILES)

upload-official: upload
	@jp_files=("$(DATA_DIR)"/jp-yearly-<->-<->.csv(Nom)); jp=$$jp_files[1]; \
	 jp_infant_files=("$(DATA_DIR)"/jp-infant-yearly-<->-<->.csv(Nom)); jp_infant=$$jp_infant_files[1]; \
	 us_files=("$(DATA_DIR)"/us-yearly-<->-<->.csv(Nom)); us=$$us_files[1]; \
	 test -n "$$jp" -a -n "$$jp_infant" -a -n "$$us" || { echo '日本年次・日本乳児年次・米国年次CSVのいずれかがありません。'; exit 1; }; \
	 ruby "$(ROOT)/bin/validate-mstats-csv.rb" --require-src-url "$$jp" "$$jp_infant" "$$us"; \
	 echo '[upload-official] 最新の日本・米国年次CSVを$(SERVER)へ送ります。'; \
	 scp "$$jp" "$$jp_infant" "$$us" $(SERVER):$(SERVER_MSTATS_DIR)/data/; \
	 ssh $(SERVER) "cd $(SERVER_MSTATS_DIR) && ln -sfn data/$${jp:t} jp-yearly.csv && ln -sfn data/$${jp_infant:t} jp-infant-yearly.csv && ln -sfn data/$${us:t} us-yearly.csv"

upload-hmd:
	@files=("$(DATA_DIR)"/stmf-weekly-<->-<->.csv(Nom)); file=$$files[1]; \
	 test -n "$$file" || { echo 'HMD週次CSVがありません。'; exit 1; }; \
	 ruby "$(ROOT)/bin/validate-mstats-csv.rb" --require-src-url "$$file"; \
	 scp "$$file" $(SERVER):$(SERVER_MSTATS_DIR)/data/; \
	 ssh $(SERVER) "cd $(SERVER_MSTATS_DIR) && ln -sfn data/$${file:t} stmf-weekly.csv"

upload-wpp:
	@files=("$(DATA_DIR)"/un-wpp-yearly-<->-<->.csv(Nom)); file=$$files[1]; \
	 test -n "$$file" || { echo 'WPP年次CSVがありません。'; exit 1; }; \
	 ruby "$(ROOT)/bin/validate-mstats-csv.rb" --require-src-url "$$file"; \
	 scp "$$file" $(SERVER):$(SERVER_MSTATS_DIR)/data/; \
	 ssh $(SERVER) "cd $(SERVER_MSTATS_DIR) && ln -sfn data/$${file:t} un-wpp-yearly.csv"

upload-oecd:
	@files=("$(DATA_DIR)"/oecd-infant-yearly-<->-<->.csv(Nom)); file=$$files[1]; \
	 test -n "$$file" || { echo 'OECD乳児・周産期年次CSVがありません。'; exit 1; }; \
	 ruby "$(ROOT)/bin/validate-mstats-csv.rb" --require-src-url "$$file"; \
	 scp "$$file" $(SERVER):$(SERVER_MSTATS_DIR)/data/; \
	 ssh $(SERVER) "cd $(SERVER_MSTATS_DIR) && ln -sfn data/$${file:t} oecd-infant-yearly.csv"

upload-un-monthly:
	@files=("$(DATA_DIR)"/un-monthly-mortality-<->-<->.csv(Nom)); file=$$files[1]; \
	 test -n "$$file" || { echo 'UN月次死亡CSVがありません。'; exit 1; }; \
	 ruby "$(ROOT)/bin/validate-mstats-csv.rb" --require-src-url "$$file"; \
	 scp "$$file" $(SERVER):$(SERVER_MSTATS_DIR)/data/; \
	 ssh $(SERVER) "cd $(SERVER_MSTATS_DIR) && ln -sfn data/$${file:t} un-monthly-mortality.csv"

upload-confirmed:
	@pop_files=("$(DATA_DIR)"/jp-pop-cfm-legacy-<->-<->.csv(Nom)); pop=$$pop_files[1]; \
	 monthly_files=("$(DATA_DIR)"/jp-dcause-cfm-<->-<->.csv(Nom)); monthly=$$monthly_files[1]; \
	 yearly_files=("$(DATA_DIR)"/jp-yearly-cfm-<->-<->.csv(Nom)); yearly=$$yearly_files[1]; \
	 test -n "$$pop" -a -n "$$monthly" -a -n "$$yearly" || { echo '日本確定数CSVが不足しています。'; exit 1; }; \
	 ruby "$(ROOT)/bin/validate-mstats-csv.rb" --require-src-url "$$pop" "$$monthly" "$$yearly"; \
	 scp "$$pop" "$$monthly" "$$yearly" $(SERVER):$(SERVER_MSTATS_DIR)/data/; \
	 ssh $(SERVER) "cd $(SERVER_MSTATS_DIR) && ln -sfn data/$${pop:t} jp-pop-cfm-legacy.csv && ln -sfn data/$${monthly:t} jp-dcause-cfm.csv && ln -sfn data/$${yearly:t} jp-yearly-cfm.csv"

upload-japan-mortality:
	@files=(); \
	 for pattern in jp-pop jp-dcause jp-dcause-weekly jp-yearly jp-pop-cfm-legacy jp-dcause-cfm jp-yearly-cfm; do \
	   candidates=("$(DATA_DIR)/$${pattern}-"<->-<->.csv(Nom)); \
	   (( $$#candidates )) || { echo "日本人口・死亡CSVがありません: $$pattern"; exit 1; }; \
	   files+=("$${candidates[1]}"); \
	 done; \
	 ruby "$(ROOT)/bin/validate-mstats-csv.rb" --require-src-url "$${files[@]}"; \
	 scp "$${files[@]}" $(SERVER):$(SERVER_MSTATS_DIR)/data/; \
	 ssh $(SERVER) "cd $(SERVER_MSTATS_DIR) && ln -sfn data/$${files[1]:t} jp-pop.csv && ln -sfn data/$${files[2]:t} jp-dcause.csv && ln -sfn data/$${files[3]:t} jp-dcause-weekly.csv && ln -sfn data/$${files[4]:t} jp-yearly.csv && ln -sfn data/$${files[5]:t} jp-pop-cfm-legacy.csv && ln -sfn data/$${files[6]:t} jp-dcause-cfm.csv && ln -sfn data/$${files[7]:t} jp-yearly-cfm.csv"

upload-exdeaths-sample:
	@files=("$(DATA_DIR)"/exdeaths-weekly-national-<->-<->.csv(Nom)); file=$$files[1]; \
	 test -n "$$file" || { echo '全国短縮CSVがありません。'; exit 1; }; \
	 ruby "$(ROOT)/bin/validate-mstats-csv.rb" --require-src-url "$$file"; \
	 scp "$$file" $(SERVER):$(SERVER_MSTATS_DIR)/data/; \
	 ssh $(SERVER) "cd $(SERVER_MSTATS_DIR) && ln -sfn data/$${file:t} exdeaths-weekly-national.csv"

upload-exdeaths:
	@files=("$(DATA_DIR)"/exdeaths-weekly-<->-<->.csv(Nom)); file=$$files[1]; \
	 test -n "$$file" || { echo '全地域CSVがありません。'; exit 1; }; \
	 ruby "$(ROOT)/bin/validate-mstats-csv.rb" --require-src-url "$$file"; \
	 scp "$$file" $(SERVER):$(SERVER_MSTATS_DIR)/data/; \
	 ssh $(SERVER) "cd $(SERVER_MSTATS_DIR) && ln -sfn data/$${file:t} exdeaths-weekly.csv"

upload-ncc:
	@files=(); \
	 for pattern in ncc-cancer-mortality mcij-cancer-incidence ncr-cancer-incidence; do \
	   candidates=("$(DATA_DIR)/$${pattern}-"<->-<->.csv(Nom)); \
	   (( $$#candidates )) || { echo "NCC cancer CSV is missing: $$pattern"; exit 1; }; \
	   files+=("$${candidates[1]}"); \
	 done; \
	 ruby "$(ROOT)/bin/validate-mstats-csv.rb" --require-src-url "$${files[@]}"; \
	 scp "$${files[@]}" $(SERVER):$(SERVER_MSTATS_DIR)/data/; \
	 ssh $(SERVER) "cd $(SERVER_MSTATS_DIR) && ln -sfn data/$${files[1]:t} ncc-cancer-mortality.csv && ln -sfn data/$${files[2]:t} mcij-cancer-incidence.csv && ln -sfn data/$${files[3]:t} ncr-cancer-incidence.csv"

upload-covid-vaxx:
	@files=("$(DATA_DIR)"/covid-vaxx-weekly-<->-<->.csv(Nom)); file=$$files[1]; \
	 test -n "$$file" || { echo 'COVID・ワクチン週次CSVがありません。'; exit 1; }; \
	 ruby "$(ROOT)/bin/validate-mstats-csv.rb" --require-src-url "$$file"; \
	 scp "$$file" $(SERVER):$(SERVER_MSTATS_DIR)/data/; \
	 ssh $(SERVER) "cd $(SERVER_MSTATS_DIR) && ln -sfn data/$${file:t} covid-vaxx-weekly.csv"

upload-yearly: upload-official upload-wpp

upload-mstats-all: upload-official upload-hmd upload-wpp upload-oecd upload-un-monthly upload-confirmed upload-exdeaths upload-ncc upload-covid-vaxx

check-latest-id-collisions:
	@patterns=(jp-dcause jp-pop jp-dcause-weekly jp-yearly \
	  jp-infant-yearly us-yearly jp-pop-cfm-legacy jp-dcause-cfm \
	  jp-yearly-cfm stmf-weekly exdeaths-weekly \
	  un-wpp-yearly oecd-infant-yearly un-monthly-mortality \
	  ncc-cancer-mortality mcij-cancer-incidence ncr-cancer-incidence covid-vaxx-weekly); \
	 files=(); for pattern in $$patterns; do candidates=("$(DATA_DIR)/$${pattern}-"<->-<->.csv(Nom)); \
	   (( $$#candidates )) || { echo "latest CSV is missing: $$pattern"; exit 1; }; files+=("$${candidates[1]}"); done; \
	 duplicates=$$(for file in $$files; do tail -n +2 "$$file" | cut -d, -f1; done | LC_ALL=C sort | uniq -d | head -20); \
	 [[ -z $$duplicates ]] || { echo "duplicate IDs across latest CSVs:"; print -r -- "$$duplicates"; exit 1; }; \
	 echo "latest CSV cross-validation=ok files=$$#files"

morttr-catalog-csv:
	@patterns=(jp-yearly jp-infant-yearly us-yearly jp-yearly-cfm \
	  jp-dcause-weekly stmf-weekly exdeaths-weekly \
	  un-wpp-yearly oecd-infant-yearly covid-vaxx-weekly); \
	 files=(); for pattern in $$patterns; do candidates=("$(DATA_DIR)/$${pattern}-"<->-<->.csv(Nom)); \
	   (( $$#candidates )) || { echo "latest CSV is missing: $$pattern"; exit 1; }; files+=("$${candidates[1]}"); done; \
	 started=$$SECONDS; args=(); for file in $$files; do args+=(--catalog-csv "$$file"); done; \
	 mkdir -p "$(CATALOG_DIR)"; \
	 REQUEST_METHOD=GET ruby "$(MORTTR)" --index "$(YEARLY_INDEX)" --cache-dir "$(CATALOG_DIR)" --rebuild-catalog "$${args[@]}"; \
	 echo "[timing] morttr catalog from CSV: $$((SECONDS - started))s files=$$#files"

# 旧target名は手順書やshell履歴との互換用に残す。
# Keep the former target name for documentation and shell-history compatibility.
mortyear-catalog-csv: morttr-catalog-csv

morttr-qr:
	@command -v qrencode >/dev/null || { echo 'qrencodeが必要です。'; exit 1; }; \
	 tmp="$(MORTTR_QR).tmp"; qrencode -t SVG -o "$$tmp" "$(MORTTR_URL)"; mv "$$tmp" "$(MORTTR_QR)"; \
	 echo "created $(MORTTR_QR) -> $(MORTTR_URL)"

morttr-check:
	@ruby -c "$(MORTTR)"
	@node --check "$(ROOT)/bin/test-web-actions.js"
	@ruby "$(ROOT)/bin/test-web.rb" --ids MY01,MY31,MY32,MY33
	@node "$(ROOT)/bin/test-web-dom.js" --ids MY01,MY31,MY32,MY33
	@node "$(ROOT)/bin/test-web-actions.js" --ids MY31

.PHONY: morttr-iframe-check
morttr-iframe-check:
	@ruby -c "$(MORTTR)"
	@node "$(ROOT)/test/morttr-iframe-test.js" "$(MORTTR)"

morttr-calc-check:
	@node --check "$(ROOT)/../web/morttr-calc.js"
	@node --check "$(ROOT)/../web/morttr-sim-worker.js"
	@node --check "$(ROOT)/test/morttr-calc-test.js"
	@node --check "$(ROOT)/test/morttr-browser-calc-test.js"
	@ruby -c "$(ROOT)/test/morttr-cache-test.rb"
	@node "$(ROOT)/test/morttr-calc-test.js"

reset-mstats-index:
	@[[ "$(YEARLY_INDEX)" == mstats<-> ]] || { echo 'YEARLY_INDEXはmstatsに年月日等を続けた物理index名に限定します。'; exit 1; }; \
	 started=$$SECONDS; mapping="$(ROOT)/config/elasticsearch/mstats2026.json"; \
	 ruby -rjson -e 'JSON.parse(File.read(ARGV[0]))' "$$mapping"; \
	 scp "$$mapping" $(SERVER):$(SERVER_MSTATS_DIR)/mstats-index-mapping.json; \
	 ssh $(SERVER) 'index="$(YEARLY_INDEX)"; cred=/Users/magician/.config/mstats/espass.txt; user=$$(cut -d: -f1 "$$cred"); pass=$$(cut -d: -f2- "$$cred"); curl -fsS -u "$$user:$$pass" -X DELETE "http://127.0.0.1:9200/$$index" >/dev/null 2>&1 || true; curl -fsS -u "$$user:$$pass" -H "Content-Type: application/json" -X PUT "http://127.0.0.1:9200/$$index" --data-binary @/Users/magician/$(SERVER_MSTATS_DIR)/mstats-index-mapping.json'; \
	 echo; echo "[timing] index delete/create: $$((SECONDS - started))s"

clone-mstats-index: reset-mstats-index
	@[[ "$(SOURCE_INDEX)" == mstats<-> && "$(YEARLY_INDEX)" == mstats<-> && "$(SOURCE_INDEX)" != "$(YEARLY_INDEX)" ]] || { echo 'SOURCE_INDEXとYEARLY_INDEXには異なる物理index名を指定してください。'; exit 1; }; \
	 started=$$SECONDS; \
	 ssh $(SERVER) 'src="$(SOURCE_INDEX)"; dst="$(YEARLY_INDEX)"; cred=/Users/magician/.config/mstats/espass.txt; user=$$(cut -d: -f1 "$$cred"); pass=$$(cut -d: -f2- "$$cred"); curl -fsS -u "$$user:$$pass" -H "Content-Type: application/json" -X POST "http://127.0.0.1:9200/_reindex?wait_for_completion=true&refresh=true" -d "{\"source\":{\"index\":\"$$src\"},\"dest\":{\"index\":\"$$dst\",\"op_type\":\"create\"}}"'; \
	 echo; echo "[timing] index clone: $$((SECONDS - started))s"

check-mstats-index:
	@ssh $(SERVER) 'index="$(YEARLY_INDEX)"; cred=/Users/magician/.config/mstats/espass.txt; user=$$(cut -d: -f1 "$$cred"); pass=$$(cut -d: -f2- "$$cred"); curl -fsS -u "$$user:$$pass" "http://127.0.0.1:9200/$$index/_count"; echo; curl -fsS -u "$$user:$$pass" "http://127.0.0.1:9200/$$index/_mapping/field/age_75plus,age_85plus,age_100plus,age_85over,age_100over"; echo'

delete-ncc-index-records:
	@[[ "$(YEARLY_INDEX)" == mstats<-> ]] || { echo 'YEARLY_INDEXにはmstats aliasではなく日付付き物理indexを指定してください。'; exit 1; }; \
	 ssh $(SERVER) 'index="$(YEARLY_INDEX)"; cred=/Users/magician/.config/mstats/espass.txt; user=$$(cut -d: -f1 "$$cred"); pass=$$(cut -d: -f2- "$$cred"); body="{\"query\":{\"terms\":{\"type\":[\"ncc\",\"mcij\",\"ncr\"]}}}"; echo "[delete-ncc-index-records] before"; curl -fsS -u "$$user:$$pass" -H "Content-Type: application/json" "http://127.0.0.1:9200/$$index/_count" -d "$$body"; echo; curl -fsS -u "$$user:$$pass" -H "Content-Type: application/json" -X POST "http://127.0.0.1:9200/$$index/_delete_by_query?conflicts=proceed&refresh=true&wait_for_completion=true" -d "$$body"; echo; echo "[delete-ncc-index-records] after"; curl -fsS -u "$$user:$$pass" -H "Content-Type: application/json" "http://127.0.0.1:9200/$$index/_count" -d "$$body"; echo'

replace-ncc-index: ncc-cancer-csv upload-ncc
	@$(MAKE) --no-print-directory delete-ncc-index-records YEARLY_INDEX="$(YEARLY_INDEX)" || exit 1; \
	 $(MAKE) --no-print-directory logstash-ncc YEARLY_INDEX="$(YEARLY_INDEX)" || exit 1; \
	 echo '[replace-ncc-index] NCC系列の削除・再投入が完了しました。'

delete-japan-mortality-index-records:
	@[[ "$(YEARLY_INDEX)" == mstats<-> ]] || { echo 'YEARLY_INDEXにはmstats aliasではなく日付付き物理indexを指定してください。'; exit 1; }; \
	 script="$(ROOT)/bin/delete-mstats-csv-records.rb"; \
	 ruby -c "$$script"; scp "$$script" $(SERVER):$(SERVER_MSTATS_DIR)/delete-mstats-csv-records.rb; \
	 ssh $(SERVER) 'cred=/Users/magician/.config/mstats/espass.txt; export MSTATS_ES_USER=$$(cut -d: -f1 "$$cred"); export ES_PASSWORD=$$(cut -d: -f2- "$$cred"); ruby /Users/magician/$(SERVER_MSTATS_DIR)/delete-mstats-csv-records.rb --index "$(YEARLY_INDEX)" /Users/magician/$(SERVER_MSTATS_DIR)/jp-pop.csv /Users/magician/$(SERVER_MSTATS_DIR)/jp-dcause.csv /Users/magician/$(SERVER_MSTATS_DIR)/jp-dcause-weekly.csv /Users/magician/$(SERVER_MSTATS_DIR)/jp-yearly.csv /Users/magician/$(SERVER_MSTATS_DIR)/jp-pop-cfm-legacy.csv /Users/magician/$(SERVER_MSTATS_DIR)/jp-dcause-cfm.csv /Users/magician/$(SERVER_MSTATS_DIR)/jp-yearly-cfm.csv'

replace-japan-mortality-index: japan-mortality-csv upload-japan-mortality
	@$(MAKE) --no-print-directory delete-japan-mortality-index-records YEARLY_INDEX="$(YEARLY_INDEX)" || exit 1; \
	 $(MAKE) --no-print-directory logstash-japan-mortality YEARLY_INDEX="$(YEARLY_INDEX)" || exit 1; \
	 echo '[replace-japan-mortality-index] 日本人口・死亡系列の削除・再投入が完了しました。'

logstash-official: IMPORT_FILES=/Users/magician/$(SERVER_MSTATS_DIR)/jp-dcause.csv /Users/magician/$(SERVER_MSTATS_DIR)/jp-pop.csv /Users/magician/$(SERVER_MSTATS_DIR)/jp-dcause-weekly.csv /Users/magician/$(SERVER_MSTATS_DIR)/jp-yearly.csv /Users/magician/$(SERVER_MSTATS_DIR)/jp-infant-yearly.csv /Users/magician/$(SERVER_MSTATS_DIR)/us-yearly.csv
logstash-hmd: IMPORT_FILES=/Users/magician/$(SERVER_MSTATS_DIR)/stmf-weekly.csv
logstash-wpp: IMPORT_FILES=/Users/magician/$(SERVER_MSTATS_DIR)/un-wpp-yearly.csv
logstash-oecd: IMPORT_FILES=/Users/magician/$(SERVER_MSTATS_DIR)/oecd-infant-yearly.csv
logstash-un-monthly: IMPORT_FILES=/Users/magician/$(SERVER_MSTATS_DIR)/un-monthly-mortality.csv
logstash-confirmed: IMPORT_FILES=/Users/magician/$(SERVER_MSTATS_DIR)/jp-pop-cfm-legacy.csv /Users/magician/$(SERVER_MSTATS_DIR)/jp-dcause-cfm.csv /Users/magician/$(SERVER_MSTATS_DIR)/jp-yearly-cfm.csv
logstash-exdeaths-sample: IMPORT_FILES=/Users/magician/$(SERVER_MSTATS_DIR)/exdeaths-weekly-national.csv
logstash-exdeaths: IMPORT_FILES=/Users/magician/$(SERVER_MSTATS_DIR)/exdeaths-weekly.csv
logstash-ncc: IMPORT_FILES=/Users/magician/$(SERVER_MSTATS_DIR)/ncc-cancer-mortality.csv /Users/magician/$(SERVER_MSTATS_DIR)/mcij-cancer-incidence.csv /Users/magician/$(SERVER_MSTATS_DIR)/ncr-cancer-incidence.csv
logstash-covid-vaxx: IMPORT_FILES=/Users/magician/$(SERVER_MSTATS_DIR)/covid-vaxx-weekly.csv
logstash-japan-monthly: IMPORT_FILES=/Users/magician/$(SERVER_MSTATS_DIR)/jp-pop.csv /Users/magician/$(SERVER_MSTATS_DIR)/jp-dcause.csv
logstash-japan-weekly: IMPORT_FILES=/Users/magician/$(SERVER_MSTATS_DIR)/jp-dcause-weekly.csv
logstash-japan-yearly: IMPORT_FILES=/Users/magician/$(SERVER_MSTATS_DIR)/jp-yearly.csv
logstash-japan-mortality: logstash-japan-monthly logstash-japan-weekly logstash-japan-yearly logstash-confirmed
logstash-official logstash-hmd logstash-wpp logstash-oecd logstash-un-monthly logstash-confirmed logstash-exdeaths-sample logstash-exdeaths logstash-ncc logstash-covid-vaxx logstash-japan-monthly logstash-japan-weekly logstash-japan-yearly:
	@echo '[$@] $(YEARLY_INDEX)へ投入します。'; \
	 for file in $(IMPORT_FILES); do \
	   resolved=$$(ssh $(SERVER) "readlink -f '$$file'"); test -n "$$resolved" || { echo "cannot resolve $$file"; exit 1; }; \
	   run_id=$$(date +%s); started=$$SECONDS; \
	   echo "[$@] $${file:t}"; \
	   ssh -tt $(SERVER) "sudo systemctl stop logstash; sudo sh -c 'cred=/Users/magician/.config/mstats/espass.txt; export MSTATS_ES_USER=\$$(cut -d: -f1 \"\$$cred\"); export ES_PASSWORD=\$$(cut -d: -f2- \"\$$cred\"); export MSTATS_YEARLY_INDEX=$(YEARLY_INDEX); export MSTATS_IMPORT_PATH=$$resolved; exec $(LOGSTASH) --path.settings /etc/logstash --path.data /tmp/mstats-import-$$run_id -w 1 -f /Users/magician/$(SERVER_MSTATS_DIR)/mstats-import.conf'"; \
	   echo "[timing] $${file:t}: $$((SECONDS - started))s"; \
	 done

logstash-all:
	@started=$$SECONDS; \
	 for target in logstash-official logstash-hmd logstash-wpp logstash-oecd logstash-un-monthly logstash-confirmed logstash-exdeaths logstash-ncc logstash-covid-vaxx; do \
	   $(MAKE) --no-print-directory "$$target" YEARLY_INDEX="$(YEARLY_INDEX)"; \
	 done; \
	 echo "[timing] all Elasticsearch imports: $$((SECONDS - started))s"

switch-mstats-alias:
	@echo '[switch-mstats-alias] mstats aliasを$(YEARLY_INDEX)へatomicに切替えます。'; \
	 ssh $(SERVER) "sh /Users/magician/$(SERVER_MSTATS_DIR)/switch-mstats-alias.sh $(YEARLY_INDEX)"

upload:
	@pop_files=("$(DATA_DIR)"/jp-pop-<->-<->.csv(Nom)); pop=$$pop_files[1]; \
	 death_files=("$(DATA_DIR)"/jp-dcause-<->-<->.csv(Nom)); death=$$death_files[1]; \
	 weekly_files=("$(DATA_DIR)"/jp-dcause-weekly-<->-<->.csv(Nom)); weekly=$$weekly_files[1]; \
	 test -n "$$pop" -a -n "$$death" -a -n "$$weekly"; \
	 mkdir -p "$(STATE_DIR)"; log="$(STATE_DIR)/upload.log"; \
	 echo '[upload] 最新の人口・月次死因・週次死因CSVを$(SERVER)へ送ります。'; \
	 if ! { scp "$$pop" "$$death" "$$weekly" $(SERVER):$(SERVER_MSTATS_DIR)/data/ && ssh $(SERVER) "cd $(SERVER_MSTATS_DIR) && ln -sfn data/$${death:t} jp-dcause.csv && ln -sfn data/$${weekly:t} jp-dcause-weekly.csv && ln -sfn data/$${pop:t} jp-pop.csv"; } > "$$log" 2>&1; then cat "$$log"; exit 1; fi

logstash:
	@mkdir -p "$(STATE_DIR)"; log="$(STATE_DIR)/logstash.log"; \
	 echo '[logstash] $(SERVER)のmstats2026.confでCSVを投入します。'; \
	 if ! ssh -tt $(SERVER) "sudo systemctl stop logstash; sudo sh -c 'cred=/Users/magician/.config/mstats/espass.txt; export MSTATS_ES_USER=\$$(cut -d: -f1 \"\$$cred\"); export ES_PASSWORD=\$$(cut -d: -f2- \"\$$cred\"); exec $(LOGSTASH) --path.settings /etc/logstash -w 1 -r -f /Users/magician/$(SERVER_MSTATS_DIR)/mstats2026.conf'" > "$$log" 2>&1; then cat "$$log"; exit 1; fi

cod codtr:
	@echo '[$@] 手元の原CSVからCSVを生成し、必要時のみ投入します。Codexは起動しません。'
	@$(MAKE) --no-print-directory csv
	@if test -f "$(STATE_DIR)/csv-updated"; then \
	  $(MAKE) --no-print-directory upload logstash; \
	 fi
