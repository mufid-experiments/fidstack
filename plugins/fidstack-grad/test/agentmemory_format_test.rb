# Checks that Claude knows when it may call the agentmemory-format skill, and that the call needs no permission.
#
#   rake test

require "minitest/autorun"
require "yaml"

class AgentmemoryFormatTest < Minitest::Test
  SKILL = File.expand_path("../skills/agentmemory-format/SKILL.md", __dir__)
  FRONTMATTER = YAML.load_file(SKILL)

  # Before the call, Claude sees only the description. When there are many skills, Claude Code cuts its end.
  def test_the_description_starts_with_the_condition
    assert_match(/\ASTRICTLY call this skill ONLY if AgentMemory is installed, .*MCP tools, such as memory_save, .*?\. Otherwise, never call it\./,
                 FRONTMATTER["description"])
  end

  # Claude Code asks for permission before Claude starts a skill that has allowed-tools or hooks. Where nobody can
  # answer, such as in `claude -p`, it refuses the skill. So this skill does not run check-requirements.sh, which needs
  # allowed-tools. It uses no Ruby, and its description already requires AgentMemory.
  def test_claude_can_start_it_without_permission
    assert_empty FRONTMATTER.keys & %w[allowed-tools hooks]
    refute_match(/^!`/, File.read(SKILL))
  end
end
