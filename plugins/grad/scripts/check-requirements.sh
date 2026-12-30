#!/bin/sh
# Stops a fidstack@grad skill when Ruby or AgentMemory is missing. It is a shell script because Ruby may be missing.
#
# A skill runs it in a !`command` line. Claude Code runs that line before Claude reads the skill, with the same PATH as
# the skill's own commands. When the script fails, Claude Code shows its output and does not load the skill.

# Claude Code also reads the .mcp.json of a parent folder.
project_mcp_config() {
  folder=$PWD
  until [ -z "$folder" ] || [ -e "$folder/.mcp.json" ]; do folder=${folder%/*}; done
  echo "$folder/.mcp.json"
}

agentmemory_is_installed() {
  # In this order: a global install, a setup through npx alone, and a connection from Claude Code, which can be to a
  # server on another computer. A stopped server counts as installed, so nothing here calls it.
  command -v agentmemory >/dev/null ||
    [ -e "$HOME/.agentmemory/preferences.json" ] ||
    grep -Eqs '"agentmemory(-sbx)?": *\{|"@?agentmemory[@/]' \
      "${CLAUDE_CONFIG_DIR:-$HOME}/.claude.json" "$(project_mcp_config)" \
      "${CLAUDE_CONFIG_DIR:-$HOME/.claude}/plugins/installed_plugins.json"
}

missing=

ruby_version=$(ruby -e 'print RUBY_VERSION' 2>/dev/null)
if ! [ "${ruby_version%%.*}" -ge 4 ] 2>/dev/null; then
  if [ -n "$ruby_version" ]; then
    found="This session uses Ruby $ruby_version, at $(command -v ruby)."
  else
    found="This session has no working ruby command."
  fi
  missing="
- Ruby 4 or newer. $found
  With rvm (https://rvm.io), run: rvm install 4.0.10 && rvm use 4.0.10
  Then start Claude Code from that terminal. If Claude Code runs in an app, add --default, and restart the app."
fi

agentmemory_is_installed || missing="$missing
- AgentMemory.
  In another terminal, run: npx -y @agentmemory/agentmemory@latest"

[ -z "$missing" ] && exit

echo "This skill stopped before it did any work, because every fidstack@grad skill needs Ruby and AgentMemory. Missing:
$missing

Install what is missing, restart Claude Code, and run the skill again." >&2
exit 1
