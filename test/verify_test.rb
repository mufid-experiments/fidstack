# Runs skills/heroku-create/scripts/verify.rb against a fake heroku CLI and a local HTTP server.
#
#   ruby test/verify_test.rb                               # verify.rb on the current Ruby
#   SCRIPT_RUBY=/usr/bin/ruby ruby test/verify_test.rb     # verify.rb on macOS system Ruby 2.6

require "minitest/autorun"
require "fileutils"
require "json"
require "open3"
require "rbconfig"
require "socket"
require "tmpdir"

VERIFY = File.expand_path("../skills/heroku-create/scripts/verify.rb", __dir__)
SCRIPT_RUBY = ENV.fetch("SCRIPT_RUBY", RbConfig.ruby)
# Unset rvm and Bundler gem paths, so another Ruby does not load this Ruby's gems.
CLEAN_ENV = { "GEM_HOME" => nil, "GEM_PATH" => nil, "RUBYLIB" => nil, "RUBYOPT" => nil }.freeze
SHA = "1a2b3c4d5e6f7a8b9c0d1e2f3a4b5c6d7e8f9a0b".freeze

# Replays responses.json: { "ps": [{ "stdout": "...", "exit": 0 }, ...] }.
# Call n gets entry n, and the last entry repeats.
FAKE_HEROKU = <<-'RUBY'.freeze
#!/usr/bin/env ruby
require "json"
dir = ENV.fetch("FAKE_HEROKU_DIR")
command = ARGV.first
entries = JSON.parse(File.read(File.join(dir, "responses.json"))).fetch(command) { abort "fake heroku: no response for #{command}" }
counter = File.join(dir, ".calls-#{command.tr(':', '_')}")
calls = File.exist?(counter) ? File.read(counter).to_i : 0
File.write(counter, (calls + 1).to_s)
entry = entries[[calls, entries.size - 1].min]
$stdout.print entry.fetch("stdout", "")
$stderr.print entry.fetch("stderr", "")
$stdout.flush
sleep entry["sleep"] if entry["sleep"]
exit entry.fetch("exit", 0)
RUBY

class FakeSite
  attr_reader :port

  def initialize(responses)
    @responses = responses
    @server = TCPServer.new("127.0.0.1", 0)
    @port = @server.addr[1]
    @thread = Thread.new { serve }
  end

  def stop
    @thread.kill
    @server.close
  end

  private

  def serve
    calls = 0
    loop do
      client = @server.accept
      nil while (line = client.gets) && line != "\r\n"
      status, body, headers = @responses[[calls, @responses.size - 1].min]
      calls += 1
      extra = (headers || {}).map { |key, value| "#{key}: #{value}\r\n" }.join
      client.write("HTTP/1.1 #{status} X\r\nContent-Length: #{body.bytesize}\r\n#{extra}Connection: close\r\n\r\n#{body}")
      client.close
    end
  end
end

