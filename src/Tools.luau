--!strict
-- Tools the model can call: filesystem + live game.
local Http = require("./Http")

local Tools = {}

export type ToolContext = {
	workspace: string,
}

export type Tool = {
	name: string,
	description: string,
	parameters: { [string]: any }, -- JSON schema
	run: (args: { [string]: any }, ctx: ToolContext) -> string,
}

local function resolve(ctx: ToolContext, path: string): string
	if string.sub(path, 1, 1) == "/" then
		return path
	end
	return ctx.workspace .. "/" .. path
end

local function fn(name: string): any
	return Http.executorFn(name)
end

local toolList: { Tool } = {}

local function add(t: Tool)
	table.insert(toolList, t)
end

add({
	name = "read_file",
	description = "Read a text file and return its contents.",
	parameters = {
		type = "object",
		properties = { path = { type = "string", description = "file path" } },
		required = { "path" },
	},
	run = function(args, ctx)
		local readfile = fn("readfile")
		if not readfile then
			return "error: executor has no readfile"
		end
		local ok, data = pcall(readfile, resolve(ctx, tostring(args.path)))
		if not ok then
			return "error: " .. tostring(data)
		end
		return tostring(data)
	end,
})

add({
	name = "write_file",
	description = "Create or overwrite a text file with the given content.",
	parameters = {
		type = "object",
		properties = {
			path = { type = "string" },
			content = { type = "string" },
		},
		required = { "path", "content" },
	},
	run = function(args, ctx)
		local writefile = fn("writefile")
		if not writefile then
			return "error: executor has no writefile"
		end
		local path = resolve(ctx, tostring(args.path))
		local ok, err = pcall(function()
			writefile(path, tostring(args.content))
		end)
		if not ok then
			return "error: " .. tostring(err)
		end
		return "ok: wrote " .. path
	end,
})

add({
	name = "list_dir",
	description = "List files in a directory.",
	parameters = {
		type = "object",
		properties = { path = { type = "string" } },
		required = { "path" },
	},
	run = function(args, ctx)
		local listfiles = fn("listfiles")
		if not listfiles then
			return "error: executor has no listfiles"
		end
		local ok, items = pcall(listfiles, resolve(ctx, tostring(args.path)))
		if not ok then
			return "error: " .. tostring(items)
		end
		local names = {}
		for _, item in ipairs(items or {}) do
			table.insert(names, tostring(item))
		end
		return table.concat(names, "\n")
	end,
})

add({
	name = "run_luau",
	description = "Execute Luau in the running game and return the result or error.",
	parameters = {
		type = "object",
		properties = { code = { type = "string" } },
		required = { "code" },
	},
	run = function(args)
		local chunk = loadstring(tostring(args.code))
		if not chunk then
			return "error: syntax error"
		end
		local results = table.pack(pcall(chunk))
		if not results[1] then
			return "error: " .. tostring(results[2])
		end
		local out = {}
		for i = 2, results.n do
			table.insert(out, tostring(results[i]))
		end
		return #out > 0 and table.concat(out, "\n") or "ok"
	end,
})

add({
	name = "game_info",
	description = "Return info about the running game: place id, job id, players, executor.",
	parameters = { type = "object", properties = {} },
	run = function()
		local players = #game:GetService("Players"):GetPlayers()
		local executor = (typeof(getexecutorname) == "function") and getexecutorname() or "unknown"
		return table.concat({
			"place_id: " .. tostring(game.PlaceId),
			"game_id: " .. tostring(game.GameId),
			"job_id: " .. tostring(game.JobId),
			"players: " .. tostring(players),
			"executor: " .. tostring(executor),
		}, "\n")
	end,
})

function Tools.all(): { Tool }
	return toolList
end

function Tools.byName(name: string): Tool?
	for _, t in toolList do
		if t.name == name then
			return t
		end
	end
	return nil
end

--- OpenAI-style tool schema array.
function Tools.schema(): { any }
	local out = {}
	for _, t in toolList do
		table.insert(out, {
			type = "function",
			["function"] = {
				name = t.name,
				description = t.description,
				parameters = t.parameters,
			},
		})
	end
	return out
end

return Tools
