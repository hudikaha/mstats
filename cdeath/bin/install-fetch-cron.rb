#!/usr/bin/env ruby
# frozen_string_literal: true
require 'open3'
require 'fileutils'
require 'time'
require 'json'
require 'etc'

root = File.expand_path(ARGV.fetch(0))
abort 'documented server path required' unless root == '/home/magician/mstats'
abort 'run as magician, not root' unless Etc.getpwuid(Process.uid).name == 'magician'
old, status = Open3.capture2('crontab', '-l')
abort 'cannot read existing crontab' unless status.success?
index = JSON.parse(File.read(File.join(root, 'state/update-config.json'))).fetch('index')
abort 'invalid index' unless index.match?(/\Amstats\d{8}\z/)
backup = File.join(root, 'logs', "crontab-before-#{Time.now.strftime('%Y%m%d-%H%M%S-%6N')}.txt")
File.open(backup, File::WRONLY | File::CREAT | File::EXCL, 0o600) { |file| file.write(old) }
start_marker = '# BEGIN mstats automatic update'
end_marker = '# END mstats automatic update'
abort 'incomplete managed cron block' unless old.scan(/^#{Regexp.escape(start_marker)}$/).length == old.scan(/^#{Regexp.escape(end_marker)}$/).length
# 他の定期処理を残し、このblockだけを置換して重複登録を防ぐ。
# Preserve other jobs and replace only this marked block to avoid duplicates.
body = old.gsub(/^#{Regexp.escape(start_marker)}\n.*?^#{Regexp.escape(end_marker)}\n?/m, '').rstrip
block = <<~CRON
  #{start_marker}
  # HMD/e-Stat fetch -> CSV -> #{index} (05:15 JST); service keeps memory/CPU limits
  # runner: /home/magician/mstats/repo/cdeath/bin/daily-update.rb
  15 5 * * * /usr/bin/sudo -n /usr/bin/systemctl start mstats-fetch.service >> /home/magician/mstats/logs/cron.log 2>&1
  #{end_marker}
CRON
updated = body + "\n" + block
_, error, result = Open3.capture3('crontab', '-', stdin_data: updated)
abort "crontab installation failed: #{error}" unless result.success?
puts "installed magician cron; backup=#{backup}"
