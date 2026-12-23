--!strict
-- BloxCode: an OpenCode-style AI coding agent for Luau/Roblox.
local Http = require("./Http")
local Tools = require("./Tools")
local Prompt = require("./Prompt")

local BloxCode = {}

export type Config = {
	apiKey: string?,
	baseUrl: string?,
	model: string?,
	maxSteps: number?,
	temperature: number?,
	workspace: string?,
	system: string?,
}

local config = {
	apiKey = "",
	baseUrl = "https://api.openai.com/v1",
	model = "gpt-4o-mini",
	maxSteps = 12,
	temperature = 0.2,
	workspace = "/sdcard/BloxCode",
	system = "",
}

local messages: { any } = {}

function BloxCode.setup(cfg: Config)
	for key, value in pairs(cfg :: any) do
		if value ~= nil then
			(config :: any)[key] = value
		end
	end
	local makefolder = Http.executorFn("makefolder")
	if makefolder then
		pcall(makefolder, config.workspace)
	end
end

function BloxCode.getConfig()
	return config
end

function BloxCode.reset()
	messages = {}
end

local function add(role: string, content: string, extra: { [string]: any }?)
	local message: { [string]: any } = { role = role, content = content }
	if extra then
		for key, value in pairs(extra) do
			message[key] = value
		end
	end
	table.insert(messages, message)
	return message
end

local function callModel(): (boolean, any)
	local payload = {
		model = config.model,
		temperature = config.temperature,
		messages = messages,
		tools = Tools.schema(),
	}
	return Http.json({
		url = config.baseUrl .. "/chat/completions",
		method = "POST",
		headers = { Authorization = "Bearer " .. config.apiKey },
		body = Http.encode(payload),
	})
end

local function firstLine(text: string): string
	local line = string.match(text, "^[^\n]*") or text
	if #line > 160 then
		line = string.sub(line, 1, 160) .. "..."
	end
	return line
end

--- Sends a prompt to the model and runs the tool loop. Returns the final text.
function BloxCode.prompt(text: string): string?
	if #messages == 0 then
		add("system", Prompt.build(config))
	end
	add("user", text)

	for _ = 1, config.maxSteps do
		local ok, decoded = callModel()
		if not ok then
			local detail = typeof(decoded) == "table" and Http.encode(decoded) or tostring(decoded)
			warn("[BloxCode] request failed: " .. detail)
			return nil
		end
		local choice = decoded and decoded.choices and decoded.choices[1]
		local message = choice and choice.message
		if not message then
			warn("[BloxCode] empty response")
			return nil
		end

		local toolCalls = message.tool_calls
		if toolCalls and #toolCalls > 0 then
			add("assistant", tostring(message.content or ""), { tool_calls = toolCalls })
			for _, call in ipairs(toolCalls) do
				local name = tostring(call["function"].name)
				local argsText = tostring(call["function"].arguments or "{}")
				local okArgs, args = pcall(Http.decode, argsText)
				local tool = Tools.byName(name)
				local result: string
				if tool and okArgs then
					local okRun, runResult = pcall(tool.run, args, { workspace = config.workspace })
					result = okRun and tostring(runResult) or ("error: " .. tostring(runResult))
				elseif not tool then
					result = "error: unknown tool " .. name
				else
					result = "error: bad arguments: " .. tostring(args)
				end
				print(string.format("[BloxCode] %s -> %s", name, firstLine(result)))
				add("tool", result, { tool_call_id = call.id })
			end
			continue
		end

		local content = tostring(message.content or "")
		add("assistant", content)
		return content
	end

	warn("[BloxCode] max steps reached without a final answer")
	return nil
end

--- Runs a prompt and prints the answer to the console.
function BloxCode.run(text: string): string?
	local answer = BloxCode.prompt(text)
	if answer then
		print("[BloxCode] " .. answer)
	end
	return answer
end

return BloxCode
