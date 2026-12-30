# Checks what `claude plugin validate` does not: that the three plugins named fidstack can be enabled together.
#
#   ruby test/marketplaces_test.rb

require "minitest/autorun"
require "json"

class MarketplacesTest < Minitest::Test
  ROOT = File.expand_path("..", __dir__)
  MARKETPLACES = %w[personal grad exp].freeze

  def json(path) = JSON.parse(File.read(File.join(ROOT, path)))

  def test_github_and_local_catalogs_describe_the_same_plugin
    MARKETPLACES.each do |name|
      github = json("marketplaces/#{name}.json")
      local = json("plugins/#{name}/.claude-plugin/marketplace.json")

      assert_equal name, github["name"]
      assert_equal "plugins/#{name}", github["plugins"][0].delete("source")["path"]
      assert_equal "./", local["plugins"][0].delete("source")
      assert_equal github, local
      assert_equal "fidstack", github["plugins"][0]["name"]
      assert_equal "fidstack", json("plugins/#{name}/.claude-plugin/plugin.json")["name"]
    end
  end

  def test_no_skill_or_agent_is_in_two_plugins
    %w[skills/* agents/*].each do |pattern|
      names = Dir.glob("plugins/*/#{pattern}", base: ROOT).map { |path| File.basename(path) }
      assert_equal names.uniq, names
    end
  end

  # https://code.claude.com/docs/en/plugins/loading#hooks-when-two-enabled-plugins-share-a-name
  def test_only_one_plugin_has_hooks
    assert_equal ["plugins/exp/hooks/hooks.json"], Dir.glob("plugins/*/hooks/hooks.json", base: ROOT),
                 "Claude Code runs the hooks of only one plugin per name, and drops the others without an error"
  end
end
