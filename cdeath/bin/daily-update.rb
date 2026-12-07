#!/usr/bin/env ruby
# frozen_string_literal: true
require 'json'
require 'fileutils'
require 'time'

$stdout.sync = true
root = File.expand_path(ARGV.fetch(0))
FileUtils.mkdir_p(File.join(root, 'state'))
File.open(File.join(root, 'state/daily.lock'), File::RDWR | File::CREAT, 0o600) do |lock|
  exit 0 unless lock.flock(File::LOCK_EX | File::LOCK_NB)
  begin
    publisher = File.join(__dir__, 'publish-csv.rb')
    # 開始日以降は同じindexを使い続け、CSV完成後に直ちに差分反映する。
    # Reuse the fixed index from the start date and publish as soon as CSVs complete.
    raise 'alias activation failed' unless system('ruby', publisher, 'activate', root)
    raise 'source fetching/conversion failed' unless system('ruby', File.join(__dir__, 'auto-fetch.rb'), root)
    raise 'CSV publication failed' unless system('ruby', publisher, 'run', root)
    status = {status: 'complete', completed_at: Time.now.iso8601}
  rescue StandardError => error
    status = {status: 'failed', completed_at: Time.now.iso8601, error: error.message}
  end
  File.write(File.join(root, 'state/daily-status.json'), JSON.pretty_generate(status) + "\n")
  puts JSON.generate(status)
  exit(status[:status] == 'complete' ? 0 : 1)
end
