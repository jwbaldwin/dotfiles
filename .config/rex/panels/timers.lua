local panels = require("panels")

local TIMERS_INDEX = os.getenv("HOME") .. "/repos/personal/agent-automations/timers/state/index.json"

local function format_ago(epoch, now)
	local seconds = math.floor(now - epoch)
	if seconds < 0 then
		seconds = 0
	end
	if seconds >= 86400 then
		return math.floor(seconds / 86400) .. "d ago"
	elseif seconds >= 3600 then
		return math.floor(seconds / 3600) .. "h ago"
	elseif seconds >= 60 then
		return math.floor(seconds / 60) .. "m ago"
	end
	return "just now"
end

local function load_timers()
	local cached = panels.read_file(TIMERS_INDEX)
	if cached and cached ~= "" then
		local ok, state = pcall(rex.json.decode, cached)
		if ok and type(state) == "table" and type(state.jobs) == "table" then
			local now = os.time()
			if type(state.snoozes_epoch) == "table" and type(state.snoozes) == "table" then
				for k, exp in pairs(state.snoozes_epoch) do
					if type(exp) == "number" and exp <= now then
						state.snoozes[k] = nil
					end
				end
			end
			for _, job in ipairs(state.jobs) do
				if type(job.last_started_epoch) == "number" then
					job.last_run = format_ago(job.last_started_epoch, now)
				end
				if type(job.snoozed_until_epoch) == "number" and job.snoozed_until_epoch <= now then
					job.snoozed_until = nil
					job.directly_snoozed = false
				end
			end
			return state
		end
	end
	local raw = panels.exec_zsh({ "timers", "_json" })
	return assert(rex.json.decode(raw))
end

local function slugify(text)
	local slug = text:lower():gsub("[^a-z0-9]+", "-"):gsub("^%-+", ""):gsub("%-+$", "")
	if #slug > 32 then
		slug = slug:sub(1, 32):gsub("%-+$", "")
	end
	if slug == "" then
		slug = "note"
	end
	return "remind-" .. slug
end

local function unique_job_name(base, jobs)
	local taken = {}
	for _, job in ipairs(jobs) do
		taken[job.name] = true
	end
	if not taken[base] then
		return base
	end
	local i = 2
	while taken[base .. "-" .. i] do
		i = i + 1
	end
	return base .. "-" .. i
end

local function job_subtitle(job)
	if job.problem then
		return "Invalid: " .. job.problem
	end
	if job.description ~= "" then
		return job.when .. " · " .. job.description
	end
	return job.when
end

local function job_detail(job)
	if job.problem then
		return "invalid"
	end
	if job.snoozed_until then
		return "snoozed → " .. job.snoozed_until
	end
	if not job.enabled then
		return "off"
	end
	if job.last_run and job.last_run ~= "never" then
		return job.last_run .. " · " .. job.result
	end
	return job.state
end

