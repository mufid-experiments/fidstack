# fidstack-personal

`fidstack-personal` gives Claude and its subagents the author's directive for every project, so the author needs no `~/.claude/CLAUDE.md`. To change the directive, edit the files in [`directive/`](directive). The directive tells Claude to use the `fid-writing-guide` and `agentmemory-format` skills of `fidstack-grad`, so install that plugin too.

Once a day, `fidstack-personal` checks [endoflife.date](https://endoflife.date/ruby) for a stable Ruby that is newer than every Ruby that rvm has installed. If there is one, Claude asks you whether to update.
