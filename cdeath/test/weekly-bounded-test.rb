require 'minitest/autorun'
require 'stringio'
require_relative '../import/jp-dcause-weekly'

class WeeklyBoundedTest < Minitest::Test
  def test_output_matches_full_memory_across_causes_sexes_and_leap_boundary
    deaths = {}
    populations = {}
    %w[both male female].each do |sex|
      (Date.new(2019, 1, 1)..Date.new(2020, 12, 1)).select { |date| date.day == 1 }.each do |date|
        period = date.strftime('%Ym%m')
        base = {loc: 'jpn', area: 'Japan', yearmonth: period, year: date.year,
                month: date.month, date: date.to_s, sex: sex, src_url: ['https://www.e-stat.go.jp/']}
        pop = base.merge(category: 'pop', type: 'cfm', dcode: '', rate: '', algo: '')
        OUTPUT_AGES.each { |age| pop[age] = 100_000 }
        pop[:id] = Mstats2026.record_id_for(pop)
        populations[pop[:id]] = pop
        %w[allcause 02100].each do |cause|
          row = base.merge(category: 'death', type: '', dcode: cause, rate: '', algo: '')
          OUTPUT_AGES.each { |age| row[age] = 10 + date.month * 3 + (cause == 'allcause' ? 4 : 0) }
          row[:id] = Mstats2026.record_id_for(row)
          deaths[row[:id]] = row
        end
      end
    end
    expected = StringIO.new
    records = build_weekly(deaths, populations)
    Mstats2026.output_weekly(records, expected)
    actual = StringIO.new
    count = output_weekly_bounded(deaths, populations, actual)
    assert_equal records.length, count
    assert_equal expected.string, actual.string
    assert_includes actual.string, '2020w'
  end
end
