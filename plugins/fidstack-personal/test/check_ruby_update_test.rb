# Runs the SessionStart hook command of hooks/hooks.json against a local stand-in for the endoflife.date API, with a
# temporary home folder. Every test runs on this Ruby, and on macOS's own Ruby when there is one.
#
#   rake test

require "minitest/autorun"
require "date"
require "fileutils"
require "json"
require "open3"
require "rbconfig"
require "socket"
require "tmpdir"

module CheckRubyUpdateTests
  ROOT = File.expand_path("..", __dir__)
  COMMAND = JSON.parse(File.read(File.join(ROOT, "hooks/hooks.json"))).dig("hooks", "SessionStart", 0, "hooks", 0, "command")
  TODAY = Date.today.iso8601
  CHAT = "f18c4d6b-9a25-4e70-b3d7-2c6e80f5a914"

  def setup
    @home = Dir.mktmpdir("check-ruby-update-")
    @state = File.join(@home, ".claude/personal-state.json")
    FileUtils.mkdir_p(File.dirname(@state))
    install_rubies("3.4.7", "4.0.9", "4.0.10")
    @requests = Queue.new
    @server = TCPServer.new("127.0.0.1", 0)
    reply_with releases("4.1.0", "4.0.10", "3.4.13")
    @thread = Thread.new { loop { Thread.new(@server.accept) { |client| answer(client) } } }
  end

  def teardown
    @thread.kill
    @server.close
    FileUtils.rm_rf(@home)
  end

  def answer(client)
    @requests << client.gets("\r\n\r\n")
    @reply.call(client)
  ensure
    client.close
  end

  def reply_with(body, status: 200)
    @reply = ->(client) { client.write("HTTP/1.1 #{status} X\r\nContent-Length: #{body.bytesize}\r\nConnection: close\r\n\r\n#{body}") }
  end

  def releases(*versions)
    JSON.generate(result: { releases: versions.map { |version| { name: version[/\A\d+\.\d+/], latest: { name: version } } } })
  end

  def install_rubies(*versions)
    FileUtils.rm_rf(File.join(@home, ".rvm"))
    versions.each do |version|
      bin = File.join(@home, ".rvm/rubies/ruby-#{version}/bin")
      FileUtils.mkdir_p(bin)
      File.write(File.join(bin, "ruby"), "")
    end
  end

  def environment
    { "HOME" => @home, "PATH" => "#{ruby_folder}:/usr/bin:/bin", "GEM_HOME" => Gem.dir, "RUBYOPT" => "-rbundler/setup", "CLAUDE_PLUGIN_ROOT" => ROOT,
      "CLAUDE_CODE_SESSION_ATTENDED" => "1", "CLAUDE_CODE_SESSION_ID" => CHAT,
      "RUBY_RELEASES_URL" => "http://127.0.0.1:#{@server.addr[1]}/api/v1/products/ruby/" }
  end

  def start_session(env = {})
    output, errors, status = Open3.capture3(environment.merge(env), "/bin/sh", "-c", COMMAND, stdin_data: "{}", unsetenv_others: true)
    assert status.success?, errors
    @errors = errors
    output
  end

  def state = JSON.parse(File.read(@state))
  def store(data) = File.write(@state, data.is_a?(String) ? data : JSON.generate(data))

  def assert_asks(env = {}) = assert_includes(start_session(env), "Ruby 4.1.0 is out.")
  def assert_quiet(env = {}) = assert_equal(["", ""], [start_session(env), @errors])

  def assert_quiet_and_not_counted(env = {})
    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    assert_empty start_session(env)
    assert_operator Process.clock_gettime(Process::CLOCK_MONOTONIC) - started, :<, 4.5
    refute_empty @errors
    refute_includes File.read(@state), TODAY

    reply_with releases("4.1.0")
    assert_asks
  end

  def test_tells_claude_to_ask_with_both_versions_and_the_rvm_commands
    assert_equal <<~TEXT, start_session
      Ruby 4.1.0 is out. The newest Ruby that rvm has installed on this Mac is 4.0.10.

      First do what the user asks. Then, at the end of that reply, ask the user once whether to update. Name both versions and these commands:

      rvm install 4.1.0
      rvm use 4.1.0 --default

      Do not install or switch Ruby unless the user says yes.
    TEXT
    assert_equal({ "last_ruby_check_date" => TODAY }, state)
  end

  def test_checks_once_a_day
    assert_asks
    assert_quiet
    assert_equal 1, @requests.size

    store("last_ruby_check_date" => (Date.today - 1).iso8601)
    assert_asks
    assert_equal TODAY, state["last_ruby_check_date"]
  end

  def test_prints_nothing_when_the_newest_ruby_is_installed
    install_rubies("3.4.7", "4.1.0")
    assert_quiet
    assert_equal TODAY, state["last_ruby_check_date"]
  end

  def test_ignores_previews_and_other_rubies
    reply_with releases("4.2.0-preview1", "4.1.0-rc1", "4.0.10", "2.0.0p648")
    assert_quiet

    File.delete(@state)
    reply_with releases("4.1.0")
    install_rubies("4.0.10", "4.1.0-preview1", "head")
    assert_asks
  end

  def test_does_nothing_without_an_rvm_ruby
    FileUtils.rm_rf(File.join(@home, ".rvm"))
    assert_quiet
    assert_empty @requests
  end

  def test_keeps_the_other_keys_of_the_state_file
    store(" " * 500 + JSON.generate("name" => "Zoë", "list" => [1, { "a" => nil }], "last_ruby_check_date" => "2026-01-01"))
    assert_asks("LC_ALL" => "C")
    assert_equal({ "name" => "Zoë", "list" => [1, { "a" => nil }], "last_ruby_check_date" => TODAY }, state)
  end

  def test_keeps_what_another_program_stores_during_the_request
    store("theme" => "old")
    @reply = lambda do |client|
      store("theme" => "new")
      reply_with(releases("4.1.0")).call(client)
    end
    assert_asks
    assert_equal({ "theme" => "new", "last_ruby_check_date" => TODAY }, state)
  end

  def test_keeps_the_other_keys_when_a_value_has_invalid_bytes
    store("{\"name\": \"a\xFF\", \"theme\": \"old\"}")
    assert_asks
    assert_equal "old", state["theme"]
  end

  def test_replaces_a_broken_state_file
    ["", "{\"last_ruby_check_date\": \"20", "[]", "null", "\xFF\xFE\x00".b].each do |broken|
      store(broken)
      assert_asks
      assert_equal({ "last_ruby_check_date" => TODAY }, state)
    end
  end

  def test_uses_the_config_folder_of_claude_code
    config = File.join(@home, "other").tap { |folder| Dir.mkdir(folder) }
    assert_asks("CLAUDE_CONFIG_DIR" => config)
    assert_path_exists File.join(config, "personal-state.json")
    refute_path_exists @state
  end

  def test_one_of_several_simultaneous_sessions_asks
    outputs = Array.new(8) { Thread.new { Open3.capture2(environment, "/bin/sh", "-c", COMMAND, unsetenv_others: true).first } }.map(&:value)
    assert_equal 1, outputs.count { |output| output.include?("Ruby 4.1.0 is out.") }
    assert_equal 7, outputs.count("")
    assert_equal 1, @requests.size
  end

  def test_no_network_does_not_count_as_the_check
    closed_port = TCPServer.open("127.0.0.1", 0) { |server| server.addr[1] }
    assert_quiet_and_not_counted("RUBY_RELEASES_URL" => "http://127.0.0.1:#{closed_port}/")
  end

  # macOS looks for an unknown .local host for 5 seconds.
  def test_a_slow_dns_lookup_does_not_count_as_the_check
    assert_quiet_and_not_counted("RUBY_RELEASES_URL" => "http://no-such-host.local/")
  end

  def test_a_ruby_without_openssl_does_not_count_as_the_check
    File.write(File.join(@home, "openssl.rb"), "raise LoadError, 'no libssl'")
    assert_quiet_and_not_counted("RUBYLIB" => @home, "RUBY_RELEASES_URL" => "https://127.0.0.1:1/")
  end

  def test_a_silent_server_does_not_count_as_the_check
    @reply = ->(_client) { sleep }
    assert_quiet_and_not_counted
  end

  def test_an_unexpected_reply_does_not_count_as_the_check
    replies = ["<html>", "", "[]", "{}", '{"result":null}', '{"result":{"releases":[]}}', '{"result":{"releases":[{"latest":null}]}}', '{"result":{"releases":["4.1.0"]}}']
    replies.each do |body|
      FileUtils.rm_f(@state)
      reply_with body
      assert_quiet_and_not_counted
    end

    FileUtils.rm_f(@state)
    reply_with releases("4.1.0"), status: 500
    assert_quiet_and_not_counted
  end

  def test_the_request_says_nothing_about_the_user_or_the_mac
    start_session
    request, *headers = @requests.pop(timeout: 5).split("\r\n")
    assert_equal "GET /api/v1/products/ruby/ HTTP/1.1", request
    assert_equal ["Accept-Encoding: gzip;q=1.0,deflate;q=0.6,identity;q=0.3", "Accept: */*", "User-Agent: Ruby"],
                 headers.grep_v(/\A(Connection: close|Host: 127\.0\.0\.1:\d+)\z/)
  end

  def test_a_session_that_nobody_reads_leaves_the_check_to_the_next_one
    [{ "CLAUDE_CODE_SESSION_ATTENDED" => "0" }, { "CLAUDE_CODE_SESSION_ATTENDED" => nil }, { "CLAUDE_JOB_DIR" => "/tmp/job" }].each do |env|
      assert_quiet(env)
    end
    assert_empty @requests
    assert_asks
  end

  def test_in_conductor_only_a_chat_that_the_user_started_asks
    skip "needs sqlite3" unless system("command -v sqlite3 > /dev/null")
    database = File.join(@home, "conductor.db")
    rows = "('#{CHAT}', '#{CHAT}', NULL), ('b3f7a1d6', 'b3f7a1d6', '#{CHAT}'), ('6e2d8a91', 'c85e2b4a', NULL)"
    system("sqlite3", database, "CREATE TABLE sessions (id, claude_session_id, created_by_session_id); INSERT INTO sessions VALUES #{rows}", exception: true)
    chat = ->(id, path = database) { { "CLAUDE_CODE_SESSION_ATTENDED" => "0", "CONDUCTOR_DB_PATH" => path, "CLAUDE_CODE_SESSION_ID" => id } }

    assert_quiet(chat.call("b3f7a1d6"))
    assert_quiet(chat.call("0a10c38b"))
    assert_quiet(chat.call(CHAT, "#{@home}/missing.db"))
    assert_quiet(chat.call("' = '' LIMIT 1 --"))
    assert_empty @requests

    assert_asks(chat.call(CHAT))
    File.delete(@state)
    assert_asks(chat.call("c85e2b4a"))
  end
end

class CheckRubyUpdateTest < Minitest::Test
  include CheckRubyUpdateTests
  def ruby_folder = RbConfig::CONFIG["bindir"]

  # A project can pin any of them, and some, such as 3.4.7, load the standard library differently.
  def test_works_on_every_ruby_that_rvm_has_installed
    folders = Dir.glob(File.join(Dir.home, ".rvm/rubies/*/bin"))
    skip "needs a Ruby that rvm has installed" if folders.empty?
    folders.each do |folder|
      FileUtils.rm_f(@state)
      assert_asks("PATH" => "#{folder}:/usr/bin:/bin")
    end
  end
end

if File.executable?("/usr/bin/ruby")
  class CheckRubyUpdateOnMacosRubyTest < Minitest::Test
    include CheckRubyUpdateTests
    def ruby_folder = "/usr/bin"
  end
end
