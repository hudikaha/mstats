# 新サーバでの統計データ自動取得

[English](AUTO_FETCH.md) | 日本語

## 現在の起動・更新方法（2026-12-07変更）

新サーバ`153.127.51.230`のmagicianのcrontabで、毎日JST **05:15**に実行する。
予定はcrontabへ一本化し、`mstats-fetch.timer`は無効化した。cronのcommentには対象indexと
`daily-update.rb`のpathを記載する。実行だけは`mstats-fetch.service`を使い、service全体の
1 GiB上限、swapなし、CPU 1 core相当、Nice 10、2時間timeoutを維持する。

```cron
# BEGIN mstats automatic update
# HMD/e-Stat fetch -> CSV -> mstats20261208 (05:15 JST); service keeps memory/CPU limits
# runner: /home/magician/mstats/repo/cdeath/bin/daily-update.rb
15 5 * * * /usr/bin/sudo -n /usr/bin/systemctl start mstats-fetch.service >> /home/magician/mstats/logs/cron.log 2>&1
# END mstats automatic update
```

`mstats20261207`の3,873,138件を、初回だけ`mstats20261208`へコピーした。
12月7日の公開aliasはまだ`mstats20261207`。12月8日の初回実行で`mstats` aliasをコピー先へ
切り替え、以後は**同じ`mstats20261208`へ修正・追記**する。日付ごとのindex作成はしない。
旧`mstats20261207`は保持する。

1. 開始日以降、公開aliasが設定したindexを指すことを確認する。開始日前は切り替えない。
2. e-Statの年月一覧から新しい連続月を探し、人口の年齢5歳階級・男女別表と死因の保管第6表を選ぶ。
   表題・対象年月・形式が一意に一致した場合だけCSVまたは閲覧用Excelを取得し、原資料と出典を保存する。
3. HMDへ保存済みcredentialでログインし、pooled CSVを取得する。同一hashの重複原資料は残さない。
4. source変更時だけ既存converterとvalidatorで日時付きCSVを生成する。日本は`monthly-csv`、
   `confirmed-csv`、`jp-yearly-csv`、`jp-infant-yearly-csv`の順、HMDは`stmf-csv`。
5. CSV完成後、同じ実行内で前回反映済みCSVとhash比較する。変わったCSVだけを読み、ESと値が異なる
   document・新しいIDだけをbulk indexする。同じIDは完全documentで置き換える。
   前回CSVから撤回されたIDだけを削除するが、別の現行CSVへ移ったIDは保持する。
6. 書込みの読戻し・追加／削除を考慮した総件数を検査し、ESからmenu catalogを再生成・atomic配備する。
   途中失敗は未完了のまま残し、次回同じindexで再試行する。承認待ちやCodex起動は入れない。

CSVのhashが同じならES documentの書込みは0件。CSVの表記だけ変わり値が同じ場合もdataは書き直さない。
前回反映済みCSVは、撤回IDの判定に使うため削除しない。
実際にdataが変わった成功実行は`logs/index-updates.jsonl`へ行数と時刻を記録し、更新頻度を確認できる。

## 配置と再実行

| path（`/home/magician/mstats/`以下） | 内容 |
|---|---|
| `repo/` | Gitのstage済みtreeから配備したcode。`DEPLOYED_TREE`にtree hashを記録。Git履歴や非公開文書は含めない |
| `source/popjp`、`source/causejp` | 月次原CSV・検査済み変換CSVのarchive |
| `source/originals/pop`、`source/originals/death` | 自動取得した原資料・出典JSON |
| `source/stmf` | HMDの原CSVと現行`stmf.csv` |
| `source/causejp-cfm`等 | 既存確定値・旧人口・改定人口・乳児等の変換元 |
| `data/` | 日時付きの投入用CSV |
| `state/fetch-status.json` | 最終実行。`running`、`unchanged`、`ready`、`failed` |
| `state/converted-sources.json` | 最後に変換成功したsourceのhash |
| `state/ready.json` | 検証済みCSV一覧。反映後はpublication=appliedとindexを記録 |
| `state/update-config.json` | 固定index、開始日、コピー元。Git外の運用設定 |
| `state/published-csv.json` | 各CSVの前回反映path・hash、catalog再生成待ち |
| `state/publish-status.json`、`state/daily-status.json` | 反映結果とジョブ全体の結果 |
| `logs/index-updates.jsonl` | data変更があった成功実行の履歴 |
| `logs/auto-fetch.log` | 認証値を含めない取得・変換log |
| `tmp/` | 実disk上の作業領域。RAM上の`/tmp`は累積CSVの作成に使わない |

