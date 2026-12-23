-- Example: run this inside an executor with the BloxCode src folder in your workspace.
local BloxCode = require("BloxCode")

BloxCode.setup({
	apiKey = "sk-...", -- your API key
	baseUrl = "https://api.openai.com/v1", -- any OpenAI-compatible endpoint
	model = "gpt-4o-mini",
	workspace = "/sdcard/BloxCode",
})

-- The agent can create files in the workspace and run Luau in the game.
BloxCode.run("create a script that prints the player's position every second and save it as pos.luau")

-- Follow-up turns keep the conversation context:
-- BloxCode.run("now make it draw a trail instead")

-- Start a fresh conversation:
-- BloxCode.reset()
