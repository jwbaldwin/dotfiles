-- let cmd+s save
rex.bind("cmd+s", "com.superlogical.terminal.write", { data = "\019" })

dofile(os.getenv("HOME") .. "/repos/projects/rex-res/lua/plugin.lua").setup({
	prefix = false,
})

local terminal = "com.superlogical.terminal"
local editors = { vi = true, vim = true, nvim = true, view = true, vimx = true }
local keys = { left = "ctrl+h", right = "ctrl+l", up = "ctrl+k", down = "ctrl+j" }
-- Rex can't report the app's tab style, so keep this in sync with Toggle Tab Style.
local tab_style = "vertical" -- "horizontal" when tabs are on top
local tab_actions = tab_style == "vertical" and { up = "client.tab.previous", down = "client.tab.next" }
	or { left = "client.tab.previous", right = "client.tab.next" }

local function is_passthrough_foreground()
	local process = rex.block.call(terminal, "process", {})
	local name = process and process.foreground and process.foreground.name:lower() or ""
	local editor = name:gsub("^g", ""):gsub("diff$", "")
	return editors[editor] or name:find("fzf", 1, true) ~= nil
end

local function find_app_client(block_id)
	if block_id then
		local desc = rex.session.describe_block({ block_id = block_id })
		if desc and desc.block and desc.block.owner then
			return desc.block.owner
		end
	end
	local listed = rex.session.list_clients({})
	if listed and listed.clients then
		for _, client in ipairs(listed.clients) do
			if client.info and client.info.kind == "app" then
				return client.client_id
			end
		end
	end
	return nil
end

local function navigate_focus(ctx, direction)
	assert(keys[direction], "Unknown navigation direction")
	local focused = assert(rex.session.focus_block({ block_id = ctx.block_id }))
	local moved = assert(rex.session.focus_direction({ direction = direction, wrap = false }))
	local tab_action = tab_actions[direction]
	if moved.revision == focused.revision and tab_action then
		if ctx.origin == "key" then
			rex.client.queue(tab_action)
		else
			local app_client = find_app_client(ctx.block_id)
			if app_client then
				assert(rex.call("client.perform", { client_id = app_client, action = tab_action }))
			else
				rex.client.queue(tab_action)
			end
		end
	end
end

-- This is the c-hjkl navigation that lets me move between panes and tabs
rex.action({
	name = "navigate",
	title = "Move between Rex panes and tabs, seamlesly",
	args = { direction = "string" },
	repeats = true,
	run = function(ctx, args)
		navigate_focus(ctx, args.direction)
	end,
})

for direction, key in pairs(keys) do
	rex.bind(key, function(ctx)
		if is_passthrough_foreground() then
			return false
		end
		navigate_focus(ctx, direction)
		return true
	end)
end

rex.action({
	name = "open_pi",
	title = "Open Pi in a new tab",
	run = function(ctx)
		local process = assert(rex.block.call(terminal, "process", {}))
		local cwd = process.foreground and process.foreground.cwd
		if not cwd then
			cwd = assert(rex.block.call(terminal, "pwd", {})).pwd
		end
		assert(cwd, "The focused terminal has no working directory")

		local window = assert(rex.session.new_window({
			layout = rex.layout.block({
				flavor = terminal .. ".shell",
				options = {
					-- Load your PATH and keep the shell so Rex can identify Pi.
					command = { "/bin/zsh", "-lic", "pi" },
					shell = "none",
					cwd = cwd,
				},
			}),
		}))
		-- A queued client action runs before the app has received the new tab, so select it from a separate process.
		assert(rex.exec.start({
			os.getenv("HOME") .. "/.local/bin/rex",
			"--client",
			ctx.client_id,
			"do",
			"session.select",
			"session_id=" .. ctx.session_id,
			"window_id=" .. window.window_id,
		}, { detach = true }))
	end,
})

-- Same prefix as tmux, so Ctrl+A twice sends one to the terminal (Neovim's increment, shell's line start).
rex.bind("ctrl+a>p", "open_pi")
rex.bind("ctrl+a>ctrl+a", "pane.send_key", { key = "ctrl+a" })

require("panels.reviews")
require("panels.timers")
require("mentioned_files")