local function snooze_flow(state, target, duration)
	local is_snoozed = false

	if target == nil then
		local all_until = state.snoozes and state.snoozes.all
		local items = {
			{
				id = "all",
				title = "All jobs",
				subtitle = all_until and ("Snoozed until " .. all_until) or "Skip all timer runs temporarily",
				icon = "clock",
				detail = all_until and ("→ " .. all_until) or nil,
			},
		}
		for _, job in ipairs(state.jobs) do
			if not job.problem then
				items[#items + 1] = {
					id = job.name,
					title = job.name,
					subtitle = job_subtitle(job),
					icon = "clock",
					detail = job.snoozed_until and ("snoozed → " .. job.snoozed_until) or job.state,
				}
			end
		end

		target = rex.ui.pick({
			title = "Snooze timer",
			placeholder = "Pick a job or All jobs",
			items = items,
		})
		if target == nil then
			return
		end
	end

	if target == "all" then
		is_snoozed = state.snoozes and state.snoozes.all ~= nil
	else
		for _, job in ipairs(state.jobs) do
			if job.name == target then
				is_snoozed = job.directly_snoozed == true
				break
			end
		end
	end

	if duration == nil then
		local choices = {}
		if is_snoozed then
			choices[#choices + 1] = {
				id = "__unsnooze__",
				title = "Unsnooze",
				subtitle = "Resume runs immediately",
				icon = "clock",
			}
		end
		choices[#choices + 1] = { id = "30m", title = "30 minutes", icon = "clock" }
		choices[#choices + 1] = { id = "1h", title = "1 hour", icon = "clock" }
		choices[#choices + 1] = { id = "2h", title = "2 hours", icon = "clock" }
		choices[#choices + 1] = { id = "4h", title = "4 hours", icon = "clock" }
		choices[#choices + 1] = { id = "09:00", title = "Until 09:00", icon = "clock" }

		local picked = rex.ui.pick({
			title = "Snooze " .. target,
			placeholder = "Pick or type (30m, 2h, 14:30)",
			allow_other = true,
			items = choices,
		})
		if picked == nil then
			return
		end
		duration = type(picked) == "table" and picked.text or picked
	end

	if duration == "__unsnooze__" or duration == "unsnooze" then
		panels.exec_zsh({ "timers", "unsnooze", target })
	else
		panels.exec_zsh({ "timers", "snooze", target, duration })
	end
end

local function bulk_toggle_flow(state)
	local items = {}
	for _, job in ipairs(state.jobs) do
		if not job.problem then
			items[#items + 1] = {
				id = job.name,
				title = job.name,
				subtitle = job_subtitle(job),
				icon = "clock",
				detail = job.enabled and "on" or "off",
				selected = job.enabled == true,
			}
		end
	end
	if #items == 0 then
		error("No timers found", 0)
	end

	local chosen = rex.ui.pick({
		title = "Timers: Enable / Disable",
		placeholder = "Filter timers (Cmd+Return to apply)",
		confirm = "Apply",
		multiple = true,
		items = items,
	})
	if chosen == nil then
		return
	end

	local argv = { "timers", "apply-enabled" }
	for _, name in ipairs(chosen) do
		argv[#argv + 1] = name
	end
	panels.exec_zsh(argv)
end

local function remind_flow(args)
	local prompt = args and args.prompt
	if prompt == nil then
		prompt = rex.ui.input({
			title = "New reminder",
			placeholder = "What should pi remind you about?",
			confirm = "Next",
		})
		if prompt == nil then
			return
		end
	end
	prompt = prompt:gsub("^%s+", ""):gsub("%s+$", "")
	if prompt == "" then
		return
	end

	local when = args and args.at
	if when == nil then
		local picked = rex.ui.pick({
			title = "When?",
			placeholder = "Pick or type (30m, 14:30, tomorrow 09:00)",
			allow_other = true,
			items = {
				{ id = "30m", title = "In 30 minutes", icon = "clock" },
				{ id = "1h", title = "In 1 hour", icon = "clock" },
				{ id = "2h", title = "In 2 hours", icon = "clock" },
				{ id = "17:00", title = "Today at 17:00", icon = "clock" },
				{ id = "tomorrow 09:00", title = "Tomorrow at 09:00", icon = "clock" },
			},
		})
		if picked == nil then
			return
		end
		when = type(picked) == "table" and picked.text or picked
	end

	local tab = args and args.tab
	if tab == nil then
		local listed = rex.call("session.list")
		local sessions = (listed and listed.sessions) or {}
		local items = {}
		for _, s in ipairs(sessions) do
			local label = s.label and s.label ~= "" and s.label or s.session_id
			local item = {
				id = label,
				title = label,
				subtitle = "Open a Rex tab in this session",
				icon = "terminal",
			}
			if label:lower() == "agents" then
				table.insert(items, 1, item)
			else
				items[#items + 1] = item
			end
		end
		items[#items + 1] = {
			id = "__bg__",
			title = "Background (no tab)",
			subtitle = "Run headless via pi -p",
			icon = "gear",
		}

		local picked = rex.ui.pick({
			title = "Where to run reminder",
			placeholder = "Pick a Rex session or type a new name",
			allow_other = true,
			items = items,
		})
		if picked == nil then
			return
		end
		tab = type(picked) == "table" and picked.text or picked
	end

	local state = load_timers()
	local name = unique_job_name(slugify(prompt), state.jobs)
	local argv = {
		"timers",
		"add",
		name,
		"--personal",
		"--at",
		when,
		"--description",
		prompt,
	}
	if tab ~= "__bg__" and tab ~= "" then
		argv[#argv + 1] = "--tab"
		argv[#argv + 1] = tab
		argv[#argv + 1] = "--command"
		argv[#argv + 1] = "pi " .. panels.shell_quote("Remind James: " .. prompt)
	else
		argv[#argv + 1] = "--command"
		argv[#argv + 1] = "pi -p " .. panels.shell_quote("Remind James: " .. prompt)
	end

	panels.exec_zsh(argv)
end

local function new_job_editor_flow()
	local name = rex.ui.input({
		title = "New timer name",
		placeholder = "lowercase-with-dashes",
		confirm = "Next",
	})
	if name == nil then
		return
	end
	name = name:gsub("^%s+", ""):gsub("%s+$", "")
	if name == "" then
		return
	end

	local scope = rex.ui.pick({
		title = "Save " .. name .. " as…",
		items = {
			{
				id = "personal",
				title = "Personal job",
				subtitle = "Saved in jobs/personal/ (ignored by Git)",
				icon = "person",
			},
			{
				id = "shared",
				title = "Shared job",
				subtitle = "Saved in jobs/ (committed to repo)",
				icon = "folder",
			},
		},
	})
	if scope == nil then
		return
	end

	local argv = { "timers", "edit", name }
	if scope == "personal" then
		argv[#argv + 1] = "--personal"
	end
	panels.open("Edit timer: " .. name, argv, { 0.15, 0.12, 0.7, 0.76 }, { replace = true })
end

local function job_action_flow(job, state)
	local actions = {}
	if not job.problem then
		actions[#actions + 1] = {
			id = "run",
			title = "Run now",
			subtitle = "Start immediately through launchd",
			icon = "terminal",
		}
		if job.has_log then
			actions[#actions + 1] = {
				id = "log",
				title = "View log",
				subtitle = "Open output.log in a floating pane (F to follow, q to close)",
				icon = "document",
				detail = job.last_run .. " · " .. job.result,
			}
		end
		if job.directly_snoozed then
			actions[#actions + 1] = {
				id = "unsnooze",
				title = "Unsnooze",
				subtitle = "Snoozed until " .. job.snoozed_until,
				icon = "clock",
			}
		end
		actions[#actions + 1] = {
			id = "snooze",
			title = "Snooze…",
			subtitle = "Skip runs until a chosen time or duration",
			icon = "clock",
		}
		actions[#actions + 1] = {
			id = "toggle",
			title = job.enabled and "Disable" or "Enable",
			subtitle = job.enabled and "Unload from launchd without deleting" or "Load into launchd and resume schedule",
			icon = "gear",
			detail = job.enabled and "on → off" or "off → on",
		}
	end
	actions[#actions + 1] = {
		id = "edit",
		title = "Edit job",
		subtitle = "Open TOML definition in $EDITOR",
		icon = "code",
	}
	actions[#actions + 1] = {
		id = "delete",
		title = "Delete job…",
		subtitle = "Remove job file, companion prompt, and launchd agent",
		icon = "tag",
	}

	local status_hint = job.problem and ("Invalid: " .. job.problem)
		or (job.when .. " · " .. job.state .. " · next: " .. job.next)
	local action = rex.ui.pick({
		title = job.name,
		placeholder = status_hint,
		items = actions,
	})
	if action == nil then
		return
	end

	if action == "run" then
		panels.exec_zsh({ "timers", "run", job.name })
	elseif action == "log" then
		panels.open("Log: " .. job.name, { "less", "+G", job.log_path }, { 0.1, 0.1, 0.8, 0.8 }, { replace = true })
	elseif action == "unsnooze" then
		panels.exec_zsh({ "timers", "unsnooze", job.name })
	elseif action == "snooze" then
		snooze_flow(state, job.name, nil)
	elseif action == "toggle" then
		panels.exec_zsh({ "timers", "toggle", job.name })
	elseif action == "edit" then
		panels.open("Edit timer: " .. job.name, { "timers", "edit", job.name }, { 0.15, 0.12, 0.7, 0.76 }, { replace = true })
	elseif action == "delete" then
		local confirm = rex.ui.pick({
			title = "Delete " .. job.name .. "?",
			items = {
				{ id = "cancel", title = "Cancel", icon = "tag" },
				{ id = "confirm", title = "Delete " .. job.name, subtitle = "This cannot be undone", icon = "tag" },
			},
		})
		if confirm == "confirm" then
			panels.exec_zsh({ "timers", "rm", job.name })
		end
	end
end

rex.action({
	name = "scheduled_jobs",
	title = "Timers…",
	category = "Timers",
	description = "Inspect, run, snooze, toggle, edit, and create scheduled jobs",
	keywords = "cron launchd timers schedule automation jobs hub",
	run = function()
		local state = load_timers()
		local by_name = {}
		local items = {}

		for _, job in ipairs(state.jobs) do
			by_name[job.name] = job
			items[#items + 1] = {
				id = job.name,
				title = job.name,
				subtitle = job_subtitle(job),
				icon = "clock",
				detail = job_detail(job),
			}
		end

		local all_snooze = state.snoozes and state.snoozes.all
		items[#items + 1] = {
			id = "__remind__",
			title = "New reminder…",
			subtitle = "Create a one-shot personal reminder that opens pi",
			icon = "plus",
		}
		items[#items + 1] = {
			id = "__new_job__",
			title = "New job in editor…",
			subtitle = "Create a recurring job or watch in $EDITOR",
			icon = "code",
		}
		items[#items + 1] = {
			id = "__snooze_all__",
			title = all_snooze and "Unsnooze / Snooze all…" or "Snooze all…",
			subtitle = all_snooze and ("All jobs snoozed until " .. all_snooze) or "Skip all timer runs temporarily",
			icon = "clock",
			detail = all_snooze and ("→ " .. all_snooze) or nil,
		}
		items[#items + 1] = {
			id = "__bulk_toggle__",
			title = "Enable / Disable multiple…",
			subtitle = "Tick which timers should be active",
			icon = "gear",
		}

		local chosen = rex.ui.pick({
			title = "Timers",
			placeholder = "Pick a timer or action",
			items = items,
		})
		if chosen == nil then
			return
		end

		if chosen == "__remind__" then
			remind_flow(nil)
		elseif chosen == "__new_job__" then
			new_job_editor_flow()
		elseif chosen == "__snooze_all__" then
			snooze_flow(state, "all", nil)
		elseif chosen == "__bulk_toggle__" then
			bulk_toggle_flow(state)
		elseif by_name[chosen] then
			job_action_flow(by_name[chosen], state)
		end
	end,
})

rex.action({
	name = "timers_snooze",
	title = "Timers: Snooze…",
	category = "Timers",
	description = "Snooze or unsnooze one timer or all timers",
	keywords = "timers snooze unsnooze pause quiet jobs",
	args = { job = "string?", duration = "string?" },
	run = function(_, args)
		snooze_flow(load_timers(), args.job, args.duration)
	end,
})

rex.action({
	name = "timers_toggle",
	title = "Timers: Enable / Disable…",
	category = "Timers",
	description = "Turn multiple timers on or off at once",
	keywords = "timers enable disable toggle pause jobs",
	run = function()
		bulk_toggle_flow(load_timers())
	end,
})

rex.action({
	name = "timers_run",
	title = "Timers: Run Now…",
	category = "Timers",
	description = "Trigger a scheduled job immediately",
	keywords = "timers run kickstart trigger execute job",
	args = { job = "string?" },
	run = function(_, args)
		local target = args.job
		if target == nil then
			local state = load_timers()
			local items = {}
			for _, job in ipairs(state.jobs) do
				if not job.problem then
					items[#items + 1] = {
						id = job.name,
						title = job.name,
						subtitle = job_subtitle(job),
						icon = "clock",
						detail = job.last_run .. " · " .. job.result,
					}
				end
			end
			if #items == 0 then
				error("No timers found", 0)
			end
			target = rex.ui.pick({
				title = "Run timer now",
				placeholder = "Filter timers",
				items = items,
			})
			if target == nil then
				return
			end
		end

		panels.exec_zsh({ "timers", "run", target })
	end,
})

rex.action({
	name = "timers_remind",
	title = "Timers: New Reminder…",
	category = "Timers",
	description = "Create a one-shot personal reminder that opens pi at a chosen time",
	keywords = "timers remind reminder one-shot schedule alarm",
	args = { prompt = "string?", at = "string?", tab = "string?" },
	run = function(_, args)
		remind_flow(args)
	end,
})

-- Shift+Cmd+J (jobs) frees Shift+Cmd+T for Rex's native Undo Close shortcut.
rex.bind("shift+cmd+j", "scheduled_jobs")
