--!strict
-- Conversation context with a character budget and on-disk persistence.
local Http = require("./Http")

local Context = {}
Context.__index = Context

export type Message = { role: string, content: string, [string]: any }

export type Options = {
	maxChars: number?,
	keepRecent: number?,
	path: string?,
}

local DEFAULTS: Options = { maxChars = 24000, keepRecent = 8, path = "BloxCode/session.json" }

function Context.new(opts: Options?)
	local self = setmetatable({}, Context)
	self.opts = table.clone(DEFAULTS)
	for k, v in pairs(opts or {}) do
		(self.opts :: any)[k] = v
	end
	self.list = {} :: { Message }
	return self
end

function Context:add(role: string, content: string, extra: { [string]: any }?): Message
	local msg: Message = { role = role, content = content }
	for k, v in pairs(extra or {}) do
		(msg :: any)[k] = v
	end
	table.insert(self.list, msg)
	return msg
end

function Context:chars(): number
	local n = 0
	for _, m in self.list do
		n += #tostring(m.content or "")
		local calls = m.tool_calls
		if calls then
			local ok, enc = pcall(Http.encode, calls)
			if ok then
				n += #enc
			end
		end
	end
	return n
end

function Context:usage(): (number, number)
	return self:chars(), self.opts.maxChars
end

--- Drops the oldest non-system messages until the budget fits.
function Context:trim()
	local keep = self.opts.keepRecent
	while self:chars() > self.opts.maxChars and #self.list > keep + 1 do
		table.remove(self.list, 2)
	end
end

function Context:messages(): { Message }
	return self.list
end

function Context:reset()
	self.list = {}
end

function Context:save(): (boolean, string)
	local writefile = Http.executorFn("writefile")
	if not writefile then
		return false, "executor has no writefile"
	end
	local ok, err = pcall(writefile, self.opts.path, Http.encode({ list = self.list }))
	return ok, ok and "session saved" or tostring(err)
end

function Context:load(): (boolean, string)
	local readfile = Http.executorFn("readfile")
	if not readfile then
		return false, "executor has no readfile"
	end
	local ok, data = pcall(readfile, self.opts.path)
	if not ok then
		return false, "no saved session"
	end
	local okDecode, decoded = pcall(Http.decode, data)
	if not okDecode or type(decoded) ~= "table" or type(decoded.list) ~= "table" then
		return false, "invalid session"
	end
	self.list = decoded.list
	return true, "session loaded"
end

--- Appends a note to the long-term memory file.
function Context:remember(text: string): (boolean, string)
	local readfile = Http.executorFn("readfile")
	local writefile = Http.executorFn("writefile")
	if not writefile then
		return false, "executor has no writefile"
	end
	local path = "BloxCode/memory.md"
	local old = ""
	if readfile then
		local ok, data = pcall(readfile, path)
		if ok then
			old = tostring(data)
		end
	end
	local ok, err = pcall(writefile, path, old .. "- " .. text .. "\n")
	return ok, ok and "remembered" or tostring(err)
end

--- Reads the long-term memory file.
function Context:memory(): string
	local readfile = Http.executorFn("readfile")
	if not readfile then
		return ""
	end
	local ok, data = pcall(readfile, "BloxCode/memory.md")
	return ok and tostring(data) or ""
end

return Context
