--!strict
-- Minimal HTTP client for executor environments.
local HttpService = game:GetService("HttpService")

local Http = {}

export type Request = {
	url: string,
	method: string?,
	headers: { [string]: string }?,
	body: string?,
}

export type Response = {
	ok: boolean,
	status: number,
	body: string,
}

local function executorFn(name: string): (any)?
	local genv = (typeof(getgenv) == "function") and getgenv() or nil
	if genv and typeof(genv[name]) == "function" then
		return genv[name]
	end
	if typeof(_G) == "table" and typeof(rawget(_G, name)) == "function" then
		return rawget(_G, name)
	end
	return nil
end

function Http.executorFn(name: string): (any)?
	return executorFn(name)
end

--- Sends a request and returns a normalized response.
function Http.request(req: Request): Response
	local httpRequest = executorFn("http_request")
	if httpRequest then
		local res = httpRequest({
			Url = req.url,
			Method = req.method or "GET",
			Headers = req.headers or {},
			Body = req.body,
		})
		local status = tonumber(res.StatusCode) or 0
		return {
			ok = status >= 200 and status < 300,
			status = status,
			body = tostring(res.Body or ""),
		}
	end

	if (req.method or "GET") ~= "GET" then
		error("this executor has no http_request; only GET works")
	end
	local ok, body = pcall(function()
		return game:HttpGet(req.url, true)
	end)
	if not ok then
		return { ok = false, status = 0, body = tostring(body) }
	end
	return { ok = true, status = 200, body = tostring(body) }
end

--- Sends a JSON body and decodes the JSON response.
function Http.json(req: Request): (boolean, any)
	local headers = table.clone(req.headers or {})
	headers["Content-Type"] = headers["Content-Type"] or "application/json"
	local res = Http.request({
		url = req.url,
		method = req.method,
		headers = headers,
		body = req.body,
	})
	local ok, decoded = pcall(function()
		return HttpService:JSONDecode(res.body)
	end)
	if not ok then
		return false, res.body
	end
	return res.ok, decoded
end

function Http.encode(value: any): string
	return HttpService:JSONEncode(value)
end

function Http.decode(text: string): any
	return HttpService:JSONDecode(text)
end

return Http
