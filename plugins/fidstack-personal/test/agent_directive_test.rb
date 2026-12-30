# Runs the directive's hook commands of hooks/hooks.json with a temporary home folder, on this Ruby and on macOS's own.
#
#   rake test

require "minitest/autorun"
require "fileutils"
require "json"
require "open3"
require "rbconfig"
require "tmpdir"

class AgentDirectiveTest < Minitest::Test
  ROOT = File.expand_path("..", __dir__)
  HOOKS = JSON.parse(File.read(File.join(ROOT, "hooks/hooks.json")))["hooks"]
  RUBY_FOLDERS = [RbConfig::CONFIG["bindir"], "/usr/bin"].select { |folder| File.executable?(File.join(folder, "ruby")) }
  HOOK_OUTPUT_LIMIT = 10_000 # Above it, Claude Code gives Claude only a preview: https://code.claude.com/docs/en/hooks
  ROOM_FOR_PSTACK_MODELS = 2_500

  def setup
    @home = Dir.mktmpdir("agent-directive-")
  end

  def teardown
    FileUtils.rm_rf(@home)
  end

  def group(event) = HOOKS.fetch(event).find { |entry| entry.dig("hooks", 0, "command").include?("agent_directive") }

  def context(event, ruby_folder: RUBY_FOLDERS.first, env: {})
    environment = { "HOME" => @home, "PATH" => "#{ruby_folder}:/usr/bin:/bin", "GEM_HOME" => Gem.dir, "RUBYOPT" => "-rbundler/setup",
                    "LC_ALL" => "C", "CLAUDE_PLUGIN_ROOT" => ROOT }.merge(env)
    output, errors, status = Open3.capture3(environment, "/bin/sh", "-c", group(event).dig("hooks", 0, "command"),
                                            stdin_data: JSON.generate(hook_event_name: event), unsetenv_others: true)
    assert status.success?, errors
    result = JSON.parse(output).fetch("hookSpecificOutput")
    assert_equal event, result["hookEventName"]
    result["additionalContext"]
  end

  def write_pstack_models(folder)
    FileUtils.mkdir_p(folder)
    File.write(File.join(folder, "pstack-models.md"), "bug-fix: opus – é\n")
  end

  def test_sessions_and_subagents_get_every_directive_file_on_every_ruby
    files = Dir.glob(File.join(ROOT, "directive/*.md"))
    refute_empty files

    RUBY_FOLDERS.product(%w[SessionStart SubagentStart]).each do |ruby_folder, event|
      given = context(event, ruby_folder: ruby_folder)
      files.each { |file| assert_includes given, File.read(file).strip }
    end
  end

  def test_adds_the_pstack_models_of_the_config_folder
    refute_includes context("SessionStart"), "bug-fix: opus"

    write_pstack_models(File.join(@home, ".claude"))
    assert_includes context("SessionStart"), "bug-fix: opus – é"

    write_pstack_models(File.join(@home, "other"))
    File.delete(File.join(@home, ".claude/pstack-models.md"))
    assert_includes context("SessionStart", env: { "CLAUDE_CONFIG_DIR" => File.join(@home, "other") }), "bug-fix: opus – é"
  end

  def test_fits_in_one_hook_output
    assert_operator context("SessionStart").length, :<, HOOK_OUTPUT_LIMIT - ROOM_FOR_PSTACK_MODELS
  end

  # Claude Code does not expand @path in what a hook prints.
  def test_the_directive_includes_no_other_file
    refute_match(/(^|\s)@[~.\/]/, context("SessionStart"))
  end

  def test_names_only_skills_that_exist
    skills = context("SubagentStart").scan(/`(fidstack-[\w-]+):([\w-]+)` skill/)
    %w[fid-writing-guide fid-word-selection agentmemory-format].map { |name| ["fidstack-grad", name] }.each { |skill| assert_includes skills, skill }
    skills.each { |plugin, skill| assert_path_exists File.join(ROOT, "..", plugin, "skills", skill, "SKILL.md") }
  end

  def test_allows_the_agentmemory_format_skill_only_with_agentmemory
    line = context("SubagentStart").lines.find { |text| text.include?("agentmemory-format") }
    assert_match(/\A- ONLY if you have .*AgentMemory MCP tools .*`memory_save`.* Otherwise, never call it\.$/, line)
  end

  # The built-in agents that also start without CLAUDE.md: https://code.claude.com/docs/en/sub-agents
  def test_skips_the_agents_that_skip_claude_md
    matcher = Regexp.new(group("SubagentStart")["matcher"])

    %w[Explore Plan web-fetch].each { |agent| refute_match matcher, agent }
    %w[general-purpose claude pstack:poteto-agent Explorer].each { |agent| assert_match matcher, agent }
    assert_nil group("SessionStart")["matcher"]
  end
end
