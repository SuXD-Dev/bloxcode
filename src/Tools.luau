--!strict
-- Tool registry, mirroring OpenCode's core tool set (https://github.com/sst/opencode).
-- Adapted to executor primitives: filesystem functions + Luau execution.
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

local function readText(path: string): (boolean, string)
	local readfile = fn("readfile")
	if not readfile then
		return false, "executor has no readfile"
	end
	local ok, data = pcall(readfile, path)
	return ok, tostring(data)
end

local function writeText(path: string, content: string): (boolean, string)
	local writefile = fn("writefile")
	if not writefile then
		return false, "executor has no writefile"
	end
	local ok, err = pcall(writefile, path, content)
	return ok, ok and ("wrote " .. path) or tostring(err)
end

-- Simple glob matcher: supports * ? ** and / semantics loosely.
local function globMatch(pattern: string, text: string): boolean
	local lp = 1
	local lt = 1
	local star = nil
	local mark = 1
	while lt <= #text do
		local pc = string.sub(pattern, lp, lp)
		local tc = string.sub(text, lt, lt)
		if pc == "*" then
			star = lp
			mark = lt
			lp += 1
		elseif pc == "?" or pc == tc then
			lp += 1
			lt += 1
		elseif star then
			lp = star + 1
			mark += 1
			lt = mark
		else
			return false
		end
	end
	while string.sub(pattern, lp, lp) == "*" do
		lp += 1
	end
	return lp > #pattern
end

local toolList: { Tool } = {}

local function add(t: Tool)
	table.insert(toolList, t)
end

add({
	name = "read",
	description = "Read a text file and return its contents.",
	parameters = {
		type = "object",
		properties = { path = { type = "string", description = "file path" } },
		required = { "path" },
	},
	run = function(args, ctx)
		local ok, data = readText(resolve(ctx, tostring(args.path)))
		if not ok then
			return "error: " .. data
		end
		return data
	end,
})

add({
	name = "write",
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
		return (writeText(resolve(ctx, tostring(args.path)), tostring(args.content)))
	end,
})

add({
	name = "edit",
	description = "Edit a text file by replacing an exact string. Fails if the string is not found exactly once (unless replace_all).",
	parameters = {
		type = "object",
		properties = {
			path = { type = "string" },
			old_string = { type = "string" },
			new_string = { type = "string" },
			replace_all = { type = "boolean" },
		},
		required = { "path", "old_string", "new_string" },
	},
	run = function(args, ctx)
		local path = resolve(ctx, tostring(args.path))
		local ok, content = readText(path)
		if not ok then
			return "error: " .. content
		end
		local old = tostring(args.old_string)
		local new = tostring(args.new_string)
		if old == "" then
			return "error: old_string is empty"
		end
		if args.replace_all then
			local count = 0
			local out = string.gsub(content, (string.gsub(old, "[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0")), function()
				count += 1
				return new
			end)
			if count == 0 then
				return "error: old_string not found"
			end
			writeText(path, out)
			return "replaced " .. count .. " occurrence(s)"
		end
		local first = string.find(content, old, 1, true)
		if not first then
			return "error: old_string not found"
		end
		local second = string.find(content, old, first + #old, true)
		if second then
			return "error: old_string found more than once; add context or set replace_all"
		end
		local updated = string.sub(content, 1, first - 1) .. new .. string.sub(content, first + #old)
		writeText(path, updated)
		return "edited " .. path
	end,
})

add({
	name = "list",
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
	name = "glob",
	description = "Find files whose path matches a glob pattern (e.g. **/*.luau), searching from the workspace.",
	parameters = {
		type = "object",
		properties = {
			pattern = { type = "string" },
			path = { type = "string", description = "directory to search (default workspace)" },
		},
		required = { "pattern" },
	},
	run = function(args, ctx)
		local listfiles = fn("listfiles")
		if not listfiles then
			return "error: executor has no listfiles"
		end
		local root = resolve(ctx, tostring(args.path or ctx.workspace))
		local pattern = tostring(args.pattern)
		local found = {}
		local function walk(dir: string, depth: number)
			if depth > 6 or #found >= 200 then
				return
			end
			local ok, items = pcall(listfiles, dir)
			if not ok then
				return
			end
			for _, item in ipairs(items or {}) do
				local item = tostring(item)
				local full = dir .. "/" .. item
				if string.find(item, ".", 1, true) then
					if globMatch(pattern, full) or globMatch(pattern, item) then
						table.insert(found, full)
					end
				else
					walk(full, depth + 1)
				end
			end
		end
		walk(root, 0)
		return #found > 0 and table.concat(found, "\n") or "no matches"
	end,
})

add({
	name = "grep",
	description = "Search file contents for a Lua pattern inside the workspace (bounded).",
	parameters = {
		type = "object",
		properties = {
			pattern = { type = "string" },
			path = { type = "string", description = "directory (default workspace)" },
		},
		required = { "pattern" },
	},
	run = function(args, ctx)
		local listfiles = fn("listfiles")
		if not listfiles then
			return "error: executor has no listfiles"
		end
		local root = resolve(ctx, tostring(args.path or ctx.workspace))
		local pat = tostring(args.pattern)
		local out = {}
		local scanned = 0
		local function walk(dir: string, depth: number)
			if depth > 4 or scanned > 80 or #out >= 100 then
				return
			end
			local ok, items = pcall(listfiles, dir)
			if not ok then
				return
			end
			for _, item in ipairs(items or {}) do
				local item = tostring(item)
				local full = dir .. "/" .. item
				if string.find(item, ".", 1, true) then
					if not string.match(item, "%.%a%a%a?%a?$") or string.match(item, "%.lua[u]?$") or string.match(item, "%.txt$") or string.match(item, "%.json$") then
						scanned += 1
						local okRead, data = readText(full)
						if okRead and #data < 200000 then
							local lineNo = 0
							for line in string.gmatch(data, "[^\n]*") do
								lineNo += 1
								local okMatch = pcall(string.match, line, pat)
								if okMatch and string.match(line, pat) then
									table.insert(out, string.format("%s:%d: %s", full, lineNo, string.sub(line, 1, 140)))
								end
							end
						end
					else
						walk(full, depth + 1)
					end
				else
					walk(full, depth + 1)
				end
			end
		end
		walk(root, 0)
		return #out > 0 and table.concat(out, "\n") or "no matches"
	end,
})

add({
	name = "bash",
	description = "Execute Luau in the running game (executor shell) and return the result or error.",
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

local todos: { any } = {}

add({
	name = "todowrite",
	description = "Create or update the todo list for this session. Sends the full list every call; it replaces the previous one.",
	parameters = {
		type = "object",
		properties = {
			todos = {
				type = "array",
				items = {
					type = "object",
					properties = {
						content = { type = "string" },
						status = { type = "string", enum = { "pending", "in_progress", "completed", "cancelled" } },
					},
					required = { "content", "status" },
				},
			},
		},
		required = { "todos" },
	},
	run = function(args)
		todos = args.todos or {}
		local lines = {}
		for _, t in ipairs(todos) do
			local mark = t.status == "completed" and "[x]" or (t.status == "in_progress" and "[>]" or "[ ]")
			table.insert(lines, mark .. " " .. tostring(t.content))
		end
		return #lines > 0 and table.concat(lines, "\n") or "todo list cleared"
	end,
})

add({
	name = "game_info",
	description = "Return info about the running game: place id, job id, players, executor.",
	parameters = { type = "object" },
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