既存の検証済み`ready.json`を基点にした今回の設定手順（コピー・seedは初回のみ）:

```sh
make -C cdeath test-publish-csv
git add cdeath docs
make -C cdeath server-fetch-deploy
# 以下2段は初期設定だけ。今回すでに完了しているため再実行しない。
make -C cdeath server-update-prepare UPDATE_INDEX=mstats20261208
make -C cdeath server-publish-seed PUBLISH_INDEX=mstats20261208 PUBLISH_START=2026-12-08
make -C cdeath server-fetch-enable
make -C cdeath server-fetch-run
make -C cdeath server-fetch-status
```

`server-fetch-deploy`は現在のGit indexをarchiveにするため、配備する変更を先にstageする。
sourceのseedは既存server fileを上書きしない。credentialはGit外の
`~/.config/mstats/hmdpass.txt`からSSH経由で送り、server側もmagician所有・0600で置く。
通常実行にCodex、OpenAI API、e-Stat API keyは不要。依存はRuby、Nokogiri、zsh、LibreOffice Calc。
macOS固有の日付演算をRubyへ置換し、LibreOffice起動方法はOSで切り替える。

server上で強制再生成する場合:

```sh
ruby /home/magician/mstats/repo/cdeath/bin/auto-fetch.rb /home/magician/mstats --rebuild
```

定期実行を止めるときは`crontab -e`でmstatsのBEGIN～END blockだけを外す。
実行中も止める場合は`sudo systemctl stop mstats-fetch.service`を使う。
`server-fetch-run`は非同期起動、`server-fetch-status`はcrontab・取得結果・反映結果を表示する。
converter変更後は`--rebuild`で再生成・検証し、`publish-csv.rb run /home/magician/mstats`で反映する。
単体の`auto-fetch.rb`は取得・変換だけで、cronの`daily-update.rb`が自動反映を続けて行う。

## cron・差分更新の検証（2026-12-07）

- コピーtaskは3,873,138件を作成し、conflict・failureは0件。今日の公開aliasは変更していない。
- 明日用の非公開コピーでテスト用1件を追加・修正・撤回し、各段の読戻しと総件数を確認。
  テストIDは撤去済みで、コピーの件数は3,873,138件へ戻った。
- 9 CSVから27 recordを読み、コピー内のdocumentと正規化結果が一致。翌日条件の読取り専用検査も
  `changed_files=[]`。単体検査は開始日guard、同じindexの継続利用、無変更時の書込み0、CSV間のID移動を含む。
- ES経由でcatalogを再生成する処理は、別cache directoryで239地域・58,212系列を生成して正常終了した。
- cronで使うserviceを今日手動実行し、19:37:19に正常終了。取得はunchanged、公開反映は
  `not_started`（開始日は12月8日）となった。元の他のcron設定は保持し、変更前crontabは
  serverの`logs/crontab-before-*.txt`へ0600で保存した。
- 再現target: `test-publish-csv`、`server-publish-test-live`（コピーが非公開の間のみ）、
  `server-publish-check`、`server-publish-catalog-check`。運用設定は`state/update-config.json`。

## AI・人の入力が必要になる条件

| 条件 | AI起動 | 人の認証・確認 |
|---|---|---|
| HMD通常更新 | 不要 | 不要。保存済みaccountで自動認証 |
| 日本月次人口・死因の新しい月 | 不要 | 不要。e-Statの公開fileを使用 |
| HMDのpassword失効・利用規約再同意・追加認証 | 自動では起動しない | 必要。account側の対応後に秘密設定を更新 |
| 対象表の消失・重複・形式変更、月抜け | 自動では起動しない | logを確認し、表の意味とparser修正を検査。AIによる調査は可能 |
| 年次確定数・乳児／周産期の新しい年 | 通常実行の対象外 | 年次表とstatInfIdを確認し、converter・Makefileの対象年と出典対応、原資料を更新 |
| 国勢調査による人口の遡及改定、既存月の訂正 | 通常実行の対象外 | 改定対象と優先順を確認し、検査済み入力CSVを用意して`--rebuild` |

年次・遡及改定・既存月訂正の自動探索は未実装で、日次処理はそれらを確認済みとは報告しない。
既存月の単なる再downloadで改定値を自動上書きしない。確認して追加した確定値・改定値は、
次のhash比較または`--rebuild`で累積CSVへ反映する。人口の改定ExcelはCSVへ変換・検査して
`source/popjp-revised`へ配置する。Excelだけの追加では変換済み入力CSVは更新されない。