class VerifyTest < Minitest::Test
  RELEASE_AT = "2026-12-07T10:00:00Z".freeze

  def setup
    @dir = Dir.mktmpdir
    File.write(File.join(@dir, "heroku"), FAKE_HEROKU)
    FileUtils.chmod(0o755, File.join(@dir, "heroku"))
  end

  def teardown
    @site.stop if @site
    FileUtils.rm_rf(@dir)
  end

  def test_healthy_app_is_live
    out, status = verify
    assert_equal 0, status, out
    assert_match(/^PASS\s+release\s+v3 succeeded/, out)
    assert_match(/^PASS\s+commit\s+v3 runs 1a2b3c4/, out)
    assert_match(/^PASS\s+dynos\s+web\.1 up/, out)
    assert_match(%r{^PASS\s+http\s+GET http://127\.0\.0\.1:\d+/up -> 200}, out)
    assert_match(/^PASS\s+logs/, out)
    assert_match(/^RESULT: live$/, out)
  end

  def test_failed_release_phase_fails
    out, status = verify(releases: [release(3, "failed", "Deploy 1a2b3c4")])
    assert_equal 1, status, out
    assert_match(/^FAIL\s+release\s+v3 failed .*heroku releases:output 3/, out)
  end

  def test_pending_release_is_polled_until_it_succeeds
    out, status = verify(releases: [release(3, "pending", "Deploy 1a2b3c4")], then_releases: [release(3, "succeeded", "Deploy 1a2b3c4")])
    assert_equal 0, status, out
  end

  def test_release_stuck_pending_fails_at_timeout
    out, status = verify(releases: [release(3, "pending", "Deploy 1a2b3c4")])
    assert_equal 1, status, out
    assert_match(/^FAIL\s+release\s+.*still pending at timeout/, out)
  end

  def test_other_commit_deployed_fails
    out, status = verify(releases: [release(3, "succeeded", "Deploy 9999999")])
    assert_equal 1, status, out
    assert_match(/^FAIL\s+commit\s+v3 runs 9999999, expected 1a2b3c4/, out)
  end

  def test_full_sha256_in_deploy_description_matches_commit
    sha256 = "260df1f9a9fabdd082341e1317b1fcc0b6c11b60b847551a9cfed37b48a59ee2"
    out, status = verify(commit: sha256, releases: [release(6, "succeeded", "Deploy #{sha256}")])
    assert_equal 0, status, out
    assert_match(/^PASS\s+commit\s+v6 runs #{sha256}/, out)
  end

  def test_config_release_after_deploy_still_matches_commit
    out, status = verify(releases: [release(4, "succeeded", "Set SECRET_KEY_BASE config vars"), release(3, "succeeded", "Deploy 1a2b3c4")])
    assert_equal 0, status, out
    assert_match(/^PASS\s+commit\s+v3 runs 1a2b3c4/, out)
  end

  def test_failed_newer_deploy_is_skipped_by_commit_check
    out, status = verify(releases: [release(4, "failed", "Deploy 9999999"), release(3, "succeeded", "Deploy 1a2b3c4")])
    assert_equal 1, status, out
    assert_match(/^FAIL\s+release\s+v4 failed/, out)
    assert_match(/^PASS\s+commit\s+v3 runs 1a2b3c4/, out)
  end

  def test_rollback_fails_commit
    out, status = verify(releases: [release(5, "succeeded", "Rollback to v2"), release(3, "succeeded", "Deploy 1a2b3c4")])
    assert_equal 1, status, out
    assert_match(/^FAIL\s+commit\s+v5 is a rollback/, out)
  end

  def test_no_deploy_release_is_inconclusive
    out, status = verify(releases: [release(1, "succeeded", "Initial release")])
    assert_equal 2, status, out
    assert_match(/^INCONCLUSIVE\s+commit/, out)
    assert_match(/^RESULT: unknown/, out)
  end

  def test_commit_defaults_to_git_head
    repo = File.join(@dir, "repo")
    Dir.mkdir(repo)
    git = lambda { |*args| Open3.capture3("git", "-c", "user.name=t", "-c", "user.email=t@example.com", *args, chdir: repo) }
    git.call("init", "-q")
    git.call("commit", "-q", "--allow-empty", "-m", "first")
    head = git.call("rev-parse", "HEAD").first.strip
    out, status = verify(commit: nil, chdir: repo, releases: [release(3, "succeeded", "Deploy #{head[0, 7]}")])
    assert_equal 0, status, out
    assert_match(/^PASS\s+commit\s+v3 runs #{head[0, 7]}/, out)
  end

  def test_crashed_web_dyno_fails
    started = Time.now
    out, status = verify(dynos: [dyno("web.1", "crashed")], timeout: 30)
    assert_operator Time.now - started, :<, 10, "a crash should fail at once, not poll until the timeout"
    assert_equal 1, status, out
    assert_match(/^FAIL\s+dynos\s+web\.1 crashed; read `heroku logs/, out)
  end

  def test_no_web_dyno_fails
    out, status = verify(dynos: [dyno("worker.1", "up", "worker")])
    assert_equal 1, status, out
    assert_match(/^FAIL\s+dynos\s+no web dynos; run `heroku ps:scale web=1/, out)
  end

  def test_starting_dyno_is_polled_until_up
    out, status = verify(dynos: [dyno("web.1", "starting")], then_dynos: [dyno("web.1", "up")])
    assert_equal 0, status, out
  end

  def test_sleeping_eco_dyno_counts_as_up
    out, status = verify(dynos: [dyno("web.1", "idle")])
    assert_equal 0, status, out
  end

  def test_503_until_timeout_fails
    out, status = verify(site: [[503, "Application Error"]])
    assert_equal 1, status, out
    assert_match(/^FAIL\s+http\s+GET .* -> 503/, out)
  end

  def test_503_while_booting_then_200_passes
    out, status = verify(site: [[503, "Application Error"], [200, "ok"]])
    assert_equal 0, status, out
  end

  def test_404_fails_without_waiting
    started = Time.now
    out, status = verify(site: [[404, "Not Found"]], timeout: 30)
    assert_operator Time.now - started, :<, 10, "a 404 should fail at once, not poll until the timeout"
    assert_equal 1, status, out
    assert_match(/^FAIL\s+http\s+GET .* -> 404/, out)
  end

  def test_redirect_is_followed
    out, status = verify(site: [[301, "", { "Location" => "/up/" }], [200, "ok"]])
    assert_equal 0, status, out
    assert_match(%r{GET http://127\.0\.0\.1:\d+/up/ -> 200}, out)
  end

  def test_missing_expected_text_fails
    out, status = verify(site: [[200, "Welcome to nginx"]], expect: "Hello from my app")
    assert_equal 1, status, out
    assert_match(/^FAIL\s+http\s+.*body lacks "Hello from my app"/, out)
  end

  def test_expected_text_present_passes
    out, status = verify(site: [[200, "<h1>Hello from my app</h1>"]], expect: "Hello from my app")
    assert_equal 0, status, out
  end

  def test_router_errors_since_release_warn_without_failing
    logs = [
      "2026-12-07T09:59:00.000000+00:00 heroku[router]: at=error code=H10 desc=\"App crashed\" method=GET path=\"/\"",
      "2026-12-07T10:01:00.000000+00:00 heroku[router]: at=error code=H12 desc=\"Request timeout\" method=GET path=\"/slow\"",
    ].join("\n")
    out, status = verify(logs: logs)
    assert_equal 0, status, out
    assert_match(/^WARN\s+logs\s+1 problem lines since/, out)
    assert_includes out, "code=H12"
    refute_includes out, "code=H10"
  end

  def test_streaming_logs_on_fir_are_cut_off
    line = "2026-12-07T10:01:00.000000+00:00 heroku[router]: at=error code=H14 desc=\"No web processes running\"\n"
    started = Time.now
    out, status = verify(logs: { "stdout" => line, "sleep" => 120 })
    assert_operator Time.now - started, :<, 30, "verify.rb waited on a log stream that never ends"
    assert_equal 0, status, out
    assert_match(/^WARN\s+logs\s+1 problem lines/, out)
  end

  def test_failing_logs_command_is_inconclusive
    out, status = verify(logs: { "stdout" => "", "stderr" => " ›   Error: Missing required flag app\n", "exit" => 2 })
    assert_equal 2, status, out
    assert_match(/^INCONCLUSIVE\s+logs\s+.*Missing required flag app/, out)
  end

  def test_expired_login_is_inconclusive
    out, status = verify(apps_info: { "stdout" => "", "stderr" => " ›   Error: OAuth token expired\n", "exit" => 1 })
    assert_equal 2, status, out
    assert_match(/^INCONCLUSIVE\s+app\s+.*OAuth token expired/, out)
  end

  def test_missing_app_flag_is_a_usage_error
    out, err, status = Open3.capture3(CLEAN_ENV, SCRIPT_RUBY, VERIFY)
    assert_equal 2, status.exitstatus, out
    assert_match(/Usage: ruby verify.rb --app NAME/, err)
  end

  private

  def release(version, status, description)
    { "version" => version, "status" => status, "description" => description, "created_at" => RELEASE_AT }
  end

  def dyno(name, state, type = "web")
    { "name" => name, "state" => state, "type" => type }
  end

  def verify(releases: [release(3, "succeeded", "Deploy 1a2b3c4")], then_releases: nil,
             dynos: [dyno("web.1", "up")], then_dynos: nil, site: [[200, "ok"]], logs: "",
             apps_info: nil, commit: SHA, expect: nil, chdir: @dir, timeout: 2)
    @site = FakeSite.new(site)
    apps_info ||= { "stdout" => JSON.generate("app" => { "web_url" => "http://127.0.0.1:#{@site.port}/" }) }
    responses = {
      "apps:info" => [apps_info],
      "releases" => [releases, then_releases].compact.map { |list| { "stdout" => JSON.generate(list) } },
      "ps" => [dynos, then_dynos].compact.map { |list| { "stdout" => JSON.generate(list) } },
      "logs" => [logs.is_a?(Hash) ? logs : { "stdout" => logs }],
    }
    File.write(File.join(@dir, "responses.json"), JSON.generate(responses))

    args = ["--app", "demo", "--path", "/up", "--timeout", timeout.to_s, "--interval", "0.1"]
    args += ["--commit", commit] if commit
    args += ["--expect", expect] if expect
    env = CLEAN_ENV.merge("PATH" => "#{@dir}:#{ENV['PATH']}", "FAKE_HEROKU_DIR" => @dir)
    out, err, status = Open3.capture3(env, SCRIPT_RUBY, VERIFY, *args, chdir: chdir)
    [out + err, status.exitstatus]
  end
end
