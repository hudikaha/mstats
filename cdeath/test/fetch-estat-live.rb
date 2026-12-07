#!/usr/bin/env ruby
# frozen_string_literal: true
require_relative '../import/fetch-estat'

root = File.expand_path(ARGV.fetch(0))
Dir.mktmpdir('estat-live-', File.join(root, 'source/tmp')) do |work|
  FileUtils.mkdir_p(File.join(work, 'tmp'))
  %w[pop death].each do |kind|
    directory = kind == 'pop' ? 'popjp' : 'causejp'
    archive = File.join(root, 'source', directory)
    latest = Dir[File.join(archive, '*.csv')].map { |p| File.basename(p, '.csv') }.grep(/\A\d{4}-\d{2}\z/).max
    raise 'archive has no monthly source' unless latest
    previous = (Date.strptime(latest, '%Y-%m') << 1).strftime('%Y-%m')
    FileUtils.mkdir_p(File.join(work, directory))
    FileUtils.cp(File.join(archive, "#{previous}.csv"), File.join(work, directory))
    result = EstatFetch.run(kind, work)
    raise 'latest month was not fetched' unless result.fetch(:added).include?(latest)
    converter = File.expand_path("../import/#{kind == 'pop' ? 'jp-pop' : 'jp-dcause'}.rb", __dir__)
    fetched, first = Open3.capture2('ruby', converter, File.join(work, directory, "#{latest}.csv"))
    baseline, second = Open3.capture2('ruby', converter, File.join(archive, "#{latest}.csv"))
    raise 'source conversion failed' unless first.success? && second.success?
    raise 'fetched data differs from archived source' unless fetched == baseline
    puts "live-fetch=ok source=#{kind} month=#{latest} rows=#{fetched.lines.count - 1}"
  end
end