## 初期の取得・変換検証（後にtimerからcronへ変更）

2026-12-07: 新serverで人口2026-11のExcelと死因2026-07のCSVを実際に自動取得し、
既存converter・validatorを通過した。変換後の9人口record・420死因recordを、今回公開した
原資料からの変換結果との一致を確認した。HMDも新serverで認証し137,220行の取得に成功した。
全sourceのLinux再生成は17:25:04～17:44:10に完了し、serviceはexit 0、statusはready。
9系列2,598,643件のhashが、公開済みCSVとすべて一致した。この時点では日次timerを有効化していた。
17:46:29～17:47:38の再実行もexit 0・unchangedで、再生成はなかった。
投入用CSVとHMD原資料の計34fileの名前・size・mtimeがすべて不変だった。
初期timer設定は翌日05:15～05:25 JSTだった（後で上記cronへ切替）。公開APIの3,873,138件と代表3recordも再確認した。
完成した公開統計CSVは0644へ揃え、`server-fetch-check-readable`で実際のLogstash imageの
UID 1000から9fileのheaderを読めることも確認した。検査containerはnetwork無効・read-only mountで、
投入処理は起動しない。credentialは引き続き0600、state・logはserviceのumaskで保護する。
記録はserverの`state/fetch-initial-20261207.json`、`state/ready-initial-20261207.json`、
`state/repeat-check-20261207.json`、`logs/auto-fetch.log`。全9系列のhash照合logは
ローカル`cdeath/tmp/make/server-fetch-baseline-20261207.log`にも保存した。

初回の全期間再生成はメモリ不足となり、2026-12-07 17:01のkernel logに当該RubyのOOM killを
記録した。途中でSSH・公開APIが応答しなくなったが、復旧後に公開APIの3,873,138件と既存
ES containerの継続稼働を確認した。初回にはメモリ上限がなく、定期timerはまだ未登録だった。
再発を防ぐため上記cgroup制限を追加した。

週次生成は死因・性別ごとに計算してdiskへ書き、64 MiB上限の外部sortで従来のID順へ戻す。
CSV読込みも全fileを二重保持しない逐次処理へ変更した。従来との小規模比較検査に加え、
`make -C cdeath check-weekly-bounded`で既存週次1,897,432件とのバイト単位の一致を確認した。
validatorの外部sortも64 MiBに制限する。

その後、service内の1 GiB上限による停止も確認した。公開APIは応答を維持していた。
serverの`/tmp`はtmpfsで、退避CSVもRAMを消費していたため、`TMPDIR`を実disk上の
`/home/magician/mstats/tmp`へ固定した。停止済み2処理が残した約571 MiBのtmpfs fileを撤去した。
Linuxでは保存済みspoolのcacheも解放する。自動処理では中間週次を重複生成せず、
`monthly-csv`で月次を作ってから`confirmed-csv`で確定値優先の週次を一度だけ生成する。
Linux版LibreOfficeが旧人口Excelの数値へ残す末尾空白もconverterで正規化した。

HMDも国単位の出力と外部sortへ変更し、全411,660件が既存CSVとバイト単位で一致した。
ローカル実測の最大RSSは日本週次約819 MiB、HMD約632 MiB。
再検証には`check-weekly-bounded`、`check-stmf-bounded`、`server-fetch-test-live`、
`server-fetch-verify-baseline`を使う。最後のtargetは今回公開済みの9系列のhashと比較する
2026-12-07専用検査で、新しいsource公表後の通常処理へ組み込まない。

## 既存mortyear cache cronの調査（2026-12-07）

データ取得・投入とは別の、毎分のsimulation cache workerである。今回この行は変更していない。
cronの実起動を19:40～19:42にも確認した。調査時点のqueueは0、完成cacheは14fileで最終生成は9月17日。
ただし、うち11fileは現行のv3形式で、内容を調査する前のatimeに今日19:21の参照記録があった。
したがって、直近の新規計算は見られないがcache機能まで不要になったとは判断できない。
現在は旧`mortyear.rb`（v2のkey生成code）が呼ばれ、正式`morttr.rb`はv3のkeyを生成する。
queueはkeyを含む自己完結形式なので、この差だけでworkerが全く動かないとは断定しない。
維持する場合は現行workerへの統一を検討する。browser計算によるfallbackも残っている。
