# Checks that the agent of the fid-writing-guide skill runs on Sonnet, and cannot start the skill or another agent.
#
#   rake test

require "minitest/autorun"
require "yaml"

class FidWritingGuideTest < Minitest::Test
  ROOT = File.expand_path("..", __dir__)

  def test_the_agent_runs_on_sonnet_and_cannot_loop
    assert_includes File.read(File.join(ROOT, "skills/fid-writing-guide/SKILL.md")), "subagent_type: `fidstack-grad:fid-writing-guide`"

    agent = YAML.load_file(File.join(ROOT, "agents/fid-writing-guide.md"))
    assert_equal "fid-writing-guide", agent["name"]
    assert_equal "sonnet", agent["model"]
    # The directive of fidstack-personal reaches this agent too, and tells Claude to use the skill.
    assert_equal %w[Bash Edit Read], agent["tools"].split(", ").sort
    # The agent can't call a skill, so Claude Code loads this one at the start. It skips a wrong name without an error.
    assert_equal ["pstack:unslop"], agent["skills"]
  end
end
