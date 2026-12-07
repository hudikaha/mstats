# 新サーバでの統計データ自動取得

[English](AUTO_FETCH.md) | 日本語

## 対象と実行方法

新サーバ`153.127.51.230`の`/home/magician/mstats/`で、HMD STMFと日本の月次人口・死因を
取得・変換する。旧サーバには設定しない。systemdの`mstats-fetch.timer`は毎日日本時間
05:15を基準に最大10分ずらして実行し、停止中に予定時刻を過ぎた場合は起動後に実行する。

`mstats-fetch.service`はmagicianとして動作し、同じlockで手動実行との重複を防ぐ。
既存Web・Elasticsearch・cache worker・他の定期処理を停止しない。
service全体のメモリ上限は1 GiB、swap使用なし、CPUは1 core相当。
上限超過ではserviceを停止し、`ExecStopPost`で失敗理由を状態fileへ残す。

1. e-Statの月次一覧から次の月が公表されているか確認する。
2. 人口は「年齢(5歳階級)、男女別人口」、死因は「保管第6表」を一意に選ぶ。
   対象年月・形式も確認し、CSVまたは人口の閲覧用Excelを取得する。
3. 原資料と出典JSONを保存する。Excelは独立したLibreOffice profileでCSVへ変換し、
   既存converterとvalidatorを通った月だけarchiveに追加する。既存月は上書きしない。
4. HMDへログインしてpooled CSVを取得する。同一hashなら重複downloadを削除する。
5. sourceのhashが変わったときだけ累積CSVを再生成する。日本は`monthly-csv`、
   `confirmed-csv`、`jp-yearly-csv`、`jp-infant-yearly-csv`の順、HMDは`stmf-csv`を使う。
   途中失敗では成功hashを更新しないため、次回も変換を再試行する。

取得・変換したCSVの公開には、[日付付きindexへの投入と検証、alias切替](DATA_UPDATE_ja.md)を使う。
このtimerの処理はCSV準備までであり、公開aliasは切り替えない。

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
| `state/ready.json` | 直近で変換した系列と最新CSV一覧。公開済みを意味しない |
| `logs/auto-fetch.log` | 認証値を含めない取得・変換log |
| `tmp/` | 実disk上の作業領域。RAM上の`/tmp`は累積CSVの作成に使わない |

ローカルのstage済みcodeと外部sourceを、新サーバへ初回配置する:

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

`server-fetch-deploy`は現在のGit indexをarchiveにするため、配備する変更を先にstageする。
sourceのseedは既存server fileを上書きしない。credentialはGit外の
`~/.config/mstats/hmdpass.txt`からSSH経由で送り、server側もmagician所有・0600で置く。
通常実行にCodex、OpenAI API、e-Stat API keyは不要。依存はRuby、Nokogiri、zsh、LibreOffice Calc。
macOS固有の日付演算をRubyへ置換し、LibreOffice起動方法はOSで切り替える。

server上で強制再生成する場合:

```sh
ruby /home/magician/mstats/repo/cdeath/bin/auto-fetch.rb /home/magician/mstats --rebuild
```

timerを止める場合は`sudo systemctl disable --now mstats-fetch.timer`。
これは既に実行中のserviceを停止しない。実行も中断する場合は別途
`sudo systemctl stop mstats-fetch.service`を使い、状態を確認する。
`server-fetch-run`は非同期で起動要求を返すため、完了は`server-fetch-status`で確認する。
converterやMakefileを変更した配備後は、sourceが同じでも`--rebuild`で再生成・検証する。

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

## 配備検証

2026-12-07: 新serverで人口2026-11のExcelと死因2026-07のCSVを実際に自動取得し、
既存converter・validatorを通過した。変換後の9人口record・420死因recordを、今回公開した
原資料からの変換結果との一致を確認した。HMDも新serverで認証し137,220行の取得に成功した。
全sourceのLinux再生成は17:25:04～17:44:10に完了し、serviceはexit 0、statusはready。
9系列2,598,643件のhashが、公開済みCSVとすべて一致した。日次timerも有効化済み。
17:46:29～17:47:38の再実行もexit 0・unchangedで、再生成はなかった。
投入用CSVとHMD原資料の計34fileの名前・size・mtimeがすべて不変だった。
次回の定期実行は2026-12-08 05:15～05:25 JST。公開APIの3,873,138件と代表3recordも再確認した。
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
