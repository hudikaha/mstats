require 'minitest/autorun'
require_relative '../import/fetch-estat'

class FetchEstatTest < Minitest::Test
  def article(title, formats, reference = '2026年11月')
    links = formats.map { |f| %(<a href="/stat-search/file-download?statInfId=000040526812&amp;fileKind=#{f}">file</a>) }.join
    %(<article class="stat-dataset_list-item"><a class="js-data">#{title}</a><div>調査年月 #{reference}</div><div>公開（更新）日 2026-11-20</div>#{links}</article>)
  end

  def test_population_report_selection_excludes_other_tables
    html = article('年齢(5歳階級)、男女別人口', [0, 4]) + article('都道府県別人口', [4])
    result = EstatFetch.table(html, 'pop', '2026-11')
    assert_equal 'xlsx', result[:format]
    assert_equal '2026-11-20', result[:released]
    assert_includes result[:url], 'fileKind=4'
  end

  def test_death_selection_normalizes_fullwidth_six
    html = article('（保管第６表）死亡数，死因（死因簡単分類）・性・年齢', [1])
    assert_equal 'csv', EstatFetch.table(html, 'death', '2026-11')[:format]
  end

  def test_wrong_month_and_ambiguous_tables_fail
    html = article('年齢(5歳階級)、男女別人口', [1])
    assert_raises(RuntimeError) { EstatFetch.table(html, 'pop', '2026-12') }
    assert_raises(RuntimeError) { EstatFetch.table(html * 2, 'pop', '2026-11') }
    assert_raises(RuntimeError) { EstatFetch.table(article('年齢(5歳階級)、男女別人口', [0]), 'pop', '2026-11') }
  end

  def test_month_tree_requires_matching_statistics
    html = '<a class="stat-item_child" href="/stat-search/files?toukei=00200524&amp;year=20260&amp;month=24101211">11月</a>'
    assert_equal ['2026-11'], EstatFetch.months(html, 'pop').keys
    assert_raises(RuntimeError) { EstatFetch.months(html, 'death') }
    assert_raises(RuntimeError) { EstatFetch.months('<html>maintenance</html>', 'pop') }
  end
end
