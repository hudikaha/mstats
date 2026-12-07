#!/usr/bin/env ruby
# frozen_string_literal: true

require 'nokogiri'
require 'net/http'
require 'uri'
require 'date'
require 'json'
require 'fileutils'
require 'tmpdir'
require 'open3'
require 'time'
require 'csv'

module EstatFetch
  ORIGIN = 'https://www.e-stat.go.jp'
  URLS = {
    'pop' => "#{ORIGIN}/stat-search/files?page=1&layout=datalist&toukei=00200524&tstat=000000090001&cycle=1&tclass1=000001011678&cycle_facet=tclass1&tclass2val=0",
    'death' => "#{ORIGIN}/stat-search/files?page=1&layout=datalist&toukei=00450011&tstat=000001028897&cycle=1&tclass1=000001053058&tclass2=000001053060&tclass3val=0"
  }.freeze

  # 年月の公開一覧を正本とし、未公表とHTML形式変更を区別する。
  # Distinguish unpublished months from changed HTML using the official month tree.
  def self.months(html, kind)
    doc = Nokogiri::HTML(html)
    links = doc.css('a.stat-item_child[href]').filter_map do |a|
      uri = URI.join(ORIGIN, a['href'])
      params = URI.decode_www_form(uri.query.to_s).to_h
      next unless params['toukei'] == (kind == 'pop' ? '00200524' : '00450011')
      year = params['year'].to_s[/\A(\d{4})0\z/, 1]
      month = params['month'].to_s[/\d{2}\z/]
      next unless year && month && month.to_i.between?(1, 12)
      [format('%s-%02d', year, month.to_i), uri.to_s]
    end.to_h
    raise 'e-Stat month tree missing or unrecognized' if links.empty?
    links
  end

  # 表題・対象年月・形式が一意に一致したときだけdownload URLを採用する。
  # Accept a download only when title, reference month and format match uniquely.
  def self.table(html, kind, month)
    articles = Nokogiri::HTML(html).css('article.stat-dataset_list-item').select do |article|
      title = article.at_css('a.js-data')&.text.to_s.unicode_normalize(:nfkc).gsub(/\s+/, '')
      kind == 'pop' ? title.match?(/年齢\(5歳階級\).*男女別人口/) : title.match?(/保管第6表.*死亡数.*死因簡単分類/)
    end
    raise "expected one #{kind} table for #{month}, got #{articles.length}" unless articles.length == 1
    article = articles.first
    year, mon = month.split('-').map(&:to_i)
    text = article.text.unicode_normalize(:nfkc).gsub(/\s+/, '')
    raise 'reference month mismatch' unless text.include?("調査年月#{year}年#{mon}月")
    downloads = article.css('a[href*="file-download"]').map { |a| URI.join(ORIGIN, a['href']) }
    kinds = kind == 'pop' ? %w[1 4] : %w[1]
    uri = kinds.lazy.map { |k| downloads.find { |u| URI.decode_www_form(u.query.to_s).to_h['fileKind'] == k } }.find(&:itself)
    raise 'supported CSV/report workbook missing; review required' unless uri
    params = URI.decode_www_form(uri.query).to_h
    {url: uri.to_s, id: params.fetch('statInfId'), format: params['fileKind'] == '1' ? 'csv' : 'xlsx',
     released: text[/公開\(更新\)日(\d{4}-\d{2}-\d{2})/, 1]}
  end

  def self.get(url, redirects = 3)
    uri = URI(url)
    raise 'unexpected source host or scheme' unless uri.scheme == 'https' && uri.host == 'www.e-stat.go.jp'
    response = Net::HTTP.start(uri.host, uri.port, use_ssl: true, open_timeout: 30, read_timeout: 180) do |http|
      http.get(uri.request_uri, 'User-Agent' => 'mstats source updater (medicalfacts.info)')
    end
    if response.is_a?(Net::HTTPRedirection) && redirects.positive?
      return get(URI.join(url, response.fetch('location')).to_s, redirects - 1)
    end
    raise "e-Stat HTTP #{response.code}" unless response.is_a?(Net::HTTPSuccess)
    response.body
  end

  def self.run(kind, root)
    raise 'expected pop or death' unless URLS.key?(kind)
    directory = File.join(root, kind == 'pop' ? 'popjp' : 'causejp')
    existing = Dir[File.join(directory, '*.csv')].map { |p| File.basename(p, '.csv') }.grep(/\A\d{4}-\d{2}\z/).sort
    raise "source archive required: #{directory}" if existing.empty?
    first = Date.strptime(existing.first, '%Y-%m')
    last = Date.strptime(existing.last, '%Y-%m')
    expected = []
    (first..last).each { |date| expected << date.strftime('%Y-%m') if date.day == 1 }
    raise "source archive has missing months: #{directory}" unless existing == expected
    next_month = Date.strptime(existing.last, '%Y-%m') >> 1
    available = months(get(URLS.fetch(kind)), kind)
    added = []
    while (listing = available[next_month.strftime('%Y-%m')])
      month = next_month.strftime('%Y-%m')
      metadata = table(get(listing), kind, month)
      body = get(metadata.fetch(:url))
      raise 'empty or HTML source response' if body.empty? || body.lstrip.match?(/\A(?:<!doctype|<html)/i)
      Dir.mktmpdir('estat-', File.join(root, 'tmp')) do |work|
        csv = File.join(work, "#{month}.csv")
        if metadata[:format] == 'xlsx'
          raise 'not an XLSX workbook' unless body.start_with?('PK')
          book = File.join(work, "#{month}.xlsx")
          File.binwrite(book, body)
          profile = "file://#{work}/profile"
          output, status = Open3.capture2e('soffice', "-env:UserInstallation=#{profile}", '--headless', '--convert-to',
            'csv:Text - txt - csv (StarCalc):44,34,76,1,,0,false,true,true,false,false,-1', '--outdir', work, book)
          raise "Excel conversion failed: #{output.lines.last}" unless status.success?
          report = Dir[File.join(work, "#{month}-*.csv")].select { |p| File.basename(p).include?('表') }
          raise 'population report worksheet missing or ambiguous' unless report.length == 1
          FileUtils.cp(report.first, csv)
        else
          File.binwrite(csv, body)
        end
        converted = File.join(work, 'canonical.csv')
        converter = File.join(__dir__, kind == 'pop' ? 'jp-pop.rb' : 'jp-dcause.rb')
        raise 'source conversion failed' unless system('ruby', converter, csv, out: converted)
        raise 'converted source validation failed' unless system('ruby', File.join(__dir__, '../bin/validate-mstats-csv.rb'), '--require-src-url', converted)
        periods = CSV.foreach(converted, headers: true).map { |row| row['yearmonth'] }.uniq.sort
        requested = month.sub('-', 'm')
        raise 'downloaded data does not contain requested month' unless periods.include?(requested)
        raise 'death data contains another month' if kind == 'death' && periods != [requested]
        # 原資料と出典を保存してから、検査済みCSVをarchiveへ追加する。既存月は上書きしない。
        # Retain original and provenance before adding validated CSVs; never overwrite archived months.
        originals = File.join(root, 'originals', kind)
        FileUtils.mkdir_p(originals)
        File.binwrite(File.join(originals, "#{month}-#{metadata[:id]}.#{metadata[:format]}"), body)
        File.write(File.join(originals, "#{month}-#{metadata[:id]}.json"), JSON.pretty_generate(metadata.merge(month: month, retrieved_at: Time.now.utc.iso8601)))
        destination = File.join(directory, "#{month}.csv")
        raise 'destination already exists' if File.exist?(destination)
        FileUtils.cp(csv, destination)
      end
      added << month
      puts "#{kind}: added #{month}"
      next_month >>= 1
    end
    # 後続月だけ公開されている場合は、欠落を未公表として隠さない。
    # Treat later published months with a gap as an error rather than unpublished data.
    raise "publication gap before #{next_month.strftime('%Y-%m')}" if available.keys.any? { |m| m > next_month.strftime('%Y-%m') }
    {added: added, latest: (added.last || existing.last), next_unpublished: next_month.strftime('%Y-%m')}
  end
end

if $PROGRAM_NAME == __FILE__
  require 'time'
  abort 'usage: fetch-estat.rb pop|death DATA_ROOT' unless ARGV.length == 2
  begin
    puts JSON.generate(EstatFetch.run(ARGV[0], File.expand_path(ARGV[1])))
  rescue StandardError => e
    warn "e-Stat fetch failed: #{e.message}"
    exit 1
  end
end
