local M = {}

local cached_session_id

local function navigate_via_socket(direction)
	local ok, rpc = pcall(require, "rex-nvim.rpc")
	if not ok then
		return false
	end

	if not cached_session_id then
		local sid, err = rpc.session()
		if not sid then
			return false, err
		end
		cached_session_id = sid
	end

	local _, err = rpc.call(cached_session_id, "client.action", {
		action = "navigate",
		args = { direction = direction },
		session_id = cached_session_id,
		block_id = vim.env.REX_BLOCK,
		origin = "api",
	})
	if err then
		cached_session_id = nil
		return false, err
	end
	return true
end

local function navigate_via_cli(direction)
	vim.system(
		{ "rex", "do", "navigate", "direction=" .. direction },
		{ text = true },
		vim.schedule_wrap(function(result)
			if result.code ~= 0 then
				vim.notify(vim.trim(result.stderr), vim.log.levels.ERROR, { title = "Rex navigation" })
			end
		end)
	)
end

function M.setup()
	if not vim.env.REX_BLOCK then
		return
	end

	for key, direction in pairs({ h = "left", j = "down", k = "up", l = "right" }) do
		vim.keymap.set("n", "<C-" .. key .. ">", function()
			local previous_window = vim.api.nvim_get_current_win()
			vim.cmd("wincmd " .. key)
			if vim.api.nvim_get_current_win() ~= previous_window then
				return
			end

			if vim.env.REX_SERVER then
				local ok = navigate_via_socket(direction)
				if ok then
					return
				end
			end

			navigate_via_cli(direction)
		end, { silent = true, desc = "Navigate " .. direction })
	end
end

return M
