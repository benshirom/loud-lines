# 0001: Local paths and agent files

Date: 2026-12-17. Status: accepted.

## Local paths
- The project moved from `C:\Program Files\loud line` to `C:\dev\loud-lines`.
  Reason: `Program Files` is protected and the path had a space.
- The Windows user folder has a Hebrew name. Android Gradle tooling is known to break
  on non-ASCII paths, so caches are moved out of it:
  Flutter SDK `C:\dev\flutter`, `PUB_CACHE=C:\dev\pub-cache`, `GRADLE_USER_HOME=C:\dev\gradle`.

## Agent files
- Frontmatter fields were checked against https://code.claude.com/docs/en/sub-agents on 2026-12-17:
  `name`, `description`, `tools`, `model`, `effort`, `isolation` are valid.
  `model` accepts `sonnet`, `opus`, `haiku`, `fable`. `isolation` accepts only `worktree`.
- Change from the plan: `PowerShell` was added to the tools of builder, reviewer, runner and expert,
  because this machine runs Windows and the shell tool there is PowerShell.
- A per-call `model` overrides the file, so calls never pass `model` (plan 7A guard 5).
