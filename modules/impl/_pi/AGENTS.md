# Pi's own notes

## Other AI agents you may use
The user (Dinosaur) allows you to run these two CLI agents through `bash` (noted 2026-12-22, both tested on host `nixos`):

- **Antigravity** (`agy`): `agy -p "<task>" --model <id> --mode plan --sandbox`. Model ids: `agy models`; remaining quota: `agy usage`.
- **Claude Code** (`claude`): `claude -p --model <id> --permission-mode plan "<task>" </dev/null`.

How to use them:
- They are separate programs, not Pi subagents, and see nothing of the conversation: put the whole context in the task, and tell them to read the project's `AGENTS.md`.
- The commands above are read-only (plan mode): reviews, second opinions, analysis. For edits, give the agent its own git worktree and check its diff yourself.
- Do not pass `--dangerously-skip-permissions` or `--permission-mode bypassPermissions` unless the user asks for it.
- The task and the files they read go to the model's provider: never include secrets.
- Choosing a model: the `model-routing` skill, where it is available.
