local panels = require("panels")

local REVIEW_STATE = os.getenv("HOME") .. "/repos/personal/agent-automations/review-queue/state"
local REPO_NICKNAMES = {
	["ai-command-center"] = "aicc",
	["service-graylog"] = "graylog",
	["avro-schemas"] = "avro",
	["pii-tracking"] = "pii",
}

local function short_ref_for(full_ref)
	local last = full_ref:match("[^/]+$") or full_ref
	local repo, iid = last:match("^(.-)!(.*)$")
	if not repo then
		return last
	end
	return (REPO_NICKNAMES[repo] or repo) .. "!" .. iid
end

local function read_first_line(path)
	local f = io.open(path, "r")
	if not f then
		return nil
	end
	local line = f:read("*l")
	f:close()
	if line and line ~= "" then
		return line
	end
	return nil
end

local function load_queue_local()
	local qraw = panels.read_file(REVIEW_STATE .. "/queue.json")
	if not qraw or qraw == "" then
		return nil
	end
	local ok, queue = pcall(rex.json.decode, qraw)
	if not ok or type(queue) ~= "table" or #queue == 0 then
		return nil
	end

	local opened = {}
	local opened_raw = panels.read_file(REVIEW_STATE .. "/opened")
	if opened_raw then
		for line in opened_raw:gmatch("[^\n]+") do
			opened[line] = true
		end
	end

	local flags = {}
	local flags_raw = panels.read_file(REVIEW_STATE .. "/flags.json")
	if flags_raw and flags_raw ~= "" then
		local fok, fval = pcall(rex.json.decode, flags_raw)
		if fok and type(fval) == "table" then
			flags = fval
		end
	end

	local tabs = {}
	local tabs_raw = panels.read_file(REVIEW_STATE .. "/tabs.json")
	if tabs_raw and tabs_raw ~= "" then
		local tok, tval = pcall(rex.json.decode, tabs_raw)
		if tok and type(tval) == "table" then
			tabs = tval
		end
	end

	local flagged_items, normal_items = {}, {}
	for _, mr in ipairs(queue) do
		local ref = mr.references and mr.references.full
		if ref then
			local brief_gist = read_first_line(REVIEW_STATE .. "/briefs/" .. ref:gsub("[/!]", "_") .. ".md")
			local flag_reason = flags[ref]
			local entry = {
				ref = ref,
				short_ref = short_ref_for(ref),
				url = mr.web_url,
				title = mr.title,
				author = mr.author and mr.author.username or "",
				author_name = mr.author and mr.author.name or "",
				source_branch = mr.source_branch or "",
				target_branch = mr.target_branch or "",
				created_at = mr.created_at,
				updated_at = mr.updated_at,
				diff_stats = mr.diff_stats,
				draft = mr.draft == true,
				opened = opened[ref] == true,
				flagged = flag_reason ~= nil,
				flag_reason = flag_reason,
				brief_gist = brief_gist,
				has_brief = brief_gist ~= nil,
				tab = tabs[ref],
			}
			if flag_reason ~= nil then
				flagged_items[#flagged_items + 1] = entry
			else
				normal_items[#normal_items + 1] = entry
			end
		end
	end

	for _, item in ipairs(normal_items) do
		flagged_items[#flagged_items + 1] = item
	end
	return flagged_items
end

local function load_queue(refresh)
	if not refresh then
		local cached = load_queue_local()
		if cached ~= nil then
			return cached
		end
	end
	local raw = panels.exec_zsh({ "review-queue", "--refresh-json" })
	return assert(rex.json.decode(raw))
end

local function live_window_map(mrs)
	local checked = {}
	local live = {}
	for _, mr in ipairs(mrs) do
		local sid = mr.tab and mr.tab.rex_session
		if sid and not checked[sid] then
			checked[sid] = true
			local view = rex.session.view({ session_id = sid })
			if view and view.windows then
				for _, w in ipairs(view.windows) do
					live[sid .. "\0" .. w.window_id] = true
				end
			end
		end
	end
	return live
end

local function current_window_id(ctx)
	local view = assert(rex.session.view({}))
	if ctx.block_id and view.windows then
		for _, w in ipairs(view.windows) do
			for _, layer in ipairs(w.layers or {}) do
				for _, b in ipairs(layer.blocks or {}) do
					if b.block_id == ctx.block_id then
						return w.window_id
					end
				end
			end
		end
	end
	return view.active_window_id
end

rex.action({
	name = "review_queue",
	title = "Review Queue",
	category = "Reviews",
	description = "Pick a GitLab MR waiting on your review and open pi on it",
	keywords = "gitlab mr merge request review panel fzf",
	args = { select = "string?" },
	run = function(_, args)
		local argv = { "review-queue" }
		if args.select then
			argv[#argv + 1] = "--select"
			argv[#argv + 1] = args.select
		end
		panels.open("Review queue", argv, { 0.06, 0.06, 0.88, 0.88 }, { replace = args.select ~= nil })
	end,
})

local function pick_mr_flow(ctx, initial_refresh, with_browser)
	local refresh = initial_refresh == true
	while true do
		local mrs = load_queue(refresh)
		local live = live_window_map(mrs)
		local by_ref = {}
		local items = {}

		for _, mr in ipairs(mrs) do
			by_ref[mr.ref] = mr
			local is_live = mr.tab
				and mr.tab.rex_session
				and mr.tab.window_id
				and live[mr.tab.rex_session .. "\0" .. mr.tab.window_id]
			local detail
			if mr.flagged then
				detail = "↻ re-review"
			elseif is_live then
				detail = "● open"
			elseif mr.opened then
				detail = "● opened"
			elseif mr.draft then
				detail = "draft"
			else
				detail = "@" .. mr.author
			end

			local diff_text = mr.diff_stats
				and ("+" .. tostring(mr.diff_stats.additions) .. " -" .. tostring(mr.diff_stats.deletions))
				or nil
			if diff_text then
				detail = diff_text .. " · " .. detail
			end

			local subtitle = mr.brief_gist
			if not subtitle or subtitle == "" then
				subtitle = "@" .. mr.author .. " · " .. mr.source_branch .. " → " .. mr.target_branch
			end

			items[#items + 1] = {
				id = mr.ref,
				title = mr.short_ref .. "  " .. mr.title,
				subtitle = subtitle,
				icon = mr.flagged and "star" or "branch",
				detail = detail,
			}
		end

		items[#items + 1] = {
			id = "__refresh__",
			title = "Refresh queue from GitLab",
			subtitle = "Fetch latest MRs waiting on your review",
			icon = "globe",
		}

		local chosen = rex.ui.pick({
			title = with_browser and "Review Queue (+ GitLab pane)" or "Review Queue",
			placeholder = "Filter MRs by repo, title, author, or brief",
			items = items,
		})
		if chosen == nil then
			return
		end

		if chosen == "__refresh__" then
			refresh = true
		else
			local mr = by_ref[chosen]
			if not mr then
				return
			end
			local tab = mr.tab
			local is_live = tab
				and tab.rex_session
				and tab.window_id
				and live[tab.rex_session .. "\0" .. tab.window_id]
			if is_live and not mr.flagged and not with_browser then
				rex.session.focus_window({
					session_id = tab.rex_session,
					window_id = tab.window_id,
				})
				if ctx.client_id then
					rex.client.queue("session.select", {
						session_id = tab.rex_session,
						window_id = tab.window_id,
					})
				end
				return
			end

			local argv = { "review-queue", "--open" }
			if with_browser then
				argv[#argv + 1] = "--browser"
			end
			argv[#argv + 1] = mr.ref
			argv[#argv + 1] = mr.url
			if ctx.session_id then
				argv[#argv + 1] = ctx.session_id
			end
			panels.exec_zsh(argv)
			return
		end
	end
end

rex.action({
	name = "review_pick",
	title = "Reviews: Pick MR…",
	category = "Reviews",
	description = "Pick an MR from the command palette, focusing its live review tab if already open",
	keywords = "gitlab mr merge request review pick open focus",
	args = { refresh = "boolean?", browser = "boolean?" },
	run = function(ctx, args)
		pick_mr_flow(ctx, args.refresh, args.browser == true)
	end,
})

rex.action({
	name = "review_pick_browser",
	title = "Reviews: Pick MR + GitLab…",
	category = "Reviews",
	description = "Pick an MR and open pi alongside GitLab in terminal-browser on the right",
	keywords = "gitlab mr merge request review pick open browser diff split",
	args = { refresh = "boolean?" },
	run = function(ctx, args)
		pick_mr_flow(ctx, args.refresh, true)
	end,
})

rex.action({
	name = "review_briefs",
	title = "Reviews: Write Briefs…",
	category = "Reviews",
	description = "Select MRs and generate review briefs in the background",
	keywords = "gitlab mr brief summarize batch generate",
	run = function()
		local mrs = load_queue(false)
		if #mrs == 0 then
			error("No MRs in review queue", 0)
		end

		local ordered = {}
		for _, mr in ipairs(mrs) do
			if not mr.has_brief then
				ordered[#ordered + 1] = mr
			end
		end
		for _, mr in ipairs(mrs) do
			if mr.has_brief then
				ordered[#ordered + 1] = mr
			end
		end

		local items = {}
		for _, mr in ipairs(ordered) do
			items[#items + 1] = {
				id = mr.ref,
				title = mr.short_ref .. "  " .. mr.title,
				subtitle = mr.brief_gist or ("@" .. mr.author),
				icon = "document",
				detail = mr.has_brief and "has brief" or "no brief",
			}
		end

		local chosen = rex.ui.pick({
			title = "Write MR briefs",
			placeholder = "Select MRs (Cmd+Return to generate in background)",
			confirm = "Write briefs",
			multiple = true,
			items = items,
		})
		if chosen == nil or #chosen == 0 then
			return
		end

		local argv = {
			"/bin/sh",
			"-c",
			'printf "%s\\n" "$@" | xargs -P 4 -I{} review-queue --brief "{}"',
			"sh",
		}
		for _, ref in ipairs(chosen) do
			argv[#argv + 1] = ref
		end
		panels.start_zsh(argv)
	end,
})

rex.action({
	name = "review_move_tab",
	title = "Reviews: Move Tab to Session…",
	category = "Reviews",
	description = "Move the current tab to another session and update review/MR tab tracking",
	keywords = "move tab window session transfer review mr",
	args = { to = "string?" },
	run = function(ctx, args)
		assert(ctx.session_id, "No active Rex session")
		local window_id = assert(current_window_id(ctx), "No active Rex window")
		local listed = assert(rex.call("session.list"))
		local sessions = listed.sessions or {}

		local dest_id = nil
		if args.to then
			for _, s in ipairs(sessions) do
				if s.session_id == args.to or s.label == args.to then
					dest_id = s.session_id
					break
				end
			end
			assert(dest_id, "No Rex session matching " .. args.to)
		else
			local items = {}
			for _, s in ipairs(sessions) do
				if s.session_id ~= ctx.session_id then
					local label = s.label and s.label ~= "" and s.label or s.session_id
					items[#items + 1] = {
						id = s.session_id,
						title = label,
						icon = "terminal",
					}
				end
			end
			if #items == 0 then
				error("No other Rex sessions to move this tab to", 0)
			end
			dest_id = rex.ui.pick({
				title = "Move tab to session",
				placeholder = "Pick destination session",
				items = items,
			})
			if dest_id == nil then
				return
			end
		end

		assert(rex.call("session.transfer_window", {
			session_id = ctx.session_id,
			window_id = window_id,
			to_session_id = dest_id,
			focus = true,
		}))

		panels.start_zsh({
			"/bin/sh",
			"-c",
			'review-queue --update-tab-session "$1" "$2" >/dev/null 2>&1 || true; mr-tab update-session "$1" "$2" >/dev/null 2>&1 || true',
			"sh",
			window_id,
			dest_id,
		})

		if ctx.client_id then
			rex.client.queue("session.select", {
				session_id = dest_id,
				window_id = window_id,
			})
		end
	end,
})

rex.bind("shift+cmd+r", "review_queue")
