# BloxCode

> A Luau port of [OpenCode](https://github.com/sst/opencode) for Roblox executors - same agent design (tools, sessions, system prompt), rewritten in Luau. Credits to SST Inc. and the OpenCode contributors (MIT), see NOTICE.

An OpenCode-style AI coding agent for Luau/Roblox, written in Luau and running inside Roblox script executors.

BloxCode lets you talk to an LLM from inside the executor and lets the model work on real files and on the live game:

- read, write and list files through the executor's filesystem API (`readfile`, `writefile`, `listfiles`)
- run Luau in the game (`loadstring`) to inspect or change the DataModel
- multi-turn tool calling loop over any OpenAI-compatible chat API
- tiny and dependency-free: a handful of Luau modules

## Install

Drop the `src` folder in your executor workspace (or paste `src/BloxCode.luau` plus the other modules into one script) and require it:

```lua
local BloxCode = require("BloxCode")

BloxCode.setup({
    apiKey = "sk-...",                       -- your key
    baseUrl = "https://api.openai.com/v1",   -- any OpenAI-compatible endpoint
    model = "gpt-4o-mini",
})

BloxCode.prompt("write a script that makes the player fly and save it to fly.luau")
```

Inside the executor command bar, `BloxCode.prompt(...)` runs the whole agent loop synchronously and prints the model's steps to the console.

## How it works

1. `BloxCode.prompt(text)` appends your message to the conversation.
2. The conversation, plus a tool schema, is sent to `POST {baseUrl}/chat/completions`.
3. If the model asks for tools, BloxCode runs them (file I/O or Luau in game) and sends the results back.
4. This repeats until the model answers without tool calls, or `maxSteps` is reached.

## Tools exposed to the model

| Tool | What it does |
| --- | --- |
| `read_file` | read a text file |
| `write_file` | create/overwrite a text file |
| `list_dir` | list a directory |
| `run_luau` | execute Luau in the game with `loadstring` |
| `game_info` | place id, job id, player count, executor name |

## GUI, memory and context

`BloxCode.openUI()` opens an in-game window (CoreGui via `gethui`) with a transcript, an input box and a status line.

Slash commands in the input box:

| Command | Effect |
| --- | --- |
| `/reset` | clears the conversation |
| `/save` | saves the conversation to `BloxCode/session.json` |
| `/load` | restores the saved conversation |
| `/remember <text>` | appends a fact to `BloxCode/memory.md` |
| `/status` | model and context usage |

Context is kept under a character budget (`Context` module): oldest messages are dropped once `maxChars` is exceeded, and the long-term memory file is injected into the system prompt on every turn.

## Config

```lua
BloxCode.setup({
    apiKey = "...",       -- required
    baseUrl = "...",      -- default https://api.openai.com/v1
    model = "...",        -- default gpt-4o-mini
    maxSteps = 12,        -- tool rounds per prompt
    temperature = 0.2,
    workspace = "/sdcard/BloxCode",
    system = "optional extra system instructions",
})
```

`workspace` is the root used to resolve relative paths; it defaults to `/sdcard/BloxCode` and is created on first write.

## Notes

- Needs an executor with `http_request`, `loadstring`, `readfile`, `writefile` and `listfiles` (most modern executors have them).
- The API key is only kept in memory of the running script; nothing is written to disk by BloxCode itself.
- Luau only: uses `continue`, string interpolation and typed tables.

## License

MIT
