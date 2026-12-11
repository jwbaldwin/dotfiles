local M = {}

local cached_path = nil

local function login_path()
	if cached_path ~= nil then
		return cached_path
	end
	local r = rex.exec({ "/bin/zsh", "-lic", 'printf "%s" "$PATH"' }, { timeout = 10 })
	if r and r.ok and r.stdout and r.stdout ~= "" then
		cached_path = r.stdout
	end
	return cached_path
end

local function with_login_env(opts)
	local merged = {}
	if opts then
		for k, v in pairs(opts) do
			merged[k] = v
		end
	end
	local path = login_path()
	if path then
		local env = {}
		if merged.env then
			for k, v in pairs(merged.env) do
				env[k] = v
			end
		end
		if env.PATH == nil then
			env.PATH = path
		end
		merged.env = env
	end
	return merged
end

local function to_argv(argv)
	local cmd = {}
	for _, arg in ipairs(argv) do
		cmd[#cmd + 1] = tostring(arg)
	end
	return cmd
end

function M.read_file(path)
	local f = io.open(path, "r")
	if not f then
		return nil
	end
	local content = f:read("*a")
	f:close()
	return content
end

function M.find_floating_layer(label)
	local view = rex.session.view({})
	if not view or not view.windows then
		return nil
	end

	local ordered = {}
	for _, w in ipairs(view.windows) do
		if w.window_id == view.active_window_id then
			table.insert(ordered, 1, w)
		else
			ordered[#ordered + 1] = w
		end
	end

	for _, w in ipairs(ordered) do
		for _, layer in ipairs(w.layers or {}) do
			if layer.kind == "floating" then
				for _, block in ipairs(layer.blocks or {}) do
					if block.label == label then
						return layer
					end
				end
			end
		end
	end
	return nil
end

function M.open(label, program, bounds, opts)
	local existing = M.find_floating_layer(label)
	if existing then
		if opts and opts.replace then
			rex.session.close_layer({ layer_id = existing.layer_id })
		else
			local _, err = rex.session.set_layer_state({
				layer_id = existing.layer_id,
				state = "normal",
				focus = true,
			})
			if err ~= nil then
				error(err, 0)
			end
			return
		end
	end

	local block_opts
	if type(program) == "table" then
		local path = login_path()
		block_opts = {
			command = to_argv(program),
			shell = "none",
		}
		if path then
			block_opts.env = { PATH = path }
		end
	else
		block_opts = {
			command = { "/bin/zsh", "-lic", program },
			shell = "none",
		}
	end

	local _, err = rex.session.new_layer({
		bounds = bounds,
		focus = true,
		layout = rex.layout.block({
			flavor = "com.superlogical.terminal.shell",
			label = label,
			options = block_opts,
		}),
	})
	if err ~= nil then
		error(err, 0)
	end
end

function M.exec_zsh(argv, opts)
	local options = with_login_env(opts or { timeout = 25 })
	if options.timeout == nil then
		options.timeout = 25
	end
	local r, err = rex.exec(to_argv(argv), options)
	if r == nil then
		error(err, 0)
	end
	if not r.ok then
		local detail = (r.stderr and r.stderr ~= "" and r.stderr) or r.stdout or ("exit " .. tostring(r.code))
		error(detail:gsub("%s+$", ""), 0)
	end
	return r.stdout
end

function M.start_zsh(argv, opts)
	local options = with_login_env(opts or { detach = true })
	if options.detach == nil then
		options.detach = true
	end
	local handle, err = rex.exec.start(to_argv(argv), options)
	if handle == nil then
		error(err, 0)
	end
	return handle
end

function M.shell_quote(text)
	return "'" .. tostring(text):gsub("'", "'\\''") .. "'"
end

return M
