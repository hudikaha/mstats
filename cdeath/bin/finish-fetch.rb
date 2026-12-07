#!/usr/bin/env ruby
# frozen_string_literal: true
require 'json'
require 'time'

# systemdによるkillでも実行中のまま残さず、終了理由を記録する。
# Record systemd termination reasons even when the main process was killed.
path = File.join(File.expand_path(ARGV.fetch(0)), 'state/fetch-status.json')
if File.file?(path)
  status = JSON.parse(File.read(path))
  result = ENV.fetch('SERVICE_RESULT', 'interrupted')
  if result != 'success'
    if status['status'] == 'running'
      status.merge!('status' => 'failed', 'completed_at' => Time.now.iso8601,
                    'failure' => "systemd: #{result}")
    end
    status['systemd_result'] = result
    File.write("#{path}.tmp", JSON.pretty_generate(status) + "\n")
    File.rename("#{path}.tmp", path)
  end
end
