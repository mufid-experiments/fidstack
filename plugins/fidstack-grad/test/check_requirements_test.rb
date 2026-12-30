# Tests for scripts/check-requirements.sh, and that every fidstack-grad skill except agentmemory-format runs it.
#
#   rake test

require "minitest/autorun"
require "fileutils"
require "json"
require "open3"
require "tmpdir"

class CheckRequirementsTest < Minitest::Test
  ROOT = File.expand_path("..", __dir__)
  SCRIPT = File.join(ROOT, "scripts/check-requirements.sh")
  COMMAND = 'sh "${CLAUDE_PLUGIN_ROOT}/scripts/check-requirements.sh"'
  MCP_SERVER = { "command" => "npx", "args" => ["-y", "@agentmemory/mcp"], "env" => { "AGENTMEMORY_SECRET" => "s3cret" } }.freeze

  def setup
    @dir = File.realpath(Dir.mktmpdir("check-requirements-"))
    @home, @project, @bin = %w[home project bin].map { |name| File.join(@dir, name).tap { |dir| FileUtils.mkdir_p(dir) } }
    File.symlink(%w[/usr/bin/grep /bin/grep].find { |path| File.exist?(path) }, File.join(@bin, "grep"))
  end

  def teardown = FileUtils.rm_rf(@dir)

  def install_ruby(version) = write_command("ruby", "printf #{version}")
  def install_agentmemory = write_command("agentmemory", "echo called >> '#{@dir}/agentmemory-calls'")
  def write_command(name, body) = File.write(File.join(@bin, name), "#!/bin/sh\n#{body}\n", perm: 0o755)

  def write_json(path, data)
    FileUtils.mkdir_p(File.dirname(path))
    File.write(path, JSON.pretty_generate(data))
  end

  def check(env = {}, folder: @project)
    output, status = Open3.capture2e({ "HOME" => @home, "PATH" => @bin }.merge(env), "/bin/sh", SCRIPT, chdir: folder, unsetenv_others: true)
    [output, status.success?]
  end

  def assert_quiet_pass(env = {}, folder: @project) = assert_equal(["", true], check(env, folder:))

  def assert_stops(expected)
    output, passed = check
    refute passed
    assert_equal <<~TEXT, output
      This skill stopped before it did any work, because it needs Ruby and AgentMemory. Missing:

      #{expected.strip}

      Install what is missing, restart Claude Code, and run the skill again.
    TEXT
  end

  AGENTMEMORY_MISSING = <<~TEXT
    - AgentMemory.
      In another terminal, run: npx -y @agentmemory/agentmemory@latest
  TEXT

  def ruby_missing(found) = <<~TEXT
    - Ruby 4 or newer. #{found}
      With rvm (https://rvm.io), run: rvm install 4.1.0 && rvm use 4.1.0
      Then start Claude Code from that terminal. If Claude Code runs in an app, add --default, and restart the app.
  TEXT

  def test_passes_quietly_with_ruby_4_or_newer_and_agentmemory
    install_agentmemory
    %w[4.0.0 4.0.10 5.1.0 10.0.0].each do |version|
      install_ruby(version)
      assert_quiet_pass
    end
  end

  def test_stops_without_ruby
    install_agentmemory
    assert_stops ruby_missing("This session has no working ruby command.")
  end

  def test_stops_when_the_ruby_command_fails
    install_agentmemory
    write_command("ruby", "echo 'No version is set for command ruby' >&2; exit 126")
    assert_stops ruby_missing("This session has no working ruby command.")
  end

  def test_stops_with_an_old_ruby
    install_agentmemory
    %w[2.6.10 3.4.5].each do |version|
      install_ruby(version)
      assert_stops ruby_missing("This session uses Ruby #{version}, at #{@bin}/ruby.")
    end
  end

  def test_stops_without_agentmemory
    install_ruby("4.0.10")
    assert_stops AGENTMEMORY_MISSING
  end

  def test_names_both_when_both_are_missing
    assert_stops ruby_missing("This session has no working ruby command.") + AGENTMEMORY_MISSING
  end

  def test_does_not_call_agentmemory_because_its_server_may_be_stopped
    install_ruby("4.0.10")
    install_agentmemory
    assert_quiet_pass
    refute_path_exists File.join(@dir, "agentmemory-calls")
  end

  def test_finds_an_agentmemory_that_was_set_up_through_npx
    install_ruby("4.0.10")
    write_json(File.join(@home, ".agentmemory/preferences.json"), {})
    assert_quiet_pass
  end

  def test_finds_an_agentmemory_mcp_server_of_claude_code
    install_ruby("4.0.10")
    other = File.join(@dir, "config")
    {
      File.join(@home, ".claude.json") => {},
      File.join(@project, ".mcp.json") => {},
      File.join(other, ".claude.json") => { "CLAUDE_CONFIG_DIR" => other }
    }.each do |path, env|
      %w[agentmemory agentmemory-sbx].each do |name|
        write_json(path, "mcpServers" => { name => MCP_SERVER })
        assert_quiet_pass(env)
        File.write(path, JSON.generate("mcpServers" => { name => MCP_SERVER }))
        assert_quiet_pass(env)
      end
      File.delete(path)
    end
  end

  def test_finds_the_mcp_server_of_the_project_from_a_subfolder
    install_ruby("4.0.10")
    write_json(File.join(@project, ".mcp.json"), "mcpServers" => { "agentmemory" => MCP_SERVER })
    subfolder = File.join(@project, "app/my models").tap { |dir| FileUtils.mkdir_p(dir) }
    assert_quiet_pass(folder: subfolder)
  end

  def test_finds_an_agentmemory_mcp_server_under_another_name
    install_ruby("4.0.10")
    write_json(File.join(@home, ".claude.json"), "mcpServers" => { "memory" => MCP_SERVER })
    assert_quiet_pass
  end

  def test_finds_the_agentmemory_plugin_of_claude_code
    install_ruby("4.0.10")
    plugins = { "version" => 2, "plugins" => { "agentmemory@agentmemory" => [{ "scope" => "user" }] } }
    write_json(File.join(@home, ".claude/plugins/installed_plugins.json"), plugins)
    assert_quiet_pass

    FileUtils.rm_rf(File.join(@home, ".claude"))
    write_json(File.join(@dir, "config/plugins/installed_plugins.json"), plugins)
    assert_quiet_pass({ "CLAUDE_CONFIG_DIR" => File.join(@dir, "config") })
  end

  def test_other_traces_of_agentmemory_do_not_count
    install_ruby("4.0.10")
    write_json(File.join(@home, ".claude.json"),
               "skillUsage" => { "agentmemoryloop" => { "usageCount" => 1 }, "fidstack-exp:agentmemoryloop" => { "usageCount" => 1 } },
               "projects" => { "/repo/agentmemory" => { "history" => ["install agentmemory"] } })
    write_json(File.join(@home, ".claude/plugins/installed_plugins.json"), "plugins" => { "fidstack-exp@fidstack" => [] })
    write_json(File.join(@home, ".agentmemory/secret"), "left over after `agentmemory remove`")
    assert_stops AGENTMEMORY_MISSING
  end

  def test_does_not_print_the_config_that_it_searches
    write_json(File.join(@home, ".claude.json"), "mcpServers" => { "agentmemory" => MCP_SERVER })
    output, = check
    refute_includes output, "s3cret"
  end

  def test_every_skill_runs_the_check_before_claude_reads_it
    # agentmemory_format_test.rb says why that skill does not run the check.
    skills = Dir.glob("skills/*/SKILL.md", base: ROOT) - ["skills/agentmemory-format/SKILL.md"]
    refute_empty skills
    skills.each do |path|
      _, frontmatter, body = File.read(File.join(ROOT, path)).split(/^---\n/, 3)
      assert_match(/^allowed-tools:.*#{Regexp.escape("Bash(#{COMMAND})")}/, frontmatter, "#{path} must allow the check, or Claude Code refuses to load the skill")
      assert_equal "!`#{COMMAND}`", body.strip.lines.first.chomp, "#{path} must start with the check"
    end
  end
end
