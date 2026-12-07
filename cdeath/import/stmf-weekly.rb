#!/usr/bin/ruby
# coding: utf-8

require 'csv'
require 'date'
require 'tempfile'
require_relative 'mstats2026'

abort 'Usage: stmf-weekly.rb STMF.csv' unless ARGV.length == 1

CODE_REPLACEMENTS = {
  'DEUTNP' => 'DEU',
  'FRATNP' => 'FRA',
  'GBRTENW' => 'ENG',
  'GBR_NIR' => 'NIR',
  'GBR_SCO' => 'SCO',
  'NZL_NP' => 'NZL'
}.freeze

LOCATIONS = {
  'AUS' => 'Australia', 'AUT' => 'Austria', 'BEL' => 'Belgium',
  'BGR' => 'Bulgaria', 'CAN' => 'Canada', 'CHE' => 'Switzerland',
  'CHL' => 'Chile', 'CZE' => 'Czechia', 'DEU' => 'Germany',
  'DNK' => 'Denmark', 'ESP' => 'Spain', 'EST' => 'Estonia',
  'FIN' => 'Finland', 'FRA' => 'France', 'ENG' => 'England and Wales',
  'NIR' => 'Northern Ireland', 'SCO' => 'Scotland', 'GRC' => 'Greece',
  'HRV' => 'Croatia', 'HUN' => 'Hungary', 'ISL' => 'Iceland',
  'ISR' => 'Israel', 'ITA' => 'Italy', 'KOR' => 'Republic of Korea',
  'LTU' => 'Lithuania', 'LUX' => 'Luxembourg', 'LVA' => 'Latvia',
  'NLD' => 'Netherlands', 'NOR' => 'Norway', 'NZL' => 'New Zealand',
  'POL' => 'Poland', 'PRT' => 'Portugal', 'RUS' => 'Russia',
  'SVK' => 'Slovakia', 'SVN' => 'Slovenia', 'SWE' => 'Sweden',
  'TWN' => 'Taiwan', 'USA' => 'United States of America'
}.freeze

SEXES = { 'b' => 'both', 'm' => 'male', 'f' => 'female' }.freeze

AGE_COLUMNS = {
  age_all: %w[DTotal RTotal],
  age_00_14: %w[D0_14 R0_14],
  age_15_64: %w[D15_64 R15_64],
  age_65_74: %w[D65_74 R65_74],
  age_75_84: %w[D75_84 R75_84],
  age_85plus: %w[D85p R85p]
}.freeze

STMF_ASR_MEMBERS = {
  age_00_14: %w[age_00_04 age_05_09 age_10_14],
  age_15_64: %w[age_15_19 age_20_24 age_25_29 age_30_34 age_35_39
                age_40_44 age_45_49 age_50_54 age_55_59 age_60_64],
  age_65_74: %w[age_65_69 age_70_74],
  age_75_84: %w[age_75_79 age_80_84],
  age_85plus: %w[age_85_89 age_90_94 age_95_99 age_100plus]
}.freeze
STMF_ASR_WEIGHTS = STMF_ASR_MEMBERS.transform_values do |members|
  members.sum { |age| Mstats2026::WHO_WORLD_STANDARD.fetch(age) }
end.freeze

# STMFの欠測記号を保持して数値だけを変換する。
# Preserve STMF missing markers and convert only numeric values.
def stmf_number(value)
  return nil if value.nil? || value.empty? || value == '.'

  Float(value)
rescue ArgumentError
  nil
end

text = File.read(ARGV.first).gsub(/\r\n?/, "\n").
       lines.reject { |line| line.start_with?('#') || line.strip.empty? }.join
source_rows = CSV.parse(text, headers: true, row_sep: :auto)

# 国別定義による非ISOの第53週を検出する。
# Detect country-specific week 53 records that are outside the ISO calendar.
extra_week_years = source_rows.each_with_object(Hash.new { |hash, key| hash[key] = [] }) do |source, years|
  next unless source['Week'].to_i == 53

  Date.commercial(source['Year'].to_i, 53, 7)
rescue ArgumentError
  code = CODE_REPLACEMENTS.fetch(source['CountryCode'], source['CountryCode'])
  years[code] << source['Year'].to_i
end
extra_week_years.each_value(&:uniq!)

