require 'minitest/autorun'
require 'tmpdir'
require 'open3'
require 'rbconfig'
require_relative '../import/mstats2026'

class ValidatorSortTest < Minitest::Test
  def test_failed_sort_cannot_report_successful_validation
    Dir.mktmpdir do |work|
      File.symlink('/usr/bin/false', File.join(work, 'sort'))
      row = {loc: 'jpn', category: 'death', dcode: 'allcause', sex: 'both', year: 2025,
             date: '2025-01-01', age_all: 123, src_url: ['https://www.e-stat.go.jp/']}
      row[:id] = Mstats2026.record_id_for(row)
      path = File.join(work, 'input.csv')
      File.open(path, 'w') { |io| Mstats2026.output_yearly({row[:id] => row}, io) }
      output, status = Open3.capture2e({'PATH' => work}, RbConfig.ruby,
        File.expand_path('../bin/validate-mstats-csv.rb', __dir__), '--require-src-url', path)
      refute status.success?
      assert_includes output, 'ID validation sort failed'
      refute_includes output, 'validation=ok'
    end
  end
end
