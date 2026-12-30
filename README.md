# fidstack

This repository is the Claude Code plugin marketplace `fidstack`. It has three plugins, so you can install only the ones that you want.

| Plugin | Contents | Agent |
| --- | --- | --- |
| `fidstack-personal` | Skills for the author's own Mac | none |
| `fidstack-grad` | Skills that graduated from experiments, for computers with Ruby 4 or newer and [AgentMemory](https://github.com/rohitg00/agentmemory) | `draw`, which draws the pictures for the `draw` skill |
| `fidstack-exp` | Experimental skills | `agentmemoryloop`, which runs the [AgentMemory loop](plugins/fidstack-exp/README.md) |

`fidstack-personal` also gives Claude and its subagents the author's directive for every project, so the author needs no `~/.claude/CLAUDE.md`. To change the directive, edit the files in [`plugins/fidstack-personal/directive/`](plugins/fidstack-personal/directive).

Once a day, `fidstack-personal` checks [endoflife.date](https://endoflife.date/ruby) for a stable Ruby that is newer than every Ruby that rvm has installed. If there is one, Claude asks you whether to update.

## Install the plugins

1. If you installed plugins named `fidstack` from this repository before, remove their marketplaces, so that Claude Code loads each skill once. Removing a marketplace also uninstalls its plugins. Run only the lines for the marketplaces that you have:

   ```sh
   claude plugin marketplace remove personal
   claude plugin marketplace remove grad
   claude plugin marketplace remove exp
   claude plugin marketplace remove fidstack
   ```
2. Add the marketplace:

   ```sh
   claude plugin marketplace add mufid-experiments/fidstack
   ```

   To install from a clone of this repository, pass the path of the clone instead.
3. Install the plugins that you want:

   ```sh
   claude plugin install fidstack-personal@fidstack
   claude plugin install fidstack-grad@fidstack
   claude plugin install fidstack-exp@fidstack
   ```

   To install from inside a Claude Code session, run the same commands with `/plugin` in place of `claude plugin`.
4. Restart Claude Code.
5. If you installed these skills with `npx skills` before, remove those copies, so that Claude Code loads each skill once:

   ```sh
   npx skills remove -g --agent claude-code -y agentmemoryloop agentmemoryloop-push agentmemoryloop-start agentmemoryloop-stop commit-changes draw heroku-create plan-greenfield-web-app
   ```

Claude Code puts the plugin name in front of each skill name. For example, run the `commit-changes` skill of `fidstack-personal` as `/fidstack-personal:commit-changes`. The marketplace name is not part of the command.

## Update the plugins

Claude Code updates these plugins by itself only after you turn on auto-update. In a terminal session, run `/plugin`, open the **Marketplaces** tab, select `fidstack`, and select **Turn on auto-update**.

To update now, run the commands for the plugins that you installed, and restart Claude Code:

```sh
claude plugin marketplace update fidstack
claude plugin update fidstack-personal@fidstack
claude plugin update fidstack-grad@fidstack
claude plugin update fidstack-exp@fidstack
```

## Run the tests

The tests need Ruby 4 or newer. From the repository, run:

```sh
rake test
```

## Try a change before you merge it

Start Claude Code from the repository with the plugin that you changed:

```sh
claude --plugin-dir plugins/fidstack-grad
```

For that session, the folder replaces the installed plugin of the same name. To load several plugins, repeat `--plugin-dir`.

Give each plugin its own name. Claude Code runs the hooks of only one plugin per name, and `test/marketplaces_test.rb` fails when two plugins share one.
