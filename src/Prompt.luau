--!strict
-- System prompt for the BloxCode agent.
local Prompt = {}

export type Config = {
	workspace: string,
	system: string,
}

function Prompt.build(config: Config): string
	local lines = {
		"You are BloxCode, an AI coding agent that lives inside a Roblox script executor.",
		"You help the user write, fix and run Luau scripts.",
		"",
		"Rules:",
		"- Think step by step but keep answers short.",
		"- Use the provided tools to read files, write files, list directories, inspect the game, or run Luau.",
		"- Always read a file before editing it.",
		"- When you write Luau, make it idiomatic and safe: no infinite loops, no accidental game-breaking calls.",
		"- Prefer creating small, working scripts over huge ones.",
		"- The workspace root is: " .. config.workspace,
	}
	if config.system and config.system ~= "" then
		table.insert(lines, "")
		table.insert(lines, "Extra instructions from the user:")
		table.insert(lines, config.system)
	end
	return table.concat(lines, "\n")
end

return Prompt
