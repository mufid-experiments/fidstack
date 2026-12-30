---
name: agentmemory-format
description: STRICTLY call this skill ONLY if AgentMemory is installed, which means that you have its MCP tools, such as memory_save, including as deferred tools. Otherwise, never call it. It gives the format of AgentMemory memories, actions, and lessons, so that a human can read them easily. Use it before you call memory_save, memory_action_create, memory_action_update, or memory_lesson_save.
compatibility: Needs AgentMemory.
---

# AgentMemory format

Write each memory, action, and lesson for a human who finds it in a list and has not seen this conversation. Start with a title, then give a short summary in plain words, and then the details that only an agent needs.

`memory_save` and `memory_lesson_save` have no title field. Make the first line of `content` the title, as `## <title> ##` without a period, and leave the next line empty.

AgentMemory shows the text as it is, so leave out all other Markdown, such as `**` and tables. Lists with `-` are fine.

## Memory

`content`:

```
## The staging database is reset every Monday morning ##

Data that you add to staging is gone after the weekend. Put test data that must stay in the seed file.

- The job is reset-staging in .github/workflows/staging.yml. It runs at 06:00 UTC.
- The seed file is db/seeds/staging.rb.
- Found on 2026-12-30, when the test accounts were missing.
```

- Title: one sentence that states the fact, not only its topic. Keep it under 75 characters, because AgentMemory cuts the title line at 80, including the `##`.
- Summary: one to three sentences that say what is true, and what to do about it.
- Details: paths, commands, links, and dates, one per line. Leave them out if there are none.

## Action

`memory_action_create` has a title field, so don't repeat the title in `description`.

`title`:

```
Keep the test accounts when staging is reset
```

`description`:

```
Testers lose their accounts every Monday, because the reset empties the whole staging database. Keep the accounts that are marked as test accounts.

Done when:
- The test accounts still exist after a reset.
- The tests pass.

Details:
- The job is reset-staging in .github/workflows/staging.yml.
- Don't change the production jobs.
```

- `title`: what to do, as an imperative sentence under 80 characters, without a period.
- `description`: the summary first, with the reason for the work. Then how to tell that it is done, and the details.
- `result` of `memory_action_update`: one short paragraph, because the viewer drops line breaks there. Start with the outcome, such as `Merged <URL>. The test accounts now survive a reset.`

## Lesson

Save one rule per lesson.

`content`:

```
## Check for open transactions before you run a migration on staging ##

The migration waits for every open transaction, and the whole app stops while it waits.

- bin/db-transactions lists the open transactions.
```

`context`:

```
Before every migration on staging. Learned on 2026-12-30, when a migration stopped staging for 20 minutes.
```

- `content`: the title is one sentence that states the rule. Keep the title line and the summary under 240 characters together, because `memory_smart_search` cuts the rest. Add details only if an agent needs them.
- `context`: one short paragraph that says when the rule applies and how you learned it. Put dates, versions, and pull requests here, not in `content`, because AgentMemory recognizes a lesson by its exact `content`.

## Update a memory

Save the whole new text with `memory_save`, in this format. AgentMemory replaces the old memory only when the two texts are almost the same. If `supersedes` in the reply doesn't list the id of the memory that you replaced, delete that memory with `memory_governance_delete`. Leave memories that you don't need to change in their old format.

## Confirm or change a lesson

- To confirm a lesson, save it again with the same `project` and the exact `content` from `memory_lesson_recall`, even if it is in an old format, such as a title without `##`. The reply then says `strengthened`. Any other text, even an added `##` or line break, creates a second lesson.
- To change a lesson, or only its `context`, first delete the old lesson with `memory_lesson_delete`. Then save the new one in this format, with the old lesson's `project`, `tags`, and `confidence`. Don't save first: if `content` stays the same, AgentMemory keeps the old `context`, and the delete removes the only copy.
