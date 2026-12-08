---
name: agentmemoryloop-push
description: Queue a task as an AgentMemory action for the current repository, so that the agentmemory-watch loop picks it up and ships it as a merged pull request. Use for /agentmemoryloop-push, and whenever the user wants to add, queue, or hand off a task to the AgentMemory loop or the background watcher.
compatibility: Needs the agentmemoryloop-start skill installed in the same skills folder, a running AgentMemory server, and Ruby 4 or newer.
---

# Push an action

SCRIPT is `../agentmemoryloop-start/scripts/agentmemory_loop.rb` from this skill's folder. Run it from the repository.

1. Write one action for each independent task in the request. An agent that cannot see this conversation does the action, so the description must hold everything it needs:
   - the goal, and how to tell that it is done
   - the files, commands, and decisions from this conversation that apply
   - anything it must not change

   Make the title an imperative sentence under 80 characters. Fill gaps from the conversation and the code instead of asking.
2. Run the script once per action:

   ```sh
   ruby SCRIPT push --title "TITLE" --description "$(cat <<'EOF'
   DESCRIPTION
   EOF
   )"
   ```

   - Add `--priority N` when the user gives an urgency. 10 runs first, and the default is 5.
   - Add `--tag TAG` for each tag. The tag `needs-decision` parks the action, because the loop skips it.
3. Report each action's id and title, and the script's last line. That line says whether a running watcher will claim the action. If none runs, mention `/agentmemoryloop-start`.
