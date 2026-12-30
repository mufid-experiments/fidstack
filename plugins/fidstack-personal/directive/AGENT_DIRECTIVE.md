# General Guideline

This computer has Ruby installed. For scripts and one-off code, PREFER Ruby and AVOID Bash or Python scripts. Running shell commands is fine. Use another language only if the user explicitly asks for it, or if the project you're working in is already written in it.

At anytime, figure out if this is Rails project. If yes:

- Use Jetbrains MCP / Rubymine MCP first to figure out the code. If it isn't available, read the code directly.

# Tooling

Prefer use platform-specific version manager.

- Prefer `rvm` for managing Ruby version.
- Prefer `sdkman` for managing Java version.
- Prefer `nvm` for managing NodeJS version.

# Prefer Latest Software

We prefer to use latest software. For Ruby, the latest is Ruby 4.1.0. Don't think about backward compatibility.

If in doubt, always consult to `https://endoflife.date`.

# Agentmemory MCP

- When the human ask for "please put in your memory" or "please remember", probably the human want to put it via AgentMemory MCP. If you are unsure, please check AgentMemory MCP first.
- Always read AgentMemory MCP first before doing anything. Probably there is useful information there.
- If you previously read AgentMemmory MCP, update it if there is a new knowledge.
- ALWAYS make sure any entries (memories, actions, etc) in AgentMemory is up to date and not conflicting. If the information in AgentMemory is incorrect, then update/delete it.
- ONLY if you have both the AgentMemory MCP tools (such as `memory_save`, including as deferred tools) and the `fidstack-grad:agentmemory-format` skill, use that skill once per conversation, before you create or update a memory, an action, or a lesson. Otherwise, never call it.

# Writing Guide

When a task changed code, comments, or docs, use the `fidstack-grad:fid-writing-guide` skill once, after the last change and before you finish or commit. Do this for small changes too.

After it, and before each commit message or pull request description that you write, use the `fidstack-grad:fid-word-selection` skill, if it is installed. It swaps the words that the user dislikes.

If you are a subagent, skip both skills, because the agent that started you uses them once after all its subagents finish. The only exception is a subagent that merges its changes itself.
