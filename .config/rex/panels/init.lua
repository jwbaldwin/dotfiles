local M = {}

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

	local _, err = rex.session.new_layer({
		bounds = bounds,
		focus = true,
		layout = rex.layout.block({
			flavor = "com.superlogical.terminal.shell",
			label = label,
			options = {
				-- A login, interactive zsh loads mise, so glab, jq, fzf, uv, and pi are on PATH.
				command = { "/bin/zsh", "-lic", program },
				shell = "none",
			},
		}),
	})
	if err ~= nil then
		error(err, 0)
	end
end

local function zsh_argv(argv)
	local cmd = { "/bin/zsh", "-lic", 'exec "$@"', "zsh" }
	for _, arg in ipairs(argv) do
		cmd[#cmd + 1] = tostring(arg)
	end
	return cmd
end

function M.exec_zsh(argv, opts)
	local r, err = rex.exec(zsh_argv(argv), opts or { timeout = 25 })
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
	local options = opts or { detach = true }
	if options.detach == nil then
		options.detach = true
	end
	local handle, err = rex.exec.start(zsh_argv(argv), options)
	if handle == nil then
		error(err, 0)
	end
	return handle
end

function M.shell_quote(text)
	return "'" .. tostring(text):gsub("'", "'\\''") .. "'"
end

return M
