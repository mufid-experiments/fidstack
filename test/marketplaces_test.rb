# Checks what `claude plugin validate` does not: that the catalog and the plugins agree.
#
#   rake test

require "minitest/autorun"
require "json"

class MarketplacesTest < Minitest::Test
  ROOT = File.expand_path("..", __dir__)
  CATALOG = ".claude-plugin/marketplace.json"

  def json(path) = JSON.parse(File.read(File.join(ROOT, path)))

  def test_the_catalog_describes_every_plugin_as_its_manifest_does
    manifests = Dir.glob("plugins/*", base: ROOT).to_h do |folder|
      ["./#{folder}", json("#{folder}/.claude-plugin/plugin.json").slice("name", "description")]
    end

    assert_equal manifests, json(CATALOG)["plugins"].to_h { |entry| [entry["source"], entry.slice("name", "description")] }
  end

  # https://code.claude.com/docs/en/plugins/loading#hooks-when-two-enabled-plugins-share-a-name
  def test_no_two_plugins_share_a_name
    names = Dir.glob("plugins/*/.claude-plugin/plugin.json", base: ROOT).map { |path| json(path)["name"] }

    assert_equal names.uniq, names, "Claude Code runs the hooks of only one plugin per name, and drops the others without an error"
  end
end