# ISO週を基本に、国別の追加週があれば後続日付を連続させる。
# Use ISO weeks while keeping dates continuous after country-specific extra weeks.
def week_date(code, year, week, extra_week_years)
  prior_extra_weeks = extra_week_years.fetch(code, []).count { |extra_year| extra_year < year }
  Date.commercial(year, week, 7) + prior_extra_weeks * 7
rescue ArgumentError
  raise unless week == 53 && extra_week_years.fetch(code, []).include?(year)

  Date.commercial(year, 52, 7) + (prior_extra_weeks + 1) * 7
end

# 国単位で出力をdiskへ退避し、全canonical recordの同時保持を避ける。
# Spool one country at a time without retaining all canonical records.
Tempfile.create(['mstats-stmf-', '.csv']) do |spool|
  countries = source_rows.group_by do |row|
    CODE_REPLACEMENTS.fetch(row['CountryCode'], row['CountryCode']).downcase
  end
  source_rows = nil
  text = nil
  GC.start
  countries.each_value do |sources|
    rows = {}
    sources.each do |source|
      original_code = source['CountryCode']
      canonical_code = CODE_REPLACEMENTS.fetch(original_code, original_code)
      loc = canonical_code.downcase
      year = source['Year'].to_i
      week = source['Week'].to_i
      date = week_date(canonical_code, year, week, extra_week_years)
      iso_year = date.cwyear
      iso_week = date.cweek
      period = format('%04dw%02d', iso_year, iso_week)
      sex = SEXES[source['Sex']]
      next unless sex

      ['', 'crude'].each_with_index do |rate, column_index|
        id = Mstats2026.record_id(loc: loc, period: period,
                                  category: 'death', rate: rate, dcode: 'allcause',
                                  type: 'stmf', sex: sex)
        row = {
          id: id,
          loc: loc,
          area: LOCATIONS.fetch(canonical_code, canonical_code),
          yearweek: period,
          category: 'death',
          rate: rate,
          dcode: 'allcause',
          dname: 'All causes',
          algo: '',
          type: 'stmf',
          src_url: [Mstats2026::HMD_STMF_URL],
          date: date.to_s,
          year: iso_year,
          week: iso_week,
          sex: sex
        }
        AGE_COLUMNS.each do |age, columns|
          value = stmf_number(source[columns[column_index]])
          row[age] = rate == 'crude' && value ? (value * 100_000).round(2) : value&.round(2)
        end
        rows[id] = row
      end

      crude_id = Mstats2026.record_id(loc: loc, period: period,
                                       category: 'death', rate: 'crude', dcode: 'allcause',
                                       type: 'stmf', sex: sex)
      crude = rows.fetch(crude_id)
      next unless STMF_ASR_WEIGHTS.keys.all? { |age| crude[age] }

      asr_id = Mstats2026.record_id(loc: loc, period: period,
                                    category: 'death', rate: 'asr', dcode: 'allcause',
                                    algo: 'whostd', type: 'stmf', sex: sex)
      asr = crude.slice(:loc, :area, :yearweek, :category, :dcode, :dname, :dnamej,
                        :src_url, :date, :year, :week, :sex).merge(
                          id: asr_id, rate: 'asr', algo: 'whostd', type: 'stmf'
                        )
      asr[:age_all] = (STMF_ASR_WEIGHTS.sum { |age, weight| crude.fetch(age) * weight } /
                        STMF_ASR_WEIGHTS.values.sum).round(2)
      rows[asr_id] = asr
    end
    Mstats2026.output_fields(rows, Mstats2026::WEEKLY_FIELDS, spool, header: false)
    rows = nil
    GC.start
    if RUBY_PLATFORM.include?('linux')
      spool.flush
      spool.fsync
      spool.advise(:dontneed)
    end
  end
  spool.flush
  $stdout.write(CSV.generate_line(Mstats2026::WEEKLY_FIELDS))
  # 元の全件ID順を、memory量を制限した外部sortで再現する。
  # Restore the original full ID order with a memory-limited external sort.
  IO.popen([{'LC_ALL' => 'C'}, *Mstats2026.sort_command(spool.path)], 'r') do |sorted|
    IO.copy_stream(sorted, $stdout)
  end
  abort 'STMF external sort failed' unless $?.success?
end
