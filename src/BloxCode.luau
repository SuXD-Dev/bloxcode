--!strict
-- BloxCode: an OpenCode-style AI coding agent for Luau/Roblox.
local Http = require("./Http")
local Tools = require("./Tools")
local Prompt = require("./Prompt")
local Context = require("./Context")
local UI = require("./UI")

local BloxCode = {}

export type Config = {
	apiKey: string?,
	baseUrl: string?,
	model: string?,
	maxSteps: number?,
	temperature: number?,
	workspace: string?,
	system: string?,
	onEvent: ((string, any, any) -> ())?,
}

local config = {
	apiKey = "",
	baseUrl = "https://api.openai.com/v1",
	model = "gpt-4o-mini",
	maxSteps = 12,
	contextLimit = 24000,
	temperature = 0.2,
	workspace = "BloxCode",
	system = "",
	onEvent = nil :: ((string, any, any) -> ())?,
}

local ctx = Context.new()
local ui: any = nil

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

function BloxCode.context()
	return ctx
end

function BloxCode.reset()
	ctx:reset()
end

local function emit(kind: string, a: any, b: any)
	if config.onEvent then
		pcall(config.onEvent, kind, a, b)
	end
end

local function systemMessage(): string
	local base = Prompt.build(config)
	local memory = ctx:memory()
	if memory ~= "" then
		base = base .. "\n\nLong-term memory (from previous sessions):\n" .. memory
	end
	return base
end

local function refreshSystem()
	local msgs = ctx:messages()
	if #msgs > 0 and msgs[1].role == "system" then
		msgs[1].content = systemMessage()
	end
end

local function callModel(): (boolean, any)
	local payload = {
		model = config.model,
		temperature = config.temperature,
		messages = ctx:messages(),
		tools = Tools.schema(),
	}
	return Http.json({
		url = config.baseUrl .. "/chat/completions",
		method = "POST",
		headers = { Authorization = "Bearer " .. config.apiKey },
		body = Http.encode(payload),
	})
end

--- Summarizes older messages with the model when context is over budget.
function BloxCode.compact(): boolean
	local msgs = ctx:messages()
	if #msgs < 6 then
		return false
	end
	local keep = 4
	local old = {}
	for i = 2, #msgs - keep do
		table.insert(old, msgs[i])
	end
	if #old == 0 then
		return false
	end
	local req = {
		model = config.model,
		temperature = 0.1,
		messages = {
			{
				role = "system",
				content = "Summarize this coding-agent conversation so it can continue with less context. Keep decisions, file paths, errors and open tasks. Max 300 words.",
			},
			{ role = "user", content = string.sub(Http.encode(old), 1, 40000) },
		},
	}
	local ok, decoded = Http.json({
		url = config.baseUrl .. "/chat/completions",
		method = "POST",
		headers = { Authorization = "Bearer " .. config.apiKey },
		body = Http.encode(req),
	})
	if not ok then
		return false
	end
	local message = decoded and decoded.choices and decoded.choices[1] and decoded.choices[1].message
	local summary = message and message.content
	if not summary then
		return false
	end
	local recent = {}
	for i = #msgs - keep + 1, #msgs do
		table.insert(recent, msgs[i])
	end
	local system = msgs[1]
	ctx:reset()
	ctx:add("system", system.content)
	ctx:add("user", "[Previous conversation summary]\n" .. tostring(summary))
	for _, m in ipairs(recent) do
		table.insert(ctx:messages(), m)
	end
	emit("tool", "compact", "context summarized")
	return true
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
	if #ctx:messages() == 0 then
		ctx:add("system", systemMessage())
	end
	refreshSystem()
	if ctx:chars() > config.contextLimit then
		BloxCode.compact()
	end
	ctx:add("user", text)
	emit("user", text)

	for _ = 1, config.maxSteps do
		ctx:trim()
		local ok, decoded = callModel()
		if not ok then
			local detail = typeof(decoded) == "table" and Http.encode(decoded) or tostring(decoded)
			emit("error", "request failed: " .. detail)
			return nil
		end
		local choice = decoded and decoded.choices and decoded.choices[1]
		local message = choice and choice.message
		if not message then
			emit("error", "empty response")
			return nil
		end

		local toolCalls = message.tool_calls
		if toolCalls and #toolCalls > 0 then
			ctx:add("assistant", tostring(message.content or ""), { tool_calls = toolCalls })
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
				emit("tool", name, firstLine(result))
				ctx:add("tool", result, { tool_call_id = call.id })
			end
			continue
		end

		local content = tostring(message.content or "")
		ctx:add("assistant", content)
		emit("assistant", content)
		return content
	end

	emit("error", "max steps reached without a final answer")
	return nil
end

--- Runs a prompt, printing everything to the console.
function BloxCode.run(text: string): string?
	local previous = config.onEvent
	config.onEvent = function(kind, a, b)
		if previous then
			previous(kind, a, b)
		end
		if kind == "assistant" then
			print("[BloxCode] " .. tostring(a))
		elseif kind == "tool" then
			print(string.format("[BloxCode] %s -> %s", tostring(a), tostring(b)))
		elseif kind == "error" then
			warn("[BloxCode] " .. tostring(a))
		end
	end
	local answer = BloxCode.prompt(text)
	config.onEvent = previous
	return answer
end

--- Opens the in-game GUI. Returns the UI object.
function BloxCode.openUI()
	if ui then
		return ui
	end
	ui = UI.new(function(text)
		task.spawn(function()
			BloxCode.run(text)
		end)
	end, function(command)
		local cmd, rest = string.match(command, "^(%S+)%s*(.*)$")
		if cmd == "/reset" then
			ctx:reset()
			ui:append("tool", "conversation reset")
		elseif cmd == "/save" then
			local _, msg = ctx:save()
			ui:append("tool", msg)
		elseif cmd == "/load" then
			local _, msg = ctx:load()
			ui:append("tool", msg)
		elseif cmd == "/remember" then
			local _, msg = ctx:remember(rest)
			ui:append("tool", msg)
		elseif cmd == "/status" then
			local used, max = ctx:usage()
			ui:append("tool", string.format("model=%s context=%d/%d", config.model, used, max))
		else
			ui:append("tool", "unknown command: " .. tostring(cmd))
		end
	end)
	config.onEvent = function(kind, a, b)
		if kind == "user" then
			return
		elseif kind == "assistant" then
			ui:append("assistant", tostring(a))
		elseif kind == "tool" then
			ui:append("tool", string.format("%s -> %s", tostring(a), tostring(b)))
		elseif kind == "error" then
			ui:append("error", tostring(a))
		end
	end
	return ui
end

return BloxCode
